import Foundation

/// I nomi delle materie come li dice uno studente: "Lingua e letteratura italiana" è "Italiano".
nonisolated enum SubjectNames {
    /// Il più lungo che si può scrivere.
    static let maxLength = 40

    private static let rules: [(rule: TextRule, name: String)] = [
        ("conversazion\\w*.*(?:ingles)", "Conversazione inglese"), ("conversazion\\w*.*(?:frances)", "Conversazione francese"),
        ("conversazion\\w*.*(?:tedesc)", "Conversazione tedesca"), ("conversazion\\w*.*(?:spagnol)", "Conversazione spagnola"),
        ("italian.*latin", "Italiano e latino"), ("italian.*\\bstoria", "Italiano e storia"), ("matematic\\w* e fisic", "Matematica e fisica"),
        ("latin.*grec", "Latino e greco"), ("storia e geografia|geostoria", "Geostoria"),
        ("italian|lettere", "Italiano"), ("latin", "Latino"), ("grec", "Greco"), ("ingles|english", "Inglese"), ("frances", "Francese"),
        ("tedesc", "Tedesco"), ("spagnol", "Spagnolo"), ("cines", "Cinese"), ("russ", "Russo"),
        ("disegno.*arte", "Arte"), ("arte", "Storia dell'arte"), ("motori|educazione fisica|sportiv", "Educazione fisica"),
        ("scienze umane", "Scienze umane"), ("scienze integrate.*fisic", "Fisica"), ("scienze integrate.*chimic", "Chimica"),
        ("scienze della terra", "Scienze della terra"), ("scienze (?:naturali|integrate)", "Scienze"), ("scienze e tecnologie applicate", "STA"),
        ("matematic", "Matematica"), ("progettazione di sistemi|tpsit", "TPSIT"), ("progettazione (?:di|dei) (?:sistemi )?elettr\\w*", "TPSEE"),
        ("gestione (?:del )?progett", "GPOI"), ("rappresentazion\\w* grafic", "TTRG"), ("sistemi e reti", "Sistemi e reti"),
        ("religion", "Religione"), ("educazione civica", "Educazione civica"), ("economia aziendale", "Economia aziendale"),
        ("diritto.*economia", "Diritto ed economia"), ("storia,? (?:e )?cittadinanza", "Storia"),
        ("fisica e laboratorio", "Fisica"), ("chimica e laboratorio", "Chimica"), ("informatica e laboratorio", "Informatica"),
    ].map { (TextRule("\\b(?:\($0.0))"), $0.1) }

    /// Un nome di una parola sola (anche scelto dall'utente) resta com'è, e così quelli per cui non ce n'è uno più corto.
    static func short(_ name: String) -> String {
        let plain = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard plain.contains(" "), alternatives(plain) == nil else { return plain.isEmpty ? name : plain }
        let normalized = SmartText.normalized(plain)
        if let found = rules.first(where: { $0.rule.matches(normalized) }), found.name.count <= plain.count { return found.name }
        let beforeDetails = plain.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)
        return beforeDetails.isEmpty ? plain : beforeDetails
    }

    /// Il nome dentro a una frase: "la verifica di storia", ma "la verifica di TPSIT".
    static func inSentence(_ name: String) -> String {
        if let names = alternatives(name.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return names.map(inSentence).joined(separator: or)
        }
        let short = short(name)
        if let second = short.dropFirst().first, second.isUppercase { return short }
        return short.prefix(1).lowercased() + short.dropFirst()
    }

    /// "Matematica o Fisica", quando il docente ne ha più di una e non si capisce quale.
    @MainActor static func either(_ subjects: [Subject]) -> String { subjects.map { short($0.name) }.uniqued().joined(separator: or) }

    private static let or = " o "

    /// I nomi di un `either` ("Religione cattolica o attività alternative" non lo è).
    private static func alternatives(_ name: String) -> [String]? {
        guard name.contains(or) else { return nil }
        let parts = name.components(separatedBy: or)
        return parts.allSatisfy { !$0.isEmpty && short($0) == $0 } ? parts : nil
    }

    /// Un nome più corto, se c'è, per le materie a cui l'utente non ne ha già dato uno (`extra`: quelli di un modello);
    /// quelle che finirebbero per chiamarsi allo stesso modo restano come sono.
    @MainActor static func proposals(_ subjects: [Subject], extra: [Int: String] = [:]) -> [Int: String] {
        func proposal(_ subject: Subject) -> String {
            if subject.name != subject.registerName { return subject.name }
            let name = short(subject.name)
            return name != subject.name ? name : extra[subject.id] ?? subject.name
        }
        let all = subjects.map { (subject: $0, name: proposal($0)) }
        let times = Dictionary(grouping: all) { SmartText.normalized($0.name) }.mapValues(\.count)
        return Dictionary(all.filter { $0.name != $0.subject.name && times[SmartText.normalized($0.name)] == 1 }.map { ($0.subject.id, $0.name) },
                          uniquingKeysWith: { a, _ in a })
    }
}

/// I nomi scelti dall'utente per le materie (`Preferences.subjectNames`), messi al posto di quelli del registro in
/// tutto ciò che BCW mostra: voti, agenda, lezioni, notifiche, widget e ricerca. Chi deve riconoscere una materia nei
/// testi dei docenti usa ancora il nome del registro (`Subject.registerName`, `AgendaEvent.registerSubject`).
final class SubjectNaming {
    /// Nome del registro, normalizzato → nome scelto.
    let names: [String: String]
    private var known: [String: String] = [:]

    init(_ names: [String: String]) { self.names = names }

    func name(of registerName: String) -> String {
        if names.isEmpty { return registerName }
        if let name = known[registerName] { return name }
        let name = names[SmartText.normalized(registerName)] ?? registerName
        known[registerName] = name
        return name
    }

    func subjects(_ list: [Subject]) -> [Subject] {
        // Sempre dal nome del registro: un nome tolto torna quello di prima.
        list.map { subject in
            var subject = subject
            subject.name = name(of: subject.registerName)
            return subject
        }
    }

    func grades(_ list: [Grade]) -> [Grade] { renaming(list, \.subjectName) }
    func lessons(_ list: [Lesson]) -> [Lesson] { renaming(list, \.subjectName) }

    private func renaming<Item>(_ list: [Item], _ path: WritableKeyPath<Item, String>) -> [Item] {
        if names.isEmpty { return list }
        return list.map { item in
            let name = name(of: item[keyPath: path])
            guard name != item[keyPath: path] else { return item }
            var item = item
            item[keyPath: path] = name
            return item
        }
    }

    func agenda(_ list: [AgendaEvent]) -> [AgendaEvent] {
        if names.isEmpty { return list }
        return list.map { event in
            guard let registerName = event.subjectName, case let name = name(of: registerName), name != registerName else { return event }
            var event = event
            event.subjectName = name
            event.registerSubject = registerName
            return event
        }
    }
}
