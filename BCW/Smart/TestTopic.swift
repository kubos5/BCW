import Foundation

/// L'argomento di una prova o di una lezione, tolto tutto ciò che non serve per studiarlo.
nonisolated enum TestTopic {
    private static func rule(_ pattern: String) -> TextRule { TextRule(pattern, ignoringCase: true) }

    private static let qualifierWords =
        "(?:in classe|in (?:laboratorio|palestra|aula)|scritt[aeio]|oral[ei]|pratic[aeho]+|sommativ\\w+|formativ\\w+|programmat\\w+|comun[ei]|parallel\\w+|strutturat\\w+|semistrutturat\\w+|di recupero|d'ingresso|finale|valutat\\w+|con voto|a crocette|a risposta \\w+|grafic\\w+|(?:e|ed|/|\\+) (?:oral[ei]|scritt[aeio]|pratic\\w+))"
    private static let test = rule(
        "\\b(?:verific(?:a|he)|verif\\.?|compit[oi] in classe|compito|test|prov[ae]|interrogazion[ei]|interrogh?\\w*|oral[ei]|scritt[oi]|simulazion[ei]|recuper[oi]|tema|versione|quiz|parziale|esame|colloquio)\\b\\.?(?:\\s+\(qualifierWords))*"
    )
    private static let subjectWords =
        "(?:lingua e \\w+ \\w+(?: \\([^)]*\\))?|storia dell'arte|educazione fisica|educazione civica|scienze (?:naturali|umane|motorie|della terra)|economia aziendale|sistemi e reti|matematica|mate|italiano|latino|greco|inglese|francese|tedesco|spagnolo|cinese|russo|storia|geografia|geostoria|filosofia|fisica|chimica|biologia|scienze|informatica|diritto|economia|arte|disegno|musica|religione|tecnologia|elettronica|elettrotecnica|telecomunicazioni|tpsit?|sistemi)"
    /// Il nome della materia si toglie solo se dopo comincia altro: "storia dell'arte" e "geometria analitica" restano argomenti.
    private static let subject = rule(
        "^[\\s:,.–-]*(?:(?:di|d'|in|per|del|della)\\s*)?\(subjectWords)(?=\\s*(?:$|[:,;.(–-]|su\\b|sul\\b|sui\\b|sugli\\b|sull|con\\b|cap\\b|capitol|unit|pag\\b|dal?\\b|relativ|riguard|inerent|argoment|scritt|oral|previst|programmat|fissat|per\\b|in\\b|alla\\b|alle\\b|nella\\b|durante\\b))"
    )
    private static let qualifier = rule("^[\\s,(–-]*\(qualifierWords)\\b\\)?")
    private static let connector = rule(
        "^[\\s:,;.(–-]*(?:sull'\\s*|(?:su(?:l|i|gli|lla|lle|llo)?|riguardant[ei]|relativ\\w+ (?:a\\w*|al\\w*)|inerent[ei] (?:a\\w*)?|(?:sugli |gli )?argoment\\w+(?: (?:della verifica|trattati|da studiare))?|programma|contenuti|con)(?=[\\s:'])\\s*)+"
    )
    private static let hours = rule(
        "\\s*\\(?\\b(?:(?:alla|nella|durante la|alle|nelle|in)\\s+)?(?:prima|seconda|terza|quarta|quinta|sesta|ultima|ultime|prime|[1-8] ?[ª°a^]|i{1,3}|iv|vi?)(?:\\s*(?:e|,|-)\\s*(?:prima|seconda|terza|quarta|quinta|sesta|[1-8] ?[ª°a^]))*(?:\\s+(?:due|tre))?\\s+or[ae]\\b\\)?"
            + "|\\s*\\(?\\b(?:dalle(?: ore)?|alle(?: ore)?|ore|h)\\s*\\d{1,2}(?:[:.,]\\d{2})?(?:\\s*(?:alle|-|–)\\s*(?:ore )?\\d{1,2}(?:[:.,]\\d{2})?)?\\)?"
    )
    private static let tail = rule(
        "\\s*[(,;.–-]?\\s*\\b(?:portare|ricordar\\w*|per (?:tutti|gli assenti|i ragazzi|chi|il gruppo|gli alunni|la classe)|assenti|gruppo [a-z0-9]\\b|solo (?:gli|i|per)|durata|con (?:l'uso |uso )?(?:della |la )?calcolatrice|valida per|con voto|buono studio|buon lavoro|prevista?|programmata|fissata)\\b.*$"
    )
    private static let declared = rule("^\\s*(?:gli )?(?:argoment\\w+|programma|contenuti)(?: (?:della verifica|della prova|da studiare))?\\s*[:–-]\\s*(.+)$")
    private static let generic: Set<String> = [
        "capitolo", "capitoli", "unita", "unit", "modulo", "pagina", "pagine", "programma", "argomenti", "argomento", "svolti", "svolto", "spiegati", "trattati", "fatti", "fatto", "tutto",
        "tutti", "tutta", "classe", "libro", "appunti", "ultimi", "ultima", "ultimo", "lezione", "lezioni", "parte", "prima", "seconda", "terza", "primo", "secondo", "esercizi", "esercizio",
        "scritta", "scritto", "orale", "verifica", "prova", "recupero", "test", "compito", "oggi", "domani", "materia", "teoria", "generale", "voto", "studenti", "alunni", "gruppo", "quadrimestre", "trimestre", "periodo",
    ]

    /// Le parole di un argomento che si possono cercare: non "capitolo 3", "tutto il programma".
    static func isSearchable(_ topic: String) -> Bool { SmartText.topicWords(topic).contains { $0.count >= 3 && !generic.contains($0) } }

    /// L'argomento scritto nel testo di una prova ("Verifica di matematica sui logaritmi" → "Logaritmi"), se c'è.
    static func of(_ notes: String) -> String? { written(notes).map(capitalized) }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// Lo stesso, con le maiuscole e le minuscole del docente: serve dentro a una frase.
    static func written(_ notes: String) -> String? {
        let sentences = SmartText.sentences(notes)
        for sentence in sentences {
            if let match = declared.first(in: sentence), let topic = clean(match.group(1)) { return topic }
        }
        for sentence in sentences {
            if let match = test.first(in: sentence), let topic = clean(sentence.slice(match.range.upperBound)) { return topic }
        }
        // "Verifica di storia. Rivoluzione francese e Napoleone."
        if let first = sentences.firstIndex(where: test.matches), sentences.indices.contains(first + 1) {
            let next = sentences[first + 1]
            if tail.first(in: next)?.range.lowerBound != 0, let topic = clean(next), isSearchable(topic) { return topic }
        }
        return nil
    }

    private static let spaces = TextRule("\\s+")
    private static let digit = TextRule("\\d")
    private static let onlyPreposition = rule("^(?:di|d'|a|al|alla|in|il|la|per|e|con|da|dal)?\\s*$")
    private static let leadingArticle = rule("^(?:(?:di|del|della|dello|dei|degli|delle)\\s+|dell'|d')(?=\\S)")
    private static let testWords: Set<String> = ["scritta", "scritto", "orale", "orali", "verifica", "prova", "classe"]

    private static func clean(_ text: String) -> String? {
        var topic = spaces.replacing(in: hours.replacing(in: withoutDates(text)) { _ in "" }) { _ in " " }.trimmingCharacters(in: .whitespaces)
        for _ in 0..<2 {
            topic = qualifier.removingFirst(in: topic)
            topic = subject.removingFirst(in: topic)
        }
        topic = tail.removingFirst(in: connector.removingFirst(in: topic))
        topic = topic.trimmingCharacters(in: CharacterSet(charactersIn: " :,;.-–•*\t"))
        if topic.hasPrefix("("), topic.hasSuffix(")") { topic = String(topic.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces) }
        if topic.filter({ $0 == "(" }).count != topic.filter({ $0 == ")" }).count {
            topic = topic.filter { $0 != "(" && $0 != ")" }.trimmingCharacters(in: .whitespaces)
        }
        // Resta il nome di una persona o una parola sola senza significato: non è un argomento.
        let words = SmartText.topicWords(topic)
        if !digit.matches(topic), words.allSatisfy(testWords.contains) { return nil }
        if topic.count < 3 || onlyPreposition.matches(topic) { return nil }
        return shortened(leadingArticle.removingFirst(in: topic))
    }

    private static let beforeDate = rule("(?:\\b(?:del|di|il|per il|per|al|dal|in data|giorno|fissata|prevista)\\s*)+$")

    private static func withoutDates(_ text: String) -> String {
        var topic = spaces.replacing(in: text) { _ in " " }.trimmingCharacters(in: .whitespaces)
        let plain = SmartText.ruleText(topic)
        // Le posizioni valgono solo se togliere gli accenti non ha cambiato la lunghezza.
        guard plain.utf16.count == topic.utf16.count + 2 else { return topic }
        for date in SmartDates.find(plain, base: .today).sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
            let before = topic.slice(0, date.range.lowerBound - 1)
            let start = beforeDate.first(in: before)?.range.lowerBound ?? date.range.lowerBound - 1
            topic = topic.slice(0, start) + topic.slice(date.range.upperBound - 1)
        }
        return topic
    }

    /// Un argomento lungo si ferma alla prima pausa utile.
    static func shortened(_ text: String, max: Int = 90) -> String {
        guard text.count > max else { return text }
        let start = text.prefix(max + 1)
        if let cut = start.lastIndex(where: { ",;.:".contains($0) }), text.distance(from: text.startIndex, to: cut) > max / 3 {
            return text[..<cut].trimmingCharacters(in: .whitespaces)
        }
        let words = text.prefix(max)
        return (words.lastIndex(of: " ").map { words[..<$0] } ?? words).trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: Lezioni

    private static let notStudy = rule(
        "^\\s*(?:verific(?:a|he)\\b|compito in classe|test\\b|interrogazion|interrogh|assemblea|sorveglianza|supplenza|sostituzione|uscita|viaggio|consegna|correzione (?:della |delle |del |dei )?(?:verific|compit|test)|vacanz|sciopero|simulazion|prova|lezione non svolta|(?:ripasso|esercitazion[ei]|esercizi|preparazione)(?: generale)? (?:in vista|in preparazione|per|alla|della|pre)\\b.{0,12}(?:verific|compit|test|prova|interrog)|-+\\s*$|\\.+\\s*$)"
    )
    private static let lessonLead = rule("^\\s*(?:spiegazione|introduzione|ripasso|lezione frontale|lezione|continuazione|approfondimento|inizio|fine|conclusione|completamento|esercizi|esercitazione)\\s*(?:(?:su|sul|sui|sugli|sulla|sulle|di|del|della|dei|degli|delle|ai|al|alla|alle|agli|a)\\b\\s*|(?:sull'|dell'|all')|[:–-]\\s*)+")
    private static let exercises = rule("\\s*[,;.(–-]?\\s*\\b(?:eserciz\\w*|ess?\\.|pagg?\\.?|pagin[ae]|n\\.|compiti|correzione)\\b.*$")

    /// La lezione ha un argomento da studiare (non una verifica, un'assemblea o una supplenza).
    static func isStudyTopic(_ topic: String) -> Bool { !notStudy.matches(topic) && !SmartText.topicWords(topic).isEmpty }

    /// L'argomento di una lezione, pronto per una ricerca: senza "Spiegazione:", pagine ed esercizi.
    static func ofLesson(_ topic: String) -> String? {
        guard isStudyTopic(topic), let sentence = SmartText.sentences(topic).first(where: isStudyTopic) else { return nil }
        let plain = exercises.removingFirst(in: lessonLead.removingFirst(in: sentence))
        let result = shortened(capitalized(plain.trimmingCharacters(in: CharacterSet(charactersIn: " :,;.-–\t"))), max: 70)
        return isSearchable(result) ? result : nil
    }

    /// Due testi parlano della stessa cosa: quante radici hanno in comune.
    static func commonStems(_ a: String, _ b: String) -> Int {
        func stems(_ text: String) -> Set<String> { Set(SmartText.topicWords(text).filter { !generic.contains($0) }.map(SmartText.stem)) }
        return stems(a).intersection(stems(b)).count
    }
}
