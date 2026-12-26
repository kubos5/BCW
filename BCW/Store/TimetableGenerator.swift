import Foundation

/// Ricava una bozza dell'orario settimanale dalle lezioni registrate nei giorni passati.
///
/// Classeviva non dice a che ora inizia una lezione, ma solo in quale ora della giornata
/// (`evtHPos`) e per quante ore. Per ogni giorno della settimana e ogni ora si conta quale
/// materia compare, settimana per settimana:
/// - le settimane recenti pesano di più (dimezzano ogni 4 settimane), perché a inizio anno
///   l'orario provvisorio cambia spesso;
/// - una materia entra nell'orario se occupa quell'ora in almeno un terzo del peso delle
///   settimane osservate, così supplenze e recuperi isolati vengono ignorati;
/// - se due materie occupano stabilmente la stessa ora (es. compresenze, gruppi divisi)
///   entrano entrambe e l'orario le mostra affiancate;
/// - prima di contare, supplenze e attività di tutti tornano alla materia del docente di quell'ora
///   (`EffectiveSubjects`, 4.2);
/// - dove l'utente lo chiede, un modello sceglie tra le materie viste a quell'ora (`choices`, 4.2);
/// - l'orario delle ore si ricava da inizio della prima ora e durata di un'ora.
enum TimetableGenerator {
    struct Result {
        var entries: [TimetableEntry]
        var analyzedDays: Int
    }

    /// Soglia per entrare nell'orario, in frazione del peso delle settimane osservate.
    static let threshold = 0.34
    /// Soglia per una seconda materia nella stessa ora.
    static let parallelThreshold = 0.6
    static let halfLifeWeeks = 4.0

    /// Quanto conta un giorno: la metà ogni 4 settimane.
    static func weight(of day: LocalDay, today: LocalDay) -> Double {
        pow(0.5, Double(max(0, today - day)) / 7 / halfLifeWeeks)
    }

    /// Un'ora della settimana: 1 = lunedì, 1 = prima ora.
    nonisolated struct Slot: Hashable {
        let weekday: Int
        let hour: Int
    }

    /// `choices`: le ore decise da un modello (`TimetableEvidence`); vuoto = nessuna lezione. Le altre le decide il conteggio.
    static func generate(from lessons: [Lesson], settings: GenerationSettings, today: LocalDay = .today,
                         choices: [Slot: [TimetableSubject]] = [:]) -> Result {
        // Lezioni per giorno; una materia conta una volta per ora e per giorno.
        let byDay = Dictionary(grouping: lessons.filter { $0.hour > 0 }) { LocalDay($0.date) }
        // weekday → ora → materia → peso
        var scores: [Int: [Int: [TimetableSubject: Double]]] = [:]
        // weekday → somma dei pesi dei giorni osservati
        var observed: [Int: Double] = [:]
        var names: [TimetableSubject: [String: Int]] = [:]
        var teachers: [TimetableSubject: [String: Int]] = [:]

        for (day, dayLessons) in byDay {
            let weekday = day.weekday
            let weight = weight(of: day, today: today)
            observed[weekday, default: 0] += weight
            var counted = Set<String>()
            for lesson in dayLessons {
                let key = TimetableSubject(lesson)
                names[key, default: [:]][lesson.subjectName, default: 0] += 1
                if !lesson.authorName.isEmpty { teachers[key, default: [:]][lesson.authorName, default: 0] += 1 }
                for hour in lesson.hours {
                    let mark = "\(hour)|\(key.id ?? 0)|\(key.name)"
                    guard counted.insert(mark).inserted else { continue }
                    scores[weekday, default: [:]][hour, default: [:]][key, default: 0] += weight
                }
            }
        }

        func mostCommon(_ counts: [String: Int]?) -> String {
            counts?.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? ""
        }

        var entries: [TimetableEntry] = []
        for (weekday, hours) in scores {
            guard let total = observed[weekday], total > 0 else { continue }
            for (hour, candidates) in hours {
                let ranked = candidates.sorted {
                    $0.value != $1.value ? $0.value > $1.value : mostCommon(names[$0.key]) < mostCommon(names[$1.key])
                }
                let chosen: [TimetableSubject]
                if let choice = choices[Slot(weekday: weekday, hour: hour)] {
                    chosen = choice.filter { candidates[$0] != nil }
                } else if let best = ranked.first, best.value >= threshold * total {
                    chosen = [best.key] + ranked.dropFirst().filter { $0.value >= parallelThreshold * total }.map(\.key)
                } else {
                    chosen = []
                }
                let start = settings.firstHourStart + (hour - 1) * settings.hourLength
                let end = start + settings.hourLength
                guard start >= 0, end <= 24 * 60 else { continue }
                for key in chosen {
                    entries.append(TimetableEntry(weekday: weekday, start: start, end: end, kind: .lesson,
                                                  title: mostCommon(names[key]), subjectId: key.id,
                                                  teacher: mostCommon(teachers[key])))
                }
            }
        }

        entries += breaks(settings.breaks, over: entries)

        return Result(entries: entries.sorted { ($0.weekday, $0.start, $0.title) < ($1.weekday, $1.start, $1.title) },
                      analyzedDays: byDay.count)
    }

    /// Gli intervalli fissi come eventi, solo nei giorni in cui c'è lezione a quell'ora (generazione e
    /// importazione da Class Timetable).
    static func breaks(_ rules: [GenerationSettings.BreakRule], over lessons: [TimetableEntry]) -> [TimetableEntry] {
        var result: [TimetableEntry] = []
        for weekday in Set(lessons.map(\.weekday)).sorted() {
            let dayLessons = lessons.filter { $0.weekday == weekday && !$0.isBreak }
            for rule in rules where rule.duration > 0 {
                let end = min(24 * 60, rule.start + rule.duration)
                guard dayLessons.contains(where: { $0.start < end && rule.start < $0.end }) else { continue }
                result.append(TimetableEntry(weekday: weekday, start: rule.start, end: end, kind: .breakTime,
                                             title: "Intervallo"))
            }
        }
        return result
    }

    /// Intervallo di date da esaminare secondo le impostazioni.
    static func range(for settings: GenerationSettings, today: Date = Date()) -> (from: Date, to: Date) {
        let schoolStart = CVDate.schoolYear(containing: today).start
        let to = today.startOfDay
        guard settings.weeks > 0 else { return (schoolStart, to) }
        return (max(schoolStart, to.adding(days: -7 * settings.weeks)), to)
    }
}
