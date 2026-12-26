import Foundation

enum StudyStep: String {
    case learn, practice, review

    var title: String {
        switch self {
        case .learn: "Studia"
        case .practice: "Esercitati"
        case .review: "Ripassa"
        }
    }
}

/// Una sessione di studio per una prova, in un giorno.
struct StudySession: Hashable, Identifiable {
    let test: AgendaEvent
    let day: LocalDay
    let step: StudyStep
    let number: Int
    let total: Int
    let isDone: Bool

    var id: String { "\(test.id)-\(day.epochDay)" }
}

/// Una settimana con tante prove, o un giorno che ne ha più di una.
struct HeavyPeriod: Hashable, Identifiable {
    let from: LocalDay
    let tests: [AgendaEvent]

    var id: Int { from.epochDay }
    var isOneDay: Bool { Set(tests.map(\.localDay)).count == 1 }
}

struct StudyPlan: Equatable {
    var sessions: [StudySession] = []
    var heavy: [HeavyPeriod] = []
    var tests: [AgendaEvent] = []

    var isEmpty: Bool { sessions.isEmpty }
    func sessions(on day: LocalDay) -> [StudySession] { sessions.filter { $0.day == day } }
    /// I giorni con almeno una sessione, in ordine.
    var days: [LocalDay] { sessions.map(\.day).uniqued() }
}

/// Distribuisce lo studio nei giorni prima delle prove. Non usa modelli: per ogni prova mette due o tre
/// sessioni nella settimana prima, nei giorni più liberi, con l'ultima (il ripasso) il più vicino possibile.
/// Il piano si rifà ogni volta da oggi in avanti: ciò che non si è fatto si sposta da solo.
enum StudyPlanner {
    /// Quanto avanti si guarda e quanti giorni prima si comincia a studiare.
    static let horizon = 28
    private static let window = 8
    private static let heavyWeek = 3
    private static let short = TextRule("\\b(?:interrog|oral[ei]|quiz|test (?:sui|di) (?:vocab|verb)|dettato)", ignoringCase: true)

    static func sessionCount(for test: AgendaEvent) -> Int { short.matches(test.notes) ? 2 : 3 }

    /// - Parameters:
    ///   - done: i giorni in cui una sessione di una prova (per id) è stata segnata come fatta.
    ///   - daysOff: giorni della settimana (1 = lunedì) in cui non si studia, se si può.
    ///   - homework: quanti compiti ci sono da consegnare in un giorno: si fanno il giorno prima.
    static func plan(tests: [AgendaEvent], today: LocalDay, done: [Int: Set<LocalDay>] = [:], daysOff: Set<Int> = [],
                     homework: (LocalDay) -> Int = { _ in 0 }, startsTomorrow: Bool = false) -> StudyPlan {
        let coming = tests.filter { $0.isActiveTest && $0.localDay > today && $0.localDay <= today + horizon }
            .sorted { ($0.localDay, $0.id) < ($1.localDay, $1.id) }
        var sessions: [StudySession] = []
        var load: [LocalDay: Double] = [:]
        for test in coming { for day in done[test.id] ?? [] { load[day, default: 0] += 1 } }

        for test in coming {
            let testDay = test.localDay
            let finished = (done[test.id] ?? []).filter { $0 < testDay && $0 <= today }.sorted()
            let total = max(sessionCount(for: test), finished.count)
            let first = max(startsTomorrow ? today + 1 : today, testDay - window)
            let possible = first < testDay ? (first.epochDay..<testDay.epochDay).map(LocalDay.init(epochDay:)).filter { !finished.contains($0) } : []
            // I giorni liberi si usano solo se senza di loro non resta nessun giorno.
            let studyDays = possible.filter { !daysOff.contains($0.weekday) }
            let free = studyDays.isEmpty ? possible : studyDays
            var chosen: [LocalDay] = []
            for _ in 0..<min(total - finished.count, free.count) {
                let costs = free.filter { !chosen.contains($0) }.map { day in
                    (day: day, cost: cost(of: day, for: testDay, load: load[day] ?? 0, chosen: chosen, homework: homework(day + 1)))
                }
                guard let best = costs.min(by: { $0.cost < $1.cost })?.day else { break }
                chosen.append(best)
                load[best, default: 0] += 1
            }
            let days = (finished + chosen).sorted()
            for (index, day) in days.enumerated() {
                let step: StudyStep = index == days.count - 1 && days.count > 1 ? .review : index == 0 ? .learn : .practice
                sessions.append(StudySession(test: test, day: day, step: step, number: index + 1, total: days.count, isDone: finished.contains(day)))
            }
        }
        // Le sessioni fatte nei giorni passati restano nel conto, ma non nel piano.
        let order = Dictionary(uniqueKeysWithValues: coming.enumerated().map { ($1.id, $0) })
        let visible = sessions.filter { $0.day >= today }.sorted {
            ($0.day, $0.isDone ? 1 : 0, order[$0.test.id] ?? 0) < ($1.day, $1.isDone ? 1 : 0, order[$1.test.id] ?? 0)
        }
        return StudyPlan(sessions: visible, heavy: heavy(coming, today: today), tests: coming)
    }

    /// Più basso = giorno migliore. La prima sessione che si mette è il ripasso, subito prima della prova; le altre si allontanano tra loro.
    private static func cost(of day: LocalDay, for testDay: LocalDay, load: Double, chosen: [LocalDay], homework: Int) -> Double {
        let distance = Double(testDay - day)
        let position: Double
        if let gap = chosen.map({ abs($0 - day) }).min() {
            // Un giorno di pausa tra due sessioni aiuta a ricordare; troppo presto si dimentica.
            position = (gap < 2 ? 1.2 : 0) + abs(distance - 1 - Double(chosen.count * 2)) * 0.35
        } else {
            position = (distance - 1) * 1.6
        }
        return position + load * load * 0.9 + load * 0.9 + Double(min(homework, 4)) * 0.35
    }

    static func heavy(_ tests: [AgendaEvent], today: LocalDay) -> [HeavyPeriod] {
        let weeks = Dictionary(grouping: tests.filter { $0.isActiveTest && $0.localDay >= today }) { $0.localDay.startOfWeek }
        return weeks.sorted { $0.key < $1.key }.compactMap { week, tests in
            let sorted = tests.sorted { $0.begin < $1.begin }
            if sorted.count >= heavyWeek { return HeavyPeriod(from: week, tests: sorted) }
            guard let pair = Dictionary(grouping: sorted, by: \.localDay).filter({ $0.value.count >= 2 }).min(by: { $0.key < $1.key }) else { return nil }
            return HeavyPeriod(from: pair.key, tests: pair.value)
        }
    }
}
