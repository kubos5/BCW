import Foundation

/// Le domande per i modelli che scrivono (i testi sono in `SmartTask`) e come si leggono le risposte. Le risposte sono
/// lettere, numeri o parole singole: ciò che non è nel formato chiesto si butta via, così un modello non può inventare
/// voti o date che poi BCW mostra. Le due che diventano testo si controllano: come si dice un evento
/// (`EventPhrase.checked`, solo parole che ci sono già) e i nomi delle materie, che valgono solo dopo che l'utente li
/// ha visti.
enum SmartPrompts {
    private static var tuning: SmartTuning { SmartDebug.tuning }

    private static func clean(_ text: String) -> String {
        String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(tuning[.textLength]))
    }

    private static func numbered(_ items: [String]) -> String {
        items.enumerated().map { "\($0 + 1). \(clean($1))" }.joined(separator: "\n")
    }

    /// La domanda con i dati al loro posto. Si riempie in un passaggio solo: una graffa in un avviso resta una graffa.
    private static func ask(_ task: SmartTask, _ data: [String: String]) -> String {
        SmartTask.slot.replacing(in: tuning.prompt(task)) { data[$0.text.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))] ?? $0.text }
    }

    /// Le righe "numero, lettera" di una risposta, per posizione (da 0). Un numero con due lettere diverse non vale.
    private static func letters(_ rule: TextRule, in answer: String, count: Int) -> [Int: String] {
        var found: [Int: Set<String>] = [:]
        for match in rule.all(in: answer) {
            guard let number = Int(match.group(1)), (1...max(1, count)).contains(number), count > 0 else { continue }
            found[number - 1, default: []].insert(match.group(2).uppercased())
        }
        return found.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    // MARK: Agenda

    /// Un avviso dell'agenda come lo legge il modello: di serie solo il testo, che basta (il resto si accende dal menu di debug).
    static func event(_ event: AgendaEvent, isRemote: Bool) -> String {
        func shows(_ detail: SmartDetail) -> Bool { tuning.shows(detail) && !(detail.isLocal && isRemote) }
        var about: [String] = []
        if shows(.eventSubject), let subject = event.subjectName { about.append(subject) }
        if shows(.eventTeacher), !event.authorName.isEmpty { about.append(event.authorName) }
        if shows(.eventTime) { about.append("\(Weekday.name(event.localDay.weekday)) \(event.localDay.day), \(event.timeDescription)") }
        return about.isEmpty ? event.notes : about.joined(separator: " · ") + ": " + event.notes
    }

    static func classify(_ notes: [String]) -> String { ask(.events, ["avvisi": numbered(notes)]) }

    private static let answerLine = TextRule("^\\W*(\\d{1,2})\\W+([VCE])\\b", ignoringCase: true, lineByLine: true)

    static func readClasses(_ answer: String, count: Int) -> [Int: AgendaEvent.Kind] {
        letters(answerLine, in: answer, count: count).mapValues { $0 == "V" ? .test : $0 == "C" ? .homework : .event }
    }

    static func phrases(_ notes: [String]) -> String { ask(.phrases, ["avvisi": numbered(notes)]) }

    /// Le frasi, per posizione, solo se non dicono niente in più dell'avviso; vuote se il modello non sa che dire.
    static func readPhrases(_ answer: String, notes: [String]) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: lines(answer, count: notes.count).map { ($0, EventPhrase.checked($1, notes: notes[$0])?.text ?? "") })
    }

    /// Una risposta per riga: "1 testo", anche con il numero ripetuto ("1. 1. testo").
    private static let textLine = TextRule("^\\W*(\\d{1,2})[^\\S\\n]*[.):–-]*[^\\S\\n]+(?:\\1[^\\S\\n]*[.):–-]*[^\\S\\n]+)?(.+)$", lineByLine: true)

    private static func lines(_ answer: String, count: Int) -> [Int: String] {
        var found: [Int: [String]] = [:]
        for match in textLine.all(in: answer) {
            guard let number = Int(match.group(1)), number >= 1, number <= count else { continue }
            found[number - 1, default: []].append(match.group(2).trimmingCharacters(in: .whitespaces))
        }
        return found.compactMapValues { $0.count == 1 ? $0[0] : nil }
    }

    // MARK: Circolari

    static func noticeDates(title: String, sentences: [String]) -> String {
        ask(.notices, ["titolo": tuning.shows(.noticeTitle) ? clean(title).replacingOccurrences(of: "\"", with: "'") : "…", "frasi": numbered(sentences)])
    }

    private static let noticeLine = TextRule("^\\W*(\\d{1,2})\\W+([PCIEN])\\b", ignoringCase: true, lineByLine: true)

    /// Che cosa chiede ogni frase, per posizione; "N" e le risposte doppie restano fuori.
    static func readNoticeDates(_ answer: String, count: Int) -> [Int: NoticeAction] {
        letters(noticeLine, in: answer, count: count).compactMapValues { letter in
            switch letter {
            case "P": .pay
            case "C": .handIn
            case "I": .join
            case "E": .event
            default: nil
            }
        }
    }

    // MARK: Ricerca

    static func related(_ query: String) -> String { ask(.search, ["ricerca": clean(query).replacingOccurrences(of: "\"", with: "'")]) }

    /// Le parole da cercare insieme a quelle dell'utente.
    static func readRelated(_ answer: String, query: String) -> [String] {
        let asked = Set(SmartText.topicWords(query))
        let parts = answer.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }.prefix(12).flatMap { $0.split { $0 == "," || $0 == ";" } }
        return Array(parts.map { SmartText.words(String($0)) }
            // Una spiegazione ("Ecco le parole che…") non è una parola da cercare.
            .filter { words in (1...3).contains(words.count) && words.contains { !SmartText.stopWords.contains($0) } }
            .map { $0.joined(separator: " ") }.filter { (4...40).contains($0.count) && !asked.contains($0) }
            .uniqued().prefix(10))
    }

    // MARK: Nomi delle materie

    static func subjectNames(_ names: [String]) -> String { ask(.subjects, ["materie": numbered(names)]) }

    /// I nomi, per posizione: più corti di quelli del registro, di poche parole e senza doppioni.
    static func readSubjectNames(_ answer: String, names: [String]) -> [Int: String] {
        let found = lines(answer, count: names.count).mapValues { line in
            // A volte il modello ripete il nome lungo: "Lingua inglese - Inglese".
            [" - ", " – ", "->", "→", " diventa ", ": "].reduce(line) { $0.components(separatedBy: $1).last ?? $0 }
                .trimmingCharacters(in: CharacterSet(charactersIn: " \"«».*")).capitalizedFirst
        }.filter { index, name in
            (2...24).contains(name.count) && name.count < names[index].count && (1...3).contains(SmartText.words(name).count)
                && name.allSatisfy { $0.isLetter || " '’.".contains($0) }
        }
        let times = Dictionary(grouping: found.values) { $0.lowercased() }.mapValues(\.count)
        return found.filter { times[$0.value.lowercased()] == 1 }
    }

    // MARK: Orario

    /// Una materia con la sua lettera e il numero (non il nome) del docente che la insegna. `isShared`: si fa nelle ore di tutti.
    struct TaughtSubject {
        let letter: Character
        let name: String
        let teacher: Int?
        let isShared: Bool
    }

    /// Un giorno della settimana per volta: vedi `TimetableEvidence`. Le settimane vanno già contate: i modelli piccoli
    /// contando le lettere di una riga sbagliano.
    static func timetable(weekday: String, subjects: [TaughtSubject], hours: [(hour: Int, weeks: [String])]) -> String {
        let taught = subjects.map { subject in
            var line = "\(subject.letter) = \(clean(subject.name))"
            if let teacher = subject.teacher, tuning.shows(.timetableTeacher) { line += " (docente \(teacher))" }
            if subject.isShared, tuning.shows(.timetableShared) { line += ": attività, non è la materia dell'ora" }
            return line
        }
        let counted = hours.map { hour, weeks in
            let order = weeks.uniqued()
            let counts = order.enumerated().map { (offset: $0, letter: $1, count: weeks.count { [letter = $1] in $0 == letter }) }
                .sorted { ($1.count, $0.offset) < ($0.count, $1.offset) }
            return "ora \(hour): " + counts.map { "\($0.letter == "-" ? "nessuna lezione" : $0.letter) \($0.count) su \(weeks.count)" }.joined(separator: ", ")
                + "; ultime 3 settimane: \(weeks.suffix(3).joined(separator: " "))"
        }
        return ask(.timetable, ["giorno": weekday, "materie": taught.joined(separator: "\n"), "ore": counted.joined(separator: "\n")])
    }

    private static let hourLine = TextRule("^\\W*(?:ora )?(\\d{1,2})[^\\w\\n-]*([A-Z](?:[ ,+/&]*[A-Z])?|-)[^\\S\\n]*$", ignoringCase: true, lineByLine: true)

    /// Le lettere per ora; vuoto = nessuna lezione. Un'ora con due risposte non vale.
    static func readTimetable(_ answer: String) -> [Int: [Character]] {
        var found: [Int: [[Character]]] = [:]
        for match in hourLine.all(in: answer.replacingOccurrences(of: "–", with: "-")) {
            guard let hour = Int(match.group(1)) else { continue }
            found[hour, default: []].append(match.group(2).uppercased().filter { ("A"..."Z").contains($0) }.uniqued())
        }
        return found.compactMapValues { $0.count == 1 ? $0[0] : nil }
    }

    // MARK: Prove simili

    static func similar(topic: String, subject: String, past: [String]) -> String {
        ask(.similar, ["materia": tuning.shows(.similarSubject) ? subject : "una materia", "argomento": clean(topic), "prove": numbered(past)])
    }

    private static let number = TextRule("\\d+")
    private static let startsWithNumber = TextRule("^\\W*\\d")

    static func readNumbers(_ answer: String, count: Int) -> Set<Int> {
        // Una risposta che non comincia con un numero è una spiegazione: meglio non fidarsi.
        guard let line = answer.split(whereSeparator: \.isNewline).map(String.init).first(where: { !$0.allSatisfy(\.isWhitespace) }),
              startsWithNumber.matches(line) else { return [] }
        let numbers = Set(number.all(in: line).compactMap { Int($0.text) }.filter { $0 >= 1 && $0 <= count }.map { $0 - 1 })
        // "Tutte" non aiuta.
        return numbers.count == count && count > 2 ? [] : numbers
    }
}
