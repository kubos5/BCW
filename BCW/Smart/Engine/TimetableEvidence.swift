import Foundation

/// Le lezioni registrate (già passate da `EffectiveSubjects`) messe in modo che un modello possa ricavarne l'orario: per
/// ogni giorno della settimana e ora, la materia di ogni settimana. Il modello risponde con una lettera e può scegliere
/// solo tra le materie che a quell'ora ci sono state davvero; dove non risponde, o dice il contrario di ciò che si vede
/// quasi ogni settimana, decide il conteggio (`TimetableGenerator.generate`).
struct TimetableEvidence {
    private struct Hour {
        let weeks: [[TimetableSubject]]
        /// Quanto pesa ogni materia, da 0 a 1; le settimane recenti contano di più.
        let share: [TimetableSubject: Double]
        /// Lo stesso per le settimane senza lezione.
        let free: Double
    }

    private static let maximumWeeks = 10
    /// Una materia che c'è quasi ogni settimana: un modello non può toglierla.
    private static let sure = 0.75
    /// Vista una volta tanto tempo fa: una supplenza.
    private static let rare = 0.15

    private var names: [TimetableSubject: String] = [:]
    /// Chi insegna ogni materia. Al modello va un numero, mai il nome.
    private var teachers: [TimetableSubject: [String: Int]] = [:]
    private var hours: [Int: [Int: Hour]] = [:]

    init(_ lessons: [Lesson], today: LocalDay = .today) {
        let byDay = Dictionary(grouping: lessons.filter { $0.hour > 0 }) { LocalDay($0.date) }
        for (weekday, all) in Dictionary(grouping: byDay.keys, by: \.weekday) {
            let days = all.sorted().suffix(Self.maximumWeeks)
            let taught = days.map { day in
                var hours: [Int: [TimetableSubject]] = [:]
                for lesson in byDay[day]! {
                    let subject = TimetableSubject(lesson)
                    names[subject] = lesson.subjectName
                    if !lesson.authorName.isEmpty { teachers[subject, default: [:]][lesson.authorName, default: 0] += 1 }
                    for hour in lesson.hours where hours[hour]?.contains(subject) != true { hours[hour, default: []].append(subject) }
                }
                return hours
            }
            let weights = days.map { TimetableGenerator.weight(of: $0, today: today) }
            let total = weights.reduce(0, +)
            for hour in Set(taught.flatMap(\.keys)) {
                let weeks = taught.map { $0[hour] ?? [] }
                func share(_ counts: ([TimetableSubject]) -> Bool) -> Double { zip(weeks, weights).reduce(0) { $0 + (counts($1.0) ? $1.1 : 0) } / total }
                hours[weekday, default: [:]][hour] = Hour(
                    weeks: weeks, share: Dictionary(uniqueKeysWithValues: weeks.flatMap(\.self).uniqued().map { subject in (subject, share { $0.contains(subject) }) }),
                    free: share(\.isEmpty)
                )
            }
        }
    }

    var weekdays: [Int] { hours.keys.sorted() }

    private func day(_ weekday: Int) -> [(hour: Int, slot: Hour)] { (hours[weekday] ?? [:]).sorted { $0.key < $1.key }.map { ($0.key, $0.value) } }

    /// Le materie di un giorno, in ordine di comparsa: la prima è la lettera A.
    private func subjects(_ weekday: Int) -> [TimetableSubject] { Array(day(weekday).flatMap { $0.slot.weeks.flatMap(\.self) }.uniqued().prefix(26)) }

    private static func letter(_ index: Int) -> Character { Character(UnicodeScalar(UInt8(65 + index))) }

    func prompt(_ weekday: Int) -> String {
        let subjects = subjects(weekday)
        let weeks = day(weekday).map { hour, slot in
            (hour: hour, weeks: slot.weeks.map { week in
                let letters = week.compactMap { subjects.firstIndex(of: $0).map { String(Self.letter($0)) } }
                return letters.isEmpty ? "-" : letters.joined(separator: "+")
            })
        }
        let main = subjects.map { teachers[$0]?.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }
        let numbers = main.compactMap(\.self).uniqued()
        let taught = subjects.indices.map { index in
            let name = names[subjects[index]] ?? ""
            return SmartPrompts.TaughtSubject(letter: Self.letter(index), name: name, teacher: main[index].flatMap { numbers.firstIndex(of: $0) }.map { $0 + 1 },
                                              isShared: SchoolSubjects.isShared(name))
        }
        return SmartPrompts.timetable(weekday: Weekday.name(weekday).lowercased(), subjects: taught, hours: weeks)
    }

    /// Le ore decise dalla risposta, per `TimetableGenerator.generate`.
    func choices(_ weekday: Int, answer: String) -> [TimetableGenerator.Slot: [TimetableSubject]] {
        let subjects = subjects(weekday)
        var result: [TimetableGenerator.Slot: [TimetableSubject]] = [:]
        for (hour, letters) in SmartPrompts.readTimetable(answer) {
            guard let slot = hours[weekday]?[hour] else { continue }
            let chosen = letters.compactMap { letter in subjects.indices.first { Self.letter($0) == letter }.map { subjects[$0] } }
            guard chosen.count == letters.count, isPlausible(chosen, slot) else { continue }
            result[TimetableGenerator.Slot(weekday: weekday, hour: hour)] = chosen
        }
        return result
    }

    private func isPlausible(_ chosen: [TimetableSubject], _ slot: Hour) -> Bool {
        // Le ultime settimane sono tutte uguali: l'orario è quello, anche se prima era diverso.
        let last = slot.weeks.suffix(3).map(Set.init)
        if slot.weeks.count > 3, let settled = last.first, settled.count == 1, last.allSatisfy({ $0 == settled }),
           !SchoolSubjects.isShared(names[settled.first!] ?? "") {
            return Set(chosen) == settled
        }
        let best = slot.share.values.max() ?? 0
        if chosen.isEmpty { return best < Self.sure }
        let least = max(best >= Self.sure ? best / 2 : Self.rare, slot.free / 2)
        return chosen.allSatisfy { (slot.share[$0] ?? 0) >= least }
    }
}
