import Foundation

/// Ciò che serve per raccontare una giornata.
struct DayFacts {
    var day: LocalDay
    var today: LocalDay
    /// I minuti dalla mezzanotte di adesso.
    var minute: Int
    /// L'orario di quel giorno, solo per dire a che ora è una prova; vuoto se non c'è o se è bloccato.
    var entries: [TimetableEntry] = []
    /// Gli eventi dell'agenda di quel giorno.
    var events: [AgendaEvent] = []
    var isDone: (AgendaEvent) -> Bool = { _ in false }
    /// Le prove dei giorni dopo, in ordine.
    var nextTests: [AgendaEvent] = []
    var grades: [Grade] = []
    /// Come un modello racconta gli eventi che le regole non conoscono (id → frase già controllata).
    var phrases: [Int: EventPhrase] = [:]
}

/// Il riassunto della giornata: due o tre frasi su verifiche, compiti, eventi e voti, e nient'altro (niente assenze,
/// ritardi, numero di lezioni). Le compongono le regole; un modello può solo dire con parole sue un evento che le
/// regole non conoscono, e solo con le parole che ci sono nell'evento (`EventPhrase.checked`).
enum DaySummary {
    private static let maximum = 3

    static func sentences(_ facts: DayFacts) -> [String] {
        let today = facts.today
        let isPast = facts.day < today
        let lessons = facts.entries.filter { !$0.isBreak }
        // Le verifiche di oggi, finita la scuola, sono già passate.
        let isOver = isPast || (facts.day == today && lessons.map(\.end).max().map { facts.minute >= $0 } == true)
        let tests = facts.events.filter(\.isActiveTest)
        var sentences: [String] = []
        // Il giorno si dice una volta sola, nella prima frase.
        var day: String? { sentences.isEmpty ? dayName(facts.day, today) : nil }
        func add(_ sentence: String?) {
            if let sentence, sentences.count < maximum { sentences.append(sentence) }
        }
        if facts.day <= today { add(grades(facts, day)) }
        add(self.tests(facts, tests, day, isOver))
        add(events(facts, day, isOver))
        add(homework(facts, day))
        if !isPast { add(next(facts, tests)) }
        return sentences
    }

    /// "Domani c'è la verifica" oppure, dopo la prima frase, "C'è anche la verifica".
    private static func opening(_ day: String?, _ verb: String, also: Bool = false) -> String {
        day.map { "\($0) \(verb)" } ?? verb.capitalizedFirst + (also ? " anche" : "")
    }

    private static func tests(_ facts: DayFacts, _ tests: [AgendaEvent], _ day: String?, _ isOver: Bool) -> String? {
        guard let test = tests.first else { return nil }
        var times: [Int: Int] = [:]
        if !isOver {
            for (id, list) in TimetableEntry.match(tests, to: facts.entries).matched {
                for test in list { times[test.id] = facts.entries.first { $0.id == id }?.start }
            }
        }
        if tests.count > 1 {
            let names = tests.map { SubjectNames.inSentence($0.title) + at(times[$0.id]) }
            return "\(opening(day, isOver ? "c'erano" : "ci sono")) \(tests.count) verifiche: \(joined(names))."
        }
        let topic = TestTopic.written(test.notes).flatMap { TestTopic.isSearchable($0) && $0.count <= 60 ? ": \($0)" : nil } ?? ""
        return "\(opening(day, isOver ? "c'era" : "c'è")) \(noun(test))\(at(times[test.id]))\(topic)."
    }

    private static func events(_ facts: DayFacts, _ day: String?, _ isOver: Bool) -> String? {
        var told: [(phrase: EventPhrase, minute: Int?)] = []
        for event in facts.events where event.kind == .event && event.notice == nil && event.smart?.change == nil {
            guard let phrase = (EventPhrase(notes: event.notes) ?? facts.phrases[event.id])?.about(event.subjectName),
                  !told.contains(where: { $0.phrase == phrase }) else { continue }
            let minute = TimeOfDay.minutes(of: event.begin)
            told.append((phrase, event.isFullDay || isOver || minute == 0 ? nil : minute))
        }
        told = Array(told.prefix(2))
        guard let first = told.first else { return nil }
        let isPlural = told.count > 1 || first.phrase.isPlural
        let verb = isOver ? (isPlural ? "c'erano" : "c'era") : isPlural ? "ci sono" : "c'è"
        return "\(opening(day, verb, also: true)) \(joined(told.map { $0.phrase.text + (told.count == 1 ? at($0.minute) : "") }))."
    }

    private static func homework(_ facts: DayFacts, _ day: String?) -> String? {
        let homework = facts.events.filter { $0.kind == .homework }
        let left = homework.filter { !facts.isDone($0) }
        guard !homework.isEmpty else { return nil }
        // I compiti dimenticati settimane fa non servono più a nessuno.
        if facts.day < facts.today {
            guard !left.isEmpty, facts.today - facts.day < 8 else { return nil }
            return left.count == 1 ? "Il compito di \(names(left)) non è segnato come fatto."
                : "I compiti di \(names(left)) non sono segnati come fatti."
        }
        if left.isEmpty {
            let when = day.map { " per \(lower($0))" } ?? ""
            return homework.count == 1 ? "Il compito\(when) è già fatto." : "I compiti\(when) sono già tutti fatti."
        }
        let what = left.count == 1 ? "resta il compito" : "restano \(left.count) compiti"
        return "\(day.map { "Per \(lower($0)) \(what)" } ?? what.capitalizedFirst) di \(names(left))."
    }

    private static func names(_ list: [AgendaEvent]) -> String { joined(list.map { SubjectNames.inSentence($0.title) }.uniqued()) }
    private static func lower(_ day: String) -> String { day.prefix(1).lowercased() + day.dropFirst() }

    private static func grades(_ facts: DayFacts, _ day: String?) -> String? {
        let grades = facts.grades.filter { !$0.canceled }.map { "\($0.displayValue) di \(SubjectNames.inSentence($0.subjectName))" }
        switch grades.count {
        case 0: return nil
        case 1: return "\(opening(day, "è arrivato")) un voto: \(grades[0])."
        default: return "\(opening(day, "sono arrivati")) \(grades.count) voti: \(joined(Array(grades.prefix(4))))."
        }
    }

    private static func next(_ facts: DayFacts, _ tests: [AgendaEvent]) -> String? {
        let next = facts.nextTests.filter { $0.isActiveTest && $0.localDay > facts.day }
        guard let first = next.first else { return nil }
        if tests.isEmpty {
            let same = next.filter { $0.localDay == first.localDay }.map { SubjectNames.inSentence($0.title) }
            let when = inSentence(first.localDay, today: facts.today)
            return same.count == 1 ? "La prossima verifica è \(when): \(same[0])." : "Le prossime verifiche sono \(when): \(joined(same))."
        }
        let soon = next.filter { $0.localDay - facts.day <= 7 }
        guard let test = soon.first else { return nil }
        return soon.count == 1 ? "\(inSentence(test.localDay, today: facts.today).capitalizedFirst) c'è \(noun(test))."
            : "Nei sette giorni dopo ci sono altre \(soon.count) verifiche."
    }

    // MARK: Pezzi di frase

    private static let oral = TextRule("\\b(?:interrog|oral)")
    private static let written = TextRule("\\b(?:verific|scritt)")

    private static func noun(_ test: AgendaEvent) -> String {
        let text = SmartText.normalized(test.notes)
        return (oral.matches(text) && !written.matches(text) ? "l'interrogazione" : "la verifica")
            + (test.subjectName.map { " di \(SubjectNames.inSentence($0))" } ?? "")
    }

    /// " alle 10:00".
    private static func at(_ minute: Int?) -> String {
        guard let minute else { return "" }
        let time = TimeOfDay.string(minute)
        return " alle " + (time.hasPrefix("0") ? String(time.dropFirst()) : time)
    }

    private static func dayName(_ day: LocalDay, _ today: LocalDay) -> String {
        switch day - today {
        case 0: "Oggi"
        case 1: "Domani"
        case -1: "Ieri"
        case 2...6: day.weekdayName.capitalizedFirst
        default: "\(day.weekdayName.capitalizedFirst) \(day.day)"
        }
    }

    /// Il giorno dentro a una frase: "domani", "giovedì", "giovedì 14 gennaio".
    static func inSentence(_ day: LocalDay, today: LocalDay) -> String {
        switch day - today {
        case 0: "oggi"
        case 1: "domani"
        case 2...6: day.weekdayName
        default: day.longDay
        }
    }

    /// "Storia, matematica e fisica", "storia ed epica".
    static func joined(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + (last.lowercased().hasPrefix("e") ? " ed " : " e ") + last
    }
}
