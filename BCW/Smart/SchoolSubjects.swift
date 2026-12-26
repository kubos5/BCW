import Foundation

/// Riconosce le materie dell'anno nei testi ("verifica di mate", "test d'inglese") e dal docente. I nomi
/// del registro sono lunghi ("Lingua e cultura straniera (inglese)") e nessuno li scrive così.
struct SchoolSubjects {
    /// Una materia nominata in un testo. `subjects` ne ha più di una se il nome non basta a distinguerle.
    struct Mention {
        let subjects: [Subject]
        let range: Range<Int>
        /// Dice di che materia è la prova.
        let direct: Bool
    }

    private struct Alias {
        let rule: TextRule
        let names: [String]
        let excluded: TextRule?

        init(_ words: String, _ names: [String], not excluded: String? = nil) {
            rule = TextRule("\\b(?:\(words))\\b")
            self.names = names
            self.excluded = excluded.map { TextRule($0) }
        }

        /// Le materie con quel nome: vale il primo nome che ne trova almeno una.
        func matching(_ subjects: [(subject: Subject, name: String)]) -> [Subject] {
            for name in names {
                let found = subjects.filter { $0.name.contains(name) && excluded?.matches($0.name) != true }
                if !found.isEmpty { return found.map(\.subject) }
            }
            return []
        }
    }

    /// Un'attività di tutti (educazione civica, sostegno, orientamento…), che si registra nelle ore di un'altra materia.
    static func isShared(_ name: String) -> Bool { extra.matches(SmartText.normalized(name)) }

    /// Il tipo di lezione dice che è una supplenza: la materia registrata può non essere quella dell'ora.
    static func isCover(_ type: String) -> Bool { cover.matches(SmartText.normalized(type)) }

    /// Prima i nomi più lunghi: "storia dell'arte" non è storia, "educazione fisica" non è fisica.
    private static let aliases = [
        Alias("educazione fisica|ed\\.? ?fisica|ginnastica|motoria|motorie|scienze motorie(?: e sportive)?", ["motori", "educazione fisica", "sportiv"]),
        Alias("scienze umane|psicologia|pedagogia|sociologia|antropologia", ["scienze umane", "psicolog", "pedagog", "sociolog"]),
        Alias("storia dell'arte|storia dell' arte|arte|disegno", ["arte", "disegno"]),
        Alias("scienze della terra", ["terra", "scienze naturali", "scienze integrate", "scienze"], not: "motori|umane"),
        Alias("economia aziendale", ["aziendale", "econom"]),
        Alias("educazione civica|ed\\.? ?civica|civica", ["civica"]),
        Alias("geostoria|storia e geografia", ["geostoria", "storia e geografia", "storia"], not: "arte"),
        Alias("matematica|mate|matem|mat\\.|algebra|geometria|trigonometria|goniometria|aritmetica|probabilita|statistica", ["matematic"]),
        Alias("fisica|fis\\.", ["fisica"], not: "motori|educazione"),
        Alias("italiano|italiana|ita|grammatica italiana|antologia|epica|promessi sposi|divina commedia", ["italian", "lettere", "antologia"]),
        Alias("latino|latina|lat\\.", ["latin"]),
        Alias("greco|greca", ["grec"]),
        Alias("inglese|ing|english|ingl\\.?", ["ingles", "english"]),
        Alias("francese|francais", ["frances"]),
        Alias("tedesco|deutsch", ["tedesc"]),
        Alias("spagnolo|espanol", ["spagnol"]),
        Alias("cinese", ["cines"]),
        Alias("russo", ["russ"]),
        Alias("filosofia|filo", ["filosof"]),
        Alias("storia", ["storia"], not: "arte"),
        Alias("geografia|geo", ["geograf", "geostoria"]),
        Alias("chimica", ["chimic", "scienze naturali", "scienze integrate", "scienze"], not: "motori|umane"),
        Alias("biologia|bio|anatomia", ["biolog", "anatom", "scienze naturali", "scienze integrate", "scienze"], not: "motori|umane"),
        Alias("scienze(?: naturali)?|sc\\.", ["scienze naturali", "scienze integrate", "scienze"], not: "motori|umane"),
        Alias("informatica|info", ["informatic"]),
        Alias("diritto", ["diritto", "giuridic"]),
        Alias("economia", ["econom", "diritto"]),
        Alias("religione|irc", ["religion"]),
        Alias("musica", ["music"]),
        Alias("tecnologia|tecnica", ["tecnolog", "tecnic"]),
        Alias("tpsit|tps|tpsee", ["progettazione", "tpsit", "tps"]),
        Alias("sistemi(?: e reti)?", ["sistemi"]),
        Alias("telecomunicazioni|tlc|tele", ["telecomunic"]),
        Alias("gpoi|gestione progetto", ["gestione progetto", "gpoi"]),
        Alias("elettronica|elettrotecnica", ["elettron", "elettrotecn"]),
    ]
    /// Le materie che un docente ha in più della sua: contano solo se il testo le nomina.
    private static let extra = TextRule(
        "\\b(?:civica|cittadinanza|sostegno|potenziament|compresenz|orientament|pcto|alternanza scuola|comportament|condotta|supplenz|sostituzion|sorveglianz|"
            + "a disposizion|coordinament|assemblea|uscita didattica|visita guidata|attivita (?:didattic|integrativ|vari[ea]|extra))"
    )
    private static let cover = TextRule("\\b(?:supplen|sostituzion)")
    /// Parole dei nomi delle materie che non le distinguono.
    private static let generic: Set<String> = [
        "lingua", "cultura", "straniera", "letteratura", "scienze", "storia", "educazione", "laboratorio", "tecnologie", "progettazione",
        "tecnica", "applicata", "applicate", "integrate", "seconda", "terza", "prima", "attivita", "alternativa", "materia", "civica", "disciplina",
        "naturali", "fisica", "generale", "terra",
    ]
    private static let directBefore = TextRule(
        "(?:^ (?:- |• )?|\\b(?:verific[ah]e?|verif\\.?|compit[oi]|test|prov[ae]|interrogazion[ei]|interrogat[oiae]|oral[ei]|scritt[oi]|simulazion[ei]|recuper[oi]|parziale|eserciz\\w+|studiare|ripass\\w+|quiz|tema|versione)"
            + "(?: (?:in classe|scritt[aeio]|oral[ei]|pratic[aeho]+|sommativ\\w+|formativ\\w+|programmat\\w+|comun[ei]|parallel\\w+|strutturat\\w+|di recupero|per casa|assenti|finale))*,? ?(?:di |d'|in |per |della |dell'|del )?)$"
    )

    let subjects: [Subject]
    private let index: [(rule: TextRule, subjects: [Subject])]
    private let teachers: [Set<String>: [Subject]]

    init(_ subjects: [Subject]) {
        self.subjects = subjects
        let named = subjects.map { (subject: $0, name: SmartText.normalized($0.registerName).replacingOccurrences(of: "’", with: "'")) }
        var index: [(rule: TextRule, subjects: [Subject])] = []
        func word(_ text: String) -> TextRule { TextRule("\\b\(NSRegularExpression.escapedPattern(for: text))\\b") }
        // Il nome scelto dall'utente, se non è già quello di un'altra materia.
        for subject in subjects where subject.name != subject.registerName {
            let name = SmartText.normalized(subject.name)
            if name.count >= 3, !Self.aliases.contains(where: { $0.rule.matchesWhole(name) }) { index.append((word(name), [subject])) }
        }
        for alias in Self.aliases {
            let found = alias.matching(named)
            if !found.isEmpty { index.append((alias.rule, found)) }
        }
        // Le parole proprie del nome ("estimo", "topografia", "accoglienza"…), se sono di una materia sola.
        var byWord: [(word: String, subjects: [Subject])] = []
        for (subject, name) in named {
            for word in SmartText.words(name) where word.count >= 5 && !Self.generic.contains(word) {
                if let position = byWord.firstIndex(where: { $0.word == word }) {
                    if !byWord[position].subjects.contains(subject) { byWord[position].subjects.append(subject) }
                } else {
                    byWord.append((word, [subject]))
                }
            }
        }
        for item in byWord where item.subjects.count == 1 { index.append((word(item.word), item.subjects)) }
        self.index = index

        var teachers: [Set<String>: [Subject]] = [:]
        for subject in subjects {
            for teacher in subject.teachers {
                let key = Set(SmartText.words(teacher))
                if teachers[key]?.contains(subject) != true { teachers[key, default: []].append(subject) }
            }
        }
        self.teachers = teachers
    }

    /// Le materie di un docente. Il registro a volte scrive un secondo nome solo da una parte: basta che nome e cognome ci siano.
    func byTeacher(_ name: String) -> [Subject] {
        let key = Set(SmartText.words(name))
        guard !key.isEmpty else { return [] }
        if let exact = teachers[key] { return exact }
        guard key.count >= 2 else { return [] }
        let close = teachers.filter { $0.key.count >= 2 && ($0.key.isSuperset(of: key) || key.isSuperset(of: $0.key)) }
        return close.count == 1 ? close.first!.value : []
    }

    /// Senza educazione civica, sostegno e simili, se il docente ha anche una materia sua.
    func own(_ list: [Subject]) -> [Subject] {
        let own = list.filter { !Self.isShared($0.registerName) }
        return own.isEmpty ? list : own
    }

    func named(_ name: String) -> Subject? {
        let name = SmartText.normalized(name)
        return subjects.first { SmartText.normalized($0.name) == name || SmartText.normalized($0.registerName) == name }
    }

    /// Le materie nominate in una frase già passata da `ruleText`, senza sovrapposizioni.
    func mentions(_ text: String) -> [Mention] {
        var found: [Mention] = []
        for (rule, list) in index {
            for match in rule.all(in: text) where !found.contains(where: { $0.range.overlaps(match.range) }) {
                found.append(Mention(subjects: list, range: match.range, direct: Self.directBefore.matches(text.slice(0, match.range.lowerBound))))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }
}
