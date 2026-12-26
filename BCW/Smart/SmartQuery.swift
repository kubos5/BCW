import Foundation

/// Le cose che si possono cercare.
nonisolated enum SearchKind: Int, CaseIterable, Identifiable, Comparable {
    case tests, homework, events, grades, lessons, notices, files, notes, absences

    var id: Int { rawValue }
    static func < (a: SearchKind, b: SearchKind) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .tests: "Verifiche"
        case .homework: "Compiti"
        case .events: "Eventi"
        case .grades: "Voti"
        case .lessons: "Lezioni"
        case .notices: "Bacheca"
        case .files: "Materiale didattico"
        case .notes: "Note"
        case .absences: "Assenze"
        }
    }

    var icon: String {
        switch self {
        case .tests: "clipboardPen"
        case .homework: "book"
        case .events: "calendar"
        case .grades: "graduationCap"
        case .lessons: "bookText"
        case .notices: "megaphone"
        case .files: "folder"
        case .notes: "messageAlert"
        case .absences: "userX"
        }
    }
}

/// I voti che si cercano: "sotto il 6" = da 0 a 6 escluso.
nonisolated struct GradeRange: Hashable {
    var min: Double?
    var max: Double?
    var includesMin = true
    var includesMax = true

    func contains(_ value: Double) -> Bool {
        if let min, includesMin ? value < min : value <= min { return false }
        if let max, includesMax ? value > max : value >= max { return false }
        return true
    }
}

/// Un pezzo della frase che BCW ha capito, da mostrare e da togliere ("Matematica", "Gennaio").
nonisolated struct QueryTerm: Hashable, Identifiable {
    let label: String
    let icon: String
    /// Dov'è scritto nel testo (`SmartQuery.text`).
    let ranges: [Range<Int>]
    var id: String { label }
}

/// Una ricerca scritta a parole: "verifiche di matematica a gennaio", "voti sotto il 6". Le regole riconoscono
/// cosa si cerca, la materia, i giorni e i voti; quello che resta (`words`) si cerca nei testi.
struct SmartQuery: Equatable {
    /// Il testo letto, con gli errori di battitura corretti e uno spazio prima e dopo.
    var text: String
    var kinds: [SearchKind] = []
    var subjects: [Subject] = []
    var from: LocalDay?
    var to: LocalDay?
    var grades: GradeRange?
    /// Solo interrogazioni e voti orali.
    var onlyOral = false
    /// Dal voto più alto (1) o dal più basso (-1).
    var gradeOrder = 0
    var words: [String] = []
    var terms: [QueryTerm] = []
    /// Il testo da cercare tale e quale: con la ricerca a frasi spenta, o se nella frase non c'è altro.
    var phrase: String?
    /// Le parole corrette, con quelle scritte dall'utente.
    var corrections: [String: String] = [:]

    var isCorrected: Bool { !corrections.isEmpty }
    var hasFilters: Bool { !kinds.isEmpty || !subjects.isEmpty || from != nil || to != nil || grades != nil }

    /// La ricerca di prima della 4.2: il testo così com'è.
    static func plain(_ query: String) -> SmartQuery {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return SmartQuery(text: " \(query) ", phrase: query)
    }

    private static let letters = TextRule("\\p{L}+")
    private static let spaces = TextRule("\\s+")

    private func text(without ranges: [Range<Int>]) -> String {
        var rest = Remaining(text)
        for range in ranges { rest.take(range) }
        return rest.text
    }

    private static func collapsed(_ text: String) -> String {
        spaces.replacing(in: text) { _ in " " }.trimmingCharacters(in: .whitespaces)
    }

    /// Il testo da scrivere nel campo dopo aver tolto un pezzo.
    func removing(_ term: QueryTerm) -> String { Self.collapsed(text(without: term.ranges)) }

    /// Ciò che resta della frase senza i pezzi capiti ("lezioni su come funziona il cuore"): si cerca per significato. Con le
    /// parole dell'utente: un modello ne conosce molte più del registro, e una "corretta" potrebbe essere giusta.
    var meaning: String {
        guard !words.isEmpty else { return "" }
        let rest = text(without: terms.flatMap(\.ranges))
        return Self.collapsed(Self.letters.replacing(in: rest) { corrections[$0.text] ?? $0.text })
    }

    /// Le stesse parole senza filtri: quando nessuna cosa risponde a tutta la frase.
    var loose: SmartQuery {
        SmartQuery(text: text, words: SmartText.words(text).filter { !Self.filler.contains($0) && !SmartText.stopWords.contains($0) })
    }

    // MARK: Le regole

    /// Il testo ancora da leggere: le parti già lette diventano spazi, così nessuna regola le legge due volte.
    private struct Remaining {
        private var units: [UInt16]

        init(_ text: String) { units = Array(text.utf16) }

        var text: String { String(decoding: units, as: UTF16.self) }

        mutating func take(_ range: Range<Int>) {
            for index in range.clamped(to: units.indices) { units[index] = 0x20 }
        }
    }

    private static let number = "(\\d{1,2}(?:[.,]\\d{1,2})?|uno|due|tre|quattro|cinque|sei|sette|otto|nove|dieci)(½|\\+|-)?(?![\\p{L}\\d])"
    private static let numberWords = ["uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci"]

    private static let kindWords: [(kind: SearchKind, rule: TextRule)] = [
        (SearchKind.tests, "verific(?:a|he)(?: (?:scritt[ae]|oral[ei]))?|compit[oi] in classe|test|prov[ae] (?:scritt[ae]|oral[ei])|interrogazion[ei](?: programmat[ae])?"),
        (SearchKind.homework, "compit[oi](?: (?:per|a) casa)?"),
        (SearchKind.events, "event[oi]"),
        (SearchKind.grades, "vot[oi]|valutazion[ei]|insufficienz[ae]|insufficient[ei]|sufficient[ei]"),
        (SearchKind.lessons, "lezion[ei]|argoment[oi](?: (?:svolt[oi]|spiegat[oi]|fatt[oi]))?|spiegazion[ei]"),
        (SearchKind.notices, "comunicazion[ei]|circolar[ei]|bacheca|avvis[oi]"),
        (SearchKind.files, "material[ei](?: didattic[oi])?|file|dispens[ae]|slide|pdf"),
        (SearchKind.notes, "not[ae](?: disciplinar[ei])?|annotazion[ei]|richiam[oi]"),
        (SearchKind.absences, "assenz[ae]|assente|ritard[oi]|uscit[ae](?: anticipat[ae])?"),
    ].map { ($0.0, TextRule("\\b(?:\($0.1))\\b")) }

    private static let oral = TextRule("\\binterrogazion[ei]\\b|\\boral[ei]\\b")
    private static let below = TextRule("\\b(?:(?:sotto|inferior[ei]|minor[ei]|piu bass[oi]|meno|al di sotto)(?: a| al| all'| di| del| dell'| il| l')? ?|(?:<) ?)\(number)(?![\\d/])")
    private static let above = TextRule("(?:\\b(?:sopra|superior[ei]|maggior[ei]|piu alt[oi]|piu|oltre|al di sopra)(?: a| al| all'| di| del| dell'| il| l')? ?|(?:>) ?)\(number)(?![\\d/])")
    private static let atLeast = TextRule("\\b(?:almeno|minimo|dal|dall'|da) ?(?:il |l'|un )?\(number)(?: in su| in poi)?(?![\\d/])")
    private static let atMost = TextRule("\\b(?:al massimo|massimo|fino al|fino all'|fino a) ?(?:il |l'|un )?\(number)(?: in giu)?(?![\\d/])")
    private static let between = TextRule("\\b(?:tra|fra|dal|da) (?:il |l'|un )?\(number) (?:e|al|a|ed) (?:il |l'|un )?\(number)(?![\\d/])")
    private static let alone = TextRule("(?<= )\(number)(?= )")
    private static let exactly = TextRule("\\b(?:vot[oi]|preso|un|gli|i|l'|il) ?\(number)(?![\\d/ª°]| ?(?:/|gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre))\\b")
    private static let failing = TextRule("\\b(?:insufficienz[ae]|insufficient[ei])\\b")
    private static let passing = TextRule("\\bsufficient[ei]\\b")
    private static let best = TextRule("\\b(?:miglior[ei]?|(?:piu )?alt[oi])\\b")
    private static let worst = TextRule("\\b(?:peggior[ei]?|(?:piu )?bass[oi])\\b")

    private static let months = "(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre)"
    private static let lead = TextRule("(?:(?:a|ad|di|d'|in|del|nel|nel mese di|del mese di|per|durante|da|dal|dall'|entro|fino a|fino al|dopo|prima di|dopo il|prima del|il) ?)+$")
    private static let dateAfter = TextRule("^ (?:di )?(?:\(months)|giorni|settiman|mes|ore)")
    private static let monthRange = TextRule("\\b(?:tra|fra|da|dal) \(months) (?:e|ed|a|ad|al) \(months)(?: (\\d{4}))?\\b")
    private static let month = TextRule("\\b((?:a partire da|da|dopo|prima di|entro|fino ad?) )?(?:(?:a|ad|di|in|nel mese di|del mese di|per|durante) )?\(months)(?: (\\d{4}))?\\b")
    private static let week = TextRule("\\b(?:(?:di|in|per|nella|della|durante la|la) )?(?:(quest[ao]|prossim[ao]|scors[ao]) settimana|settimana (prossima|scorsa|passata))\\b")
    private static let monthly = TextRule("\\b(?:(?:di|in|per|nel|del|il) )?(?:(questo|prossimo|scorso) mese|mese (prossimo|scorso|passato))\\b")
    private static let lastDays = TextRule("\\b(?:(?:di|in|negli|nelle|nell'|degli|delle|dell'|gli|le|l') ?)?(ultim[ioae]|prossim[ioae]) ?(\\d{1,3}|due|tre|quattro|cinque|sei|dieci)? (giorni|settimane|settimana|mesi|mese)\\b")
    private static let coming = TextRule("\\b(?:prossim[ioae]|futur[ioae]|in arrivo|in programma|da fare|che mancano|che ho ancora)\\b")
    private static let gone = TextRule("\\b(?:passat[ioae]|scors[ioae]|precedent[ei]|vecchi[eo]?|gia fatt[ioae]|ultim[ioae])\\b")
    private static let term = TextRule("\\b(?:(?:di|in|del|nel|nell'|dell'|per il|il) ?)?(?:(primo|secondo|terzo|ultimo|1|2|3|i|ii|iii)[°º^]? )?(trimestre|quadrimestre|pentamestre|periodo)\\b")
    private static let span = TextRule("\\b(?:dal|da|tra il|fra il|tra|fra)\\b.{0,3}$")
    private static let datePreposition = TextRule("\\b(?:dal|al|entro|del|il|giorno)\\b")
    private static let afterAtEnd = TextRule("\\bdopo(?: il)?$")
    private static let untilAtEnd = TextRule("\\b(?:prima del?|entro|fino al?)$")
    private static let articleAtStart = TextRule("^(?:di|in|negli|nelle|degli|delle|gli|le|nell'|dell'|l') ?")

    /// Parole della domanda, non di quello che si cerca.
    private static let filler = Set((
        "mostra mostrami cerca cercami trova trovami dammi fammi vedere voglio vorrei quali quale quando quanto quanti quante dove cosa come perche ho hai abbiamo avuto preso presi fatto fatti fatta fatte sono "
            + "stato stata stati state era erano ci tutto tutti tutte tutta mio mia miei mie nostro nostri registro classe prof professore professoressa docente insegnante della sulla riguardo circa "
            + "quest questo questa questi queste anno scolastico mi mia c'e ce qual parla parlato spiegato spiegata spiegati studiato studiata studiati programma programmate programmati svolto svolti svolta trattato giorno giorni verso piu meno "
            + "ultimo ultimi ultima ultime prossimo prossimi prossima prossime"
    ).split(separator: " ").map(String.init))

    /// Le parole che le regole conoscono: non sono errori di battitura, e gli errori si correggono con loro.
    static let vocabulary = Set((
        "verifica verifiche interrogazione interrogazioni compito compiti evento eventi voto voti valutazione valutazioni insufficienza insufficienze insufficienti insufficiente sufficienti sufficiente lezione lezioni argomento argomenti "
            + "spiegazione comunicazione comunicazioni circolare circolari bacheca avviso avvisi materiale materiali didattico dispensa dispense slide nota note disciplinare disciplinari annotazione annotazioni richiamo richiami "
            + "assenza assenze ritardo ritardi uscita uscite anticipata anticipate scritto scritta scritte orale orali prova prove gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre dicembre "
            + "lunedi martedi mercoledi giovedi venerdi sabato domenica oggi domani dopodomani ieri settimana settimane mese mesi giorni questa questo prossima prossimo prossime prossimi scorsa scorso ultimi ultime ultimo ultima "
            + "trimestre quadrimestre pentamestre primo secondo sotto sopra inferiori superiori maggiori minori almeno massimo migliori peggiori "
            + "matematica fisica italiano latino greco inglese francese tedesco spagnolo storia geografia filosofia scienze chimica biologia informatica diritto economia religione musica arte disegno tecnologia motorie ginnastica "
            + "programmate programmata casa arrivo"
    ).split(separator: " ").map(String.init)).union(SmartText.stopWords).union(filler)

    /// Minuscole senza accenti, una lettera per lettera: le posizioni restano quelle del testo (già composto).
    nonisolated static func fold(_ text: String) -> String {
        var units = Array(text.utf16)
        for index in units.indices {
            switch units[index] {
            case 0x41...0x5A: units[index] += 0x20
            case 0..<0x80: break
            case 0x2019, 0x2018: units[index] = 0x27
            case let unit:
                guard let scalar = UnicodeScalar(unit),
                      let first = String(Character(scalar)).decomposedStringWithCanonicalMapping.lowercased().utf16.first else { break }
                units[index] = first
            }
        }
        return String(decoding: units, as: UTF16.self).replacingOccurrences(of: "`", with: "'")
    }

    private static let longWord = TextRule("\\p{L}{4,}")

    /// Corregge gli errori di battitura con le parole del registro (`known`): una parola che c'è già, o che è
    /// l'inizio di un'altra (si sta ancora scrivendo), resta com'è.
    static func corrected(_ query: String, known: [String: Int]) -> String {
        longWord.replacing(in: query) { match in
            let word = fold(match.text)
            if vocabulary.contains(word) || known[word] != nil || vocabulary.contains(where: { $0.hasPrefix(word) })
                || known.keys.contains(where: { $0.contains(word) }) { return match.text }
            // "Funziona" non è "funzioni" scritto male: è la stessa parola con un'altra desinenza, e si trova lo stesso.
            let stem = SmartText.stem(word)
            if known.keys.contains(where: { $0.count >= 5 && $0.first == word.first && SmartText.stem($0) == stem }) { return match.text }
            let allowed = SmartText.allowedTypos(word.count)
            var best: (word: String, score: Double)?
            func consider(_ candidate: String, _ bonus: Double) {
                guard candidate.count >= 4, abs(candidate.count - word.count) <= allowed, candidate.first == word.first || candidate.count >= 6 else { return }
                let distance = SmartText.editDistance(word, candidate, max: allowed)
                guard distance <= allowed else { return }
                let score = Double(distance) - bonus
                // A parità, sempre la stessa: l'ordine di un dizionario cambia a ogni avvio.
                if best.map({ (score, candidate) < ($0.score, $0.word) }) ?? true { best = (candidate, score) }
            }
            for candidate in vocabulary { consider(candidate, 0.5) }
            for (candidate, count) in known { consider(candidate, Double(min(count, 20)) * 0.02) }
            return best?.word ?? match.text
        }
    }

    static func parse(_ query: String, subjects: SchoolSubjects, periods: [Period], today: LocalDay, known: [String: Int] = [:]) -> SmartQuery {
        let clean = collapsed(query.precomposedStringWithCanonicalMapping)
        let fixed = corrected(clean, known: known)
        var corrections: [String: String] = [:]
        if fixed != clean {
            // La correzione cambia parole intere, una per una.
            for (new, old) in zip(letters.all(in: fixed), letters.all(in: clean)) where new.text != old.text { corrections[new.text] = old.text }
        }
        let text = " \(fixed) "
        var rest = Remaining(fold(text))
        var terms: [QueryTerm] = []

        // Cosa si cerca.
        var kinds: [SearchKind] = []
        var isOral = false
        var grades: GradeRange?
        for (kind, rule) in kindWords {
            // "compiti in classe" è già una verifica; "nota" dentro "nota 7" non succede.
            for match in rule.all(in: rest.text) {
                if !kinds.contains(kind) { kinds.append(kind) }
                if oral.matches(match.text) { isOral = true }
                let isFailing = failing.matches(match.text)
                if kind == .grades {
                    if isFailing { grades = GradeRange(max: 6, includesMax: false) } else if passing.matches(match.text) { grades = GradeRange(min: 6) }
                }
                let label = if isOral, kind == .tests {
                    "Interrogazioni"
                } else if kind == .absences, match.text.hasPrefix("ritard") {
                    "Ritardi"
                } else if kind == .absences, match.text.hasPrefix("uscit") {
                    "Uscite"
                } else {
                    isFailing ? "Insufficienze" : kind.title
                }
                if !terms.contains(where: { $0.label == label }) { terms.append(QueryTerm(label: label, icon: kind.icon, ranges: [match.range])) }
                rest.take(match.range)
            }
        }
        // "voti orali": l'aggettivo dopo.
        if kinds.contains(.grades), let match = oral.first(in: rest.text) {
            isOral = true
            terms.append(QueryTerm(label: "Orali", icon: "person", ranges: [match.range]))
            rest.take(match.range)
        }

        // I voti: "sotto il 6". I numeri vicino a un mese sono giorni.
        if grades == nil, kinds.isEmpty || kinds.contains(.grades) {
            let isExplicit = kinds.contains(.grades)
            if let found = gradeRange(in: rest.text, isExplicit: isExplicit) {
                grades = found.range
                if !isExplicit { kinds.append(.grades) }
                terms.append(QueryTerm(label: found.label, icon: "target", ranges: [found.position]))
                rest.take(found.position)
            }
        }
        var order = 0
        if kinds.contains(.grades) {
            if let match = best.first(in: rest.text) {
                order = 1
                terms.append(QueryTerm(label: "Dal più alto", icon: "trendingUp", ranges: [match.range]))
                rest.take(match.range)
            } else if let match = worst.first(in: rest.text) {
                order = -1
                terms.append(QueryTerm(label: "Dal più basso", icon: "trendingDown", ranges: [match.range]))
                rest.take(match.range)
            }
        }

        // Quando.
        let looksBack = !kinds.isEmpty && kinds.allSatisfy { $0 >= .grades }
        let dates = readDates(rest.text, today: today, periods: periods, looksBack: looksBack)
        if let dates {
            terms.append(QueryTerm(label: dates.label, icon: "calendar", ranges: [dates.range]))
            rest.take(dates.range)
        }

        // La materia.
        let mentions = subjects.mentions(rest.text)
        for mention in mentions {
            let label = mention.subjects.count == 1 ? SubjectNames.short(mention.subjects[0].name)
                : text.slice(mention.range.lowerBound, mention.range.upperBound).trimmingCharacters(in: .whitespaces).capitalizedFirst
            terms.append(QueryTerm(label: label, icon: "bookText", ranges: [mention.range]))
            rest.take(mention.range)
        }

        let words = SmartText.words(rest.text).filter {
            !filler.contains($0) && !SmartText.stopWords.contains($0) && ($0.count > 1 || $0.allSatisfy(\.isNumber))
        }
        var result = SmartQuery(
            text: text, kinds: kinds, subjects: mentions.flatMap(\.subjects).uniqued(), from: dates?.from, to: dates?.to, grades: grades, onlyOral: isOral,
            gradeOrder: order, words: words, terms: terms.sorted { $0.ranges[0].lowerBound < $1.ranges[0].lowerBound }, corrections: corrections
        )
        // Solo parole vuote ("la", "come"): si cerca il testo com'è.
        if !result.hasFilters, words.isEmpty { result.phrase = clean }
        return result
    }

    /// I voti chiesti nella frase. `isExplicit`: si parla già di voti, quindi anche un numero solo lo è.
    private static func gradeRange(in text: String, isExplicit: Bool) -> (range: GradeRange, label: String, position: Range<Int>)? {
        func value(_ match: TextMatch, _ group: Int) -> Double? {
            let token = match.group(group)
            let word = numberWords.firstIndex(of: token).map { Double($0 + 1) }
            guard let base = Double(token.replacingOccurrences(of: ",", with: ".")) ?? word else { return nil }
            let extra = switch match.group(group + 1) { case "½": 0.5; case "+": 0.25; case "-": -0.25; default: 0.0 }
            return (0...10).contains(base + extra) ? base + extra : nil
        }
        func read(_ match: TextMatch?, upper: Bool = false, _ make: (Double, Double) -> (GradeRange, String)) -> (range: GradeRange, label: String, position: Range<Int>)? {
            guard let match, !dateAfter.matches(text.slice(match.range.upperBound)), let first = value(match, 1) else { return nil }
            var second = first
            if upper {
                guard let end = value(match, 3) else { return nil }
                second = end
            }
            let (range, label) = make(first, second)
            return (range, label, match.range)
        }
        let short = GradeFormat.short
        if let found = read(below.first(in: text), { a, _ in (GradeRange(max: a, includesMax: false), "Sotto il \(short(a))") })
            ?? read(above.first(in: text), { a, _ in (GradeRange(min: a, includesMin: false), "Sopra il \(short(a))") }) { return found }
        guard isExplicit else { return nil }
        return read(between.first(in: text), upper: true) { a, b in (GradeRange(min: Swift.min(a, b), max: Swift.max(a, b)), "Da \(short(a)) a \(short(b))") }
            ?? read(atMost.first(in: text)) { a, _ in (GradeRange(max: a), "Fino a \(short(a))") }
            ?? read(atLeast.first(in: text)) { a, _ in (GradeRange(min: a), "Almeno \(short(a))") }
            ?? read(alone.first(in: text) ?? exactly.first(in: text)) { a, _ in
                // "Voto 7" comprende 7-, 7+ e 7½.
                (a == a.rounded() ? GradeRange(min: a - 0.25, max: a + 0.75, includesMax: false) : GradeRange(min: a, max: a), "Voto \(short(a))")
            }
    }

    // MARK: Quando

    private struct Dated {
        var from: LocalDay?
        var to: LocalDay?
        let label: String
        let range: Range<Int>
    }

    private static func endOfMonth(_ day: LocalDay) -> LocalDay { firstOfMonth(day, adding: 1) - 1 }

    private static func firstOfMonth(_ day: LocalDay, adding months: Int = 0) -> LocalDay {
        let index = day.year * 12 + day.month - 1 + months
        return LocalDay(index / 12, index % 12 + 1, 1)!
    }

    private static func adding(months: Int, to day: LocalDay) -> LocalDay {
        let first = firstOfMonth(day, adding: months)
        return first + min(day.day, LocalDay.length(ofMonth: first.month, year: first.year)) - 1
    }

    /// Di quando si parla: "scorsa", "prossima" o "questa".
    private static func offset(_ word: String) -> Int { word.hasPrefix("pross") ? 1 : word.hasPrefix("quest") ? 0 : -1 }

    private static func readDates(_ text: String, today: LocalDay, periods: [Period], looksBack: Bool) -> Dated? {
        let startYear = today.month >= 9 ? today.year : today.year - 1
        // Un mese senza anno è quello dell'anno scolastico in corso.
        func first(_ name: String, _ year: Int?) -> LocalDay {
            let month = (SmartDates.months.firstIndex(of: name) ?? 0) + 1
            return LocalDay(year ?? (month >= 9 ? startYear : startYear + 1), month, 1)!
        }
        func title(_ name: String, _ year: String) -> String { name.capitalizedFirst + (year.isEmpty ? "" : " \(year)") }

        if let match = monthRange.first(in: text) {
            let year = Int(match.group(3))
            let a = first(match.group(1), year)
            let b = endOfMonth(first(match.group(2), year))
            return Dated(from: Swift.min(a, b), to: Swift.max(a, b), label: "\(title(match.group(1), "")) – \(match.group(2))", range: match.range)
        }
        if let match = term.first(in: text) {
            let dated = periods.filter { $0.start != nil && $0.end != nil }.sorted { $0.start! < $1.start! }
            let index: Int? = switch match.group(1) {
            case "primo", "1", "i": 0
            case "secondo", "2", "ii": 1
            case "terzo", "3", "iii": 2
            case "ultimo": dated.count - 1
            default: nil
            }
            let period = if let index {
                dated.indices.contains(index) ? dated[index] : nil
            } else {
                dated.first { $0.name.localizedCaseInsensitiveContains(match.group(2)) } ?? dated.first { $0.contains(today.date) }
            }
            if let period, let start = period.start, let end = period.end {
                return Dated(from: LocalDay(start), to: LocalDay(end), label: period.name, range: match.range)
            }
        }
        if let match = week.first(in: text) {
            let offset = offset(match.groups[1] ?? match.group(2))
            let start = today.startOfWeek + 7 * offset
            let label = switch offset { case 1: "Settimana prossima"; case 0: "Questa settimana"; default: "Settimana scorsa" }
            return Dated(from: start, to: start + 6, label: label, range: match.range)
        }
        if let match = monthly.first(in: text) {
            let start = firstOfMonth(today, adding: offset(match.groups[1] ?? match.group(2)))
            return Dated(from: start, to: endOfMonth(start), label: title(SmartDates.months[start.month - 1], ""), range: match.range)
        }
        if let match = lastDays.first(in: text) {
            let words = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "dieci": 10]
            let count = (Int(match.group(2)) ?? words[match.group(2)] ?? 1) * (match.group(1).hasPrefix("pross") ? 1 : -1)
            let unit = match.group(3)
            let other = unit.hasPrefix("giorn") ? today + count : unit.hasPrefix("sett") ? today + 7 * count : adding(months: count, to: today)
            let label = articleAtStart.removingFirst(in: match.text.trimmingCharacters(in: .whitespaces)).capitalizedFirst
            return Dated(from: Swift.min(today, other), to: Swift.max(today, other), label: label, range: match.range)
        }

        // Giorni precisi: "il 12 gennaio", "dal 3 al 10 dicembre", "lunedì".
        let days = SmartDates.find(text, base: today).filter { $0.explicit || $0.preposition.map(datePreposition.matches) == true }
        if let mention = days.first {
            func day(_ date: DateMention) -> LocalDay {
                // "lunedì" da solo, cercando qualcosa di già successo, è quello passato.
                let written = text.slice(date.range.lowerBound, date.range.upperBound)
                let isWeekday = !written.contains(where: \.isNumber) && SmartDates.weekdays.contains(where: written.contains)
                return isWeekday && looksBack && date.from > today ? date.from - 7 : date.from
            }
            let range = (lead.first(in: text.slice(0, mention.range.lowerBound))?.range.lowerBound ?? mention.range.lowerBound)..<mention.range.upperBound
            let start = day(mention)
            let preposition = mention.preposition ?? ""
            let before = SmartDates.trimmedEnd(text.slice(0, mention.range.lowerBound))
            if days.count > 1, preposition.hasPrefix("da") || span.matches(before + " ") {
                // "dal 3 al 10 dicembre": il mese è scritto una volta sola.
                let end = day(days[1])
                var from = start
                if !mention.explicit, let same = LocalDay(end.year, end.month, start.day) { from = same > end ? adding(months: -1, to: same) : same }
                return Dated(from: Swift.min(from, end), to: Swift.max(from, end), label: "\(from.shortDay) – \(end.shortDay)",
                             range: range.lowerBound..<days[1].range.upperBound)
            }
            if preposition.hasPrefix("dal") || preposition.hasPrefix("a partire") || afterAtEnd.matches(before) {
                return Dated(from: start, label: SmartText.elided("Dal \(start.dayMonth)"), range: range)
            }
            if preposition.hasPrefix("entro") || preposition.hasPrefix("fino") || untilAtEnd.matches(before) {
                return Dated(to: start, label: SmartText.elided("Fino al \(start.dayMonth)"), range: range)
            }
            let label = switch start - today { case 0: "Oggi"; case 1: "Domani"; case -1: "Ieri"; default: start.longDay.capitalizedFirst }
            return Dated(from: start, to: start, label: label, range: range)
        }
        if let match = month.first(in: text) {
            let name = match.group(2)
            let start = first(name, Int(match.group(3)))
            let lead = match.group(1)
            if lead.hasPrefix("dopo") { return Dated(from: endOfMonth(start) + 1, label: "Dopo \(name)", range: match.range) }
            if lead.hasPrefix("da") || lead.hasPrefix("a partire") { return Dated(from: start, label: "Da \(name)", range: match.range) }
            if lead.hasPrefix("prima") { return Dated(to: start - 1, label: "Prima di \(name)", range: match.range) }
            if lead.hasPrefix("entro") || lead.hasPrefix("fino") { return Dated(to: endOfMonth(start), label: "Fino a \(name)", range: match.range) }
            return Dated(from: start, to: endOfMonth(start), label: title(name, match.group(3)), range: match.range)
        }
        if let match = coming.first(in: text) { return Dated(from: today, label: "Da oggi in poi", range: match.range) }
        // "gli ultimi voti" non è un filtro: sono già in ordine dal più recente.
        if let match = gone.first(in: text), !match.text.hasPrefix("ultim") { return Dated(to: today - 1, label: "Già passati", range: match.range) }
        return nil
    }
}
