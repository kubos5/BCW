import Foundation

/// Come si racconta un evento dentro a una frase: "un'assemblea di istituto" (dopo "c'è"), "gli scrutini" (dopo "ci sono").
nonisolated struct EventPhrase: Hashable {
    let text: String

    var isPlural: Bool { Self.plural.matches(text) }

    init(_ text: String) { self.text = text }

    /// "La correzione della verifica" senza la materia non dice quale.
    func about(_ subject: String?) -> EventPhrase {
        guard text == Self.correction, let subject else { return self }
        return EventPhrase("\(text) di \(SubjectNames.inSentence(subject))")
    }

    private static let correction = "la correzione della verifica"
    private static let plural = TextRule("^(?:i|gli|le|dei|degli|delle|due|tre) ", ignoringCase: true)

    /// Gli eventi di una scuola: come cominciano (testo di `normalized`), come si dicono e se il resto del testo serve.
    private struct Kind {
        let rule: TextRule
        let text: String
        let hasTail: Bool

        init(_ pattern: String, _ text: String, _ hasTail: Bool = false) {
            rule = TextRule("^(?:- |• )?(?:\(pattern))(?![\\p{L}\\p{N}])")
            self.text = text
            self.hasTail = hasTail
        }
    }

    private static let kinds = [
        Kind("assemblea (?:di |d'|dell'|d’)?istituto", "un'assemblea di istituto"), Kind("assemblea (?:di |della )?classe", "un'assemblea di classe"),
        Kind("assemblea sindacale", "un'assemblea sindacale"), Kind("assemblea", "un'assemblea", true),
        Kind("consiglio (?:di |della )?classe", "il consiglio di classe"), Kind("consiglio (?:di |d')?istituto", "il consiglio di istituto"),
        Kind("collegio (?:dei )?docenti", "il collegio dei docenti"), Kind("scrutin[io]", "gli scrutini", true),
        Kind("uscita (?:didattica|scolastica|sul territorio)", "un'uscita didattica", true), Kind("(?:uscita anticipata|si esce prima)", "un'uscita anticipata", true),
        Kind("(?:entrata|ingresso) posticipat[ao]", "un'entrata posticipata", true), Kind("uscita", "un'uscita", true),
        Kind("viaggio (?:di |d')istruzione", "il viaggio di istruzione", true), Kind("viaggio", "un viaggio", true), Kind("gita", "la gita", true),
        Kind("visita guidata", "una visita guidata", true), Kind("visita", "una visita", true), Kind("sciopero", "uno sciopero", true),
        Kind("incontro", "un incontro", true), Kind("conferenza", "una conferenza", true), Kind("seminario", "un seminario", true), Kind("riunione", "una riunione", true),
        Kind("colloqui[o]? orale", ""), Kind("colloqui", "i colloqui", true), Kind("ricevimento", "il ricevimento", true),
        Kind("spettacolo teatrale", "uno spettacolo teatrale", true), Kind("spettacolo", "uno spettacolo", true), Kind("(?:a )?teatro", "uno spettacolo a teatro"),
        Kind("(?:al )?cinema", "un film al cinema"), Kind("(?:proiezione|visione) (?:del |di un )?film", "la visione di un film"), Kind("concerto", "un concerto", true), Kind("mostra", "una mostra", true),
        Kind("open day", "l'open day"), Kind("(?:attivita di |incontro di |giornata di )?orientamento", "l'orientamento", true), Kind("(?:attivita di |attivita )?pcto", "un'attività di PCTO"),
        Kind("corso (?:di |sulla |sul )?(?:sicurezza)", "il corso sulla sicurezza"), Kind("corso", "un corso", true), Kind("sportello", "lo sportello", true), Kind("progetto", "un progetto", true),
        Kind("(?:prova|prove|simulazione) (?:di |d')?evacuazione", "una prova di evacuazione"), Kind("(?:prov[ae] )?invalsi|prov[ae] invalsi", "le prove INVALSI"),
        Kind("olimpiadi", "le olimpiadi", true), Kind("torneo", "un torneo", true), Kind("gara", "una gara", true), Kind("gare", "le gare", true), Kind("festa", "una festa", true),
        Kind("elezioni", "le elezioni", true), Kind("fot[oa] di classe", "la foto di classe"), Kind("premiazione", "una premiazione", true), Kind("laboratorio", "un laboratorio", true),
        Kind("(?:correzione|riconsegna|consegna|restituzione) (?:della |delle |dei |del |in classe )*(?:verific[ah]e?|compit[oi] in classe)(?: corrett[ei])?", correction),
        Kind("esame", "un esame", true), Kind("lezione", "una lezione", true), Kind("supplenza", ""), Kind("commemorazione", "una commemorazione", true), Kind("giornata", "la giornata", true),
    ]
    /// Il resto del testo entra nella frase solo se si lega da sé: "al museo egizio", "con la polizia postale".
    private static let tail = TextRule("^ (?:a|ad|al|alla|allo|ai|agli|alle|con|coi|col|di|del|della|dello|dei|degli|delle|in|nel|nella|sul|sulla|sui|sugli|sulle|su|per|presso|da|dal|dalla) \\S|^ (?:all'|dell'|d'|sull'|nell'|dall')\\S")
    /// Orari e giorni stanno già nell'evento.
    private static let time = TextRule("(?:\\s*[(,–-]?\\s*)\\b(?:(?:dalle|alle|dall'|all'|dal|dalla|alla|dell[ae]|nella|fino alle)? ?(?:ore|h\\.?) ?\\d.*|(?:dalle|alle|fino alle) \\d.*|(?:alla|dalla|nella|durante la|in) (?:prim|second|terz|quart|quint|sest|ultim|\\d)\\S* or[ae].*|(?:di |del |il |per )?(?:oggi|domani|(?:luned|marted|mercoled|gioved|venerd)[iì]|sabato|domenica)\\b.*|(?:il|del|dal) \\d{1,2}.*)$", ignoringCase: true)
    private static let spaces = TextRule("\\s+")
    private static let maximum = 60

    /// Come si dice un evento secondo le regole; `nil` se il testo non è di quelli che si conoscono.
    init?(notes: String) {
        guard let first = SmartText.sentences(notes).first else { return nil }
        let sentence = Self.spaces.replacing(in: first.trimmingCharacters(in: CharacterSet(charactersIn: " -•*"))) { _ in " " }
        // Tutto maiuscolo sarebbe un urlo in mezzo alla frase.
        let text = sentence.contains(where: \.isLowercase) ? sentence : sentence.lowercased()
        let plain = Self.plain(text)
        for kind in Self.kinds {
            guard let match = kind.rule.first(in: plain) else { continue }
            if kind.text.isEmpty { return nil }
            guard kind.hasTail, plain.utf16.count == text.utf16.count else {
                self.text = kind.text
                return
            }
            // I due punti e le parentesi aprono i dettagli.
            let after = text.slice(match.range.upperBound).prefix { !":(;–,!".contains($0) }
            let rest = SmartDates.trimmedEnd(Self.time.replacing(in: String(after)) { _ in "" })
            let bare = " " + Self.plain(rest).trimmingCharacters(in: .whitespaces)
            self.text = Self.tail.matches(bare) && kind.text.count + rest.count <= Self.maximum ? kind.text + rest : kind.text
            return
        }
        return nil
    }

    private static func plain(_ text: String) -> String { SmartText.normalized(text).replacingOccurrences(of: "’", with: "'") }

    /// "Domani c'è un incontro": il modello a volte ripete l'inizio della frase.
    private static let opening = TextRule("^(?:domani )?(?:c'è|ci sono) ", ignoringCase: true)
    private static let article = TextRule("^(?:un|uno|una|il|lo|la|i|gli|le|dei|degli|delle|due|tre) \\S|^(?:un'|l')\\S")

    /// La frase di un modello, se dice solo cose che ci sono nell'evento: ogni parola che conta deve venire dal testo
    /// e i numeri devono essere gli stessi.
    static func checked(_ answer: String, notes: String) -> EventPhrase? {
        var text = answer.trimmingCharacters(in: CharacterSet(charactersIn: " \"«».\n\t")).replacingOccurrences(of: "’", with: "'")
        text = time.replacing(in: opening.removingFirst(in: text)) { _ in "" }
        text = text.prefix(1).lowercased() + text.dropFirst()
        guard (6...(maximum + 10)).contains(text.count), article.matches(SmartText.normalized(text)), !text.contains(where: { ".:;!?\n".contains($0) }) else { return nil }
        let source = SmartText.words(notes)
        let known = source.map(SmartText.stem)
        func isKnown(_ word: String) -> Bool {
            let root = SmartText.stem(word)
            return known.contains { $0 == root || (root.count >= 4 && $0.count >= 4 && ($0.hasPrefix(root) || root.hasPrefix($0))) }
        }
        // Si guarda la risposta intera: chi inventa un'ora può avere inventato anche il resto.
        guard SmartText.words(answer).filter({ $0.allSatisfy(\.isNumber) }).allSatisfy(source.contains) else { return nil }
        let meaningful = SmartText.topicWords(text)
        guard !meaningful.isEmpty, meaningful.allSatisfy(isKnown) else { return nil }
        return EventPhrase(text)
    }
}
