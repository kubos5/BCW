import Foundation

/// Il testo dei docenti preparato per le regole: frasi, parole, radici ed errori di battitura.
nonisolated enum SmartText {
    /// Minuscole, senza accenti e senza spazi attorno.
    static func normalized(_ text: String) -> String { TimetableEntry.normalized(text) }

    private static let spaces = TextRule("\\s+")

    /// Testo pronto per le regole: minuscole, senza accenti e con un solo spazio tra le parole. Ha uno spazio
    /// all'inizio e uno alla fine, così le regole trovano sempre il confine di una parola.
    static func ruleText(_ text: String) -> String {
        let plain = normalized(text)
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'").replacingOccurrences(of: "`", with: "'")
        return " " + spaces.replacing(in: plain) { _ in " " } + " "
    }

    /// Le abbreviazioni con il punto dopo cui la frase continua ("pag. 12", "verif. di storia").
    private static let abbreviations = TextRule("\\b(?:pag|pagg|pg|pgg|p|pp|es|ess|ex|exx|eser|eserc|n|nn|num|cap|capp|par|parr|verif|ver|interr|prof|prof\\.ssa|ssa|sig|dott|ecc|ed|sc|st|lab|mat|ita|ing|fil|fis|art|max|min|ca|a|c|s|rec|circ|prot|ss|v|lgs|d)$")
    private static let listNumber = TextRule("(?:^|\\s)\\d{1,2}$")

    /// Le frasi di un testo com'è scritto: divise dagli a capo, dai punti e dai punti e virgola.
    static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        for part in text.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline) {
            let line = String(part)
            let units = Array(line.utf16)
            let lower = line.lowercased()
            let source = lower.utf16.count == units.count ? lower : line
            var start = 0
            for (index, unit) in units.enumerated() {
                let ends: Bool
                switch unit {
                case 0x3B, 0x21, 0x3F: // ; ! ?
                    ends = true
                case 0x2E: // .
                    // Un punto finisce la frase solo se dopo c'è uno spazio e prima non c'è un'abbreviazione o un numero ("2. ").
                    let before = source.slice(start, index)
                    ends = (index + 1 >= units.count || UnicodeScalar(units[index + 1]).map { CharacterSet.whitespacesAndNewlines.contains($0) } == true)
                        && !abbreviations.matches(before) && !listNumber.matches(before)
                default:
                    ends = false
                }
                if ends {
                    result.append(line.slice(start, index))
                    start = index + 1
                }
            }
            result.append(line.slice(start))
        }
        return result.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Le frasi di un testo, già pronte per le regole.
    static func clauses(_ text: String) -> [String] { sentences(text).map(ruleText) }

    /// Le parole di un testo, senza accenti, maiuscole e punteggiatura.
    static func words(_ text: String) -> [String] {
        normalized(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Parole che non dicono nulla dell'argomento, da saltare nei confronti.
    static let stopWords: Set<String> = Set((
        "a ad ai al alla alle allo anche c che chi ci col come con cui d da dai dal dalla dalle dallo de degli dei del della delle dello "
            + "di e ed fra gli ha hanno i il in io l la le lo ma mi ne nei nel nella nelle nello no non o per piu poi pro qui se si sia "
            + "su sua sue sui sul sulla sulle sullo suo suoi tra tutta tutte tutti tutto un una uno vi the of and to for an"
    ).split(separator: " ").map(String.init))

    /// Le parole che contano per l'argomento: niente articoli, preposizioni, numeri da soli.
    static func topicWords(_ text: String) -> [String] {
        words(text).filter { $0.count > 2 && !stopWords.contains($0) && !$0.allSatisfy(\.isNumber) }
    }

    /// La radice di una parola italiana quanto basta per i confronti: toglie l'ultima vocale e le desinenze del
    /// plurale, così "equazioni" ed "equazione" o "logaritmi" e "logaritmo" sono la stessa parola.
    static func stem(_ word: String) -> String {
        guard word.count > 4 else { return word }
        for ending in ["zioni", "zione", "sioni", "sione"] where word.hasSuffix(ending) {
            return String(word.dropLast(ending.count) + ending.prefix(4))
        }
        var stem = Substring(word)
        while stem.count > 3, let last = stem.last, "aeiou".contains(last) { stem = stem.dropLast() }
        // "logiche"/"logica", "alberghi"/"albergo".
        if stem.count > 3, stem.hasSuffix("ch") { stem = stem.dropLast() }
        if stem.count > 3, stem.hasSuffix("gh") { stem = stem.dropLast() }
        return String(stem)
    }

    /// Errori di battitura tra due parole (scambi compresi), fermandosi appena superano `max`.
    static func editDistance(_ first: String, _ second: String, max: Int) -> Int {
        if first == second { return 0 }
        let a = Array(first), b = Array(second)
        if abs(a.count - b.count) > max { return max + 1 }
        guard !a.isEmpty, !b.isEmpty else { return Swift.max(a.count, b.count) }
        var beforePrevious = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var best = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { value = min(value, beforePrevious[j - 2] + 1) }
                current[j] = value
                best = min(best, value)
            }
            if best > max { return max + 1 }
            (beforePrevious, previous, current) = (previous, current, beforePrevious)
        }
        return previous[b.count]
    }

    /// Quanti errori di battitura si perdonano in una parola di questa lunghezza.
    static func allowedTypos(_ length: Int) -> Int { length < 4 ? 0 : length < 8 ? 1 : 2 }

    static func almostEqual(_ a: String, _ b: String) -> Bool {
        let allowed = allowedTypos(min(a.count, b.count))
        return allowed == 0 ? a == b : editDistance(a, b, max: allowed) <= allowed
    }
}

/// Una data trovata in un testo: uno o più giorni, e come era scritta.
nonisolated struct DateMention: Equatable {
    let range: Range<Int>
    var from: LocalDay
    var to: LocalDay
    /// La preposizione subito prima ("dal", "al", "entro"…), senza accenti.
    let preposition: String?
    /// C'era anche il mese (o una data relativa come "domani"): non è solo "il 12".
    let explicit: Bool

    var isSingleDay: Bool { from == to }
}

/// Le date scritte in un testo italiano: "12/01", "lunedì 12 gennaio", "il 12", "giovedì prossimo", "domani".
/// Senza mese o anno vale il giorno più vicino a quello di partenza. Il testo dev'essere passato da `ruleText`.
nonisolated enum SmartDates {
    static let months = LocalDay.monthNames
    private static let shortMonths = ["gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"]
    static let weekdays = ["lunedi", "martedi", "mercoledi", "giovedi", "venerdi", "sabato", "domenica"]
    private static let shortWeekdays = ["lun", "mar", "mer", "gio", "ven", "sab", "dom"]

    private static let weekdayWord = "(lunedi|martedi|mercoledi|giovedi|venerdi|sabato|domenica|lun|mar|mer|gio|ven|sab|dom)\\.?'?"
    private static let monthWord = "(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre|gen|feb|mar|apr|mag|giu|lug|ago|sett|set|ott|nov|dic)\\b\\.?"
    private static let prepositionWord = "(entro e non oltre|entro|previst[aeio] (?:per )?|fissat[aeio] (?:per )?|a partire dal|dall'|dal|dalla|dall|da|del|dell'|della|di|all'|al|alla|a|fino al|per|il giorno|giorno|il|la|l'|nel)"

    private static let numeric = TextRule("(?<![\\d/.,-])(\\d{1,2})([/.-])(\\d{1,2})(?:\\2(\\d{4}|\\d{2}))?(?![\\d/]|[.,-]\\d)")
    private static let named = TextRule("(?<![\\d/.,-])(\\d{1,2}|primo)[°º^]? ?(?:di )?\(monthWord)(?: ?'?(\\d{4}))?")
    private static let weekdayAndDay = TextRule("\\b\(weekdayWord),? (\\d{1,2})(?![\\d/:.,-]\\d|\\d|[ªa°^]? ?ora\\b)")
    private static let bareDay = TextRule("\\b(il giorno|giorno|entro il|entro l'|entro|dal|al|del|il|per il|fino al|dall'|all'|dell'|l') ?(\\d{1,2})(?![\\d/:%€-]|[.,]\\d|[ªa°^]\\b| ?(?:ora|ore|euro|min|alunn|student|pagin|eserciz|domand|punt|ann[io]|giorni))")
    private static let weekdayAlone = TextRule("\\b(?:(prossim[ao]|scors[ao]) )?\(weekdayWord)\\b(?: (prossim[ao]|scors[ao]))?")
    private static let relative = TextRule("\\b(dopodomani|domani|oggi|ieri)\\b")
    private static let weekdayAtEnd = TextRule(" ?\\b\(weekdayWord),?$")
    private static let prepositionAtEnd = TextRule("\\b\(prepositionWord)$")
    private static let elidedAtEnd = TextRule("(?:^|[\\s(])(l'|all'|dell'|dall')$")
    private static let exerciseAtEnd = TextRule("(?:es|ess|eserciz\\w*|pag|pagg|pagin\\w*|n|nn|num|cap|frazion\\w*|vot\\w*|e|,)\\.? ?$")
    private static let exerciseWord = TextRule("\\b(?:es|ess|eserciz\\w*|pag|pagg|pagin\\w*|cap|frazion\\w*|vot\\w*)\\b")

    static func month(_ name: String) -> Int? {
        let name = name.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if let index = months.firstIndex(of: name) { return index + 1 }
        return shortMonths.firstIndex(of: String(name.prefix(3))).map { $0 + 1 }
    }

    static func weekday(_ name: String) -> Int? {
        let name = name.trimmingCharacters(in: CharacterSet(charactersIn: ".'"))
        return (weekdays.firstIndex(of: name) ?? shortWeekdays.firstIndex(of: name)).map { $0 + 1 }
    }

    /// Quanto un giorno è lontano da `base`: nei testi della scuola si parla più spesso di giorni che devono venire.
    private static func distance(_ day: LocalDay, _ base: LocalDay) -> Int {
        let days = day - base
        return days < 0 ? -2 * days : days
    }

    /// Il giorno e il mese più vicini a `base`, tra l'anno prima e quello dopo.
    static func nearest(day: Int, month: Int, base: LocalDay) -> LocalDay? {
        let year = base.year
        return [LocalDay(year - 1, month, day), LocalDay(year, month, day), LocalDay(year + 1, month, day)].compactMap { $0 }
            .min { abs($0 - base) < abs($1 - base) }
    }

    /// Il giorno del mese più vicino a `base` (meglio se dopo), se serve del giorno della settimana indicato.
    private static func nearestDay(_ day: Int, weekday: Int?, base: LocalDay) -> LocalDay? {
        let start = base.components
        return (-2...2).compactMap { offset -> LocalDay? in
            let month = start.month - 1 + offset
            let year = start.year + Int((Double(month) / 12).rounded(.down))
            return LocalDay(year, ((month % 12) + 12) % 12 + 1, day)
        }
        .filter { weekday == nil || $0.weekday == weekday }
        .min { distance($0, base) < distance($1, base) }
    }

    static func find(_ text: String, base: LocalDay) -> [DateMention] {
        var found: [DateMention] = []

        func preposition(before start: Int) -> String? {
            // Prima della data può esserci anche il giorno della settimana: "entro lunedì 12 gennaio".
            var before = trimmedEnd(text.slice(0, start))
            if let match = weekdayAtEnd.first(in: before) { before = trimmedEnd(before.slice(0, match.range.lowerBound)) }
            if let match = prepositionAtEnd.first(in: before) { return match.group(1).trimmingCharacters(in: .whitespaces) }
            return elidedAtEnd.first(in: before)?.group(1)
        }
        func add(_ range: Range<Int>, _ day: LocalDay?, explicit: Bool, preposition word: String?? = .none) {
            guard let day, !found.contains(where: { $0.range.overlaps(range) }) else { return }
            let word = if case let .some(given) = word { given } else { preposition(before: range.lowerBound) }
            found.append(DateMention(range: range, from: day, to: day, preposition: word, explicit: explicit))
        }

        for match in named.all(in: text) {
            let day = match.group(1) == "primo" ? 1 : Int(match.group(1)) ?? 0
            guard let month = month(match.group(2)) else { continue }
            let date = if let year = Int(match.group(3)) { LocalDay(year, month, day) } else { nearest(day: day, month: month, base: base) }
            add(match.range, date, explicit: true)
        }
        for match in numeric.all(in: text) {
            guard let day = Int(match.group(1)), let month = Int(match.group(3)) else { continue }
            let written = Int(match.group(4))
            // "8.30" e "2-3" sono orari o intervalli: con il punto o il trattino serve anche l'anno.
            if match.group(2) != "/", written == nil { continue }
            // "es. 3/4" e "pag. 12/13" non sono date.
            let before = text.slice(0, match.range.lowerBound)
            if written == nil, exerciseAtEnd.matches(before), exerciseWord.matches(before) { continue }
            let date = if let year = written { LocalDay(year < 100 ? 2000 + year : year, month, day) } else { nearest(day: day, month: month, base: base) }
            add(match.range, date, explicit: true)
        }
        for match in weekdayAndDay.all(in: text) {
            add(match.range, nearestDay(Int(match.group(2)) ?? 0, weekday: weekday(match.group(1)), base: base), explicit: true)
        }
        for match in bareDay.all(in: text) {
            guard let day = Int(match.group(2)), (1...31).contains(day), let range = match.groupRanges[2] else { continue }
            add(range, nearestDay(day, weekday: nil, base: base), explicit: false, preposition: .some(match.group(1)))
        }
        for match in relative.all(in: text) {
            let offset = switch match.group(1) { case "oggi": 0; case "domani": 1; case "ieri": -1; default: 2 }
            add(match.range, base + offset, explicit: true)
        }
        for match in weekdayAlone.all(in: text) {
            let name = match.group(2)
            // "mar" e "sab" da soli sono troppo corti per essere sicuri; "sabato" e "domenica" bastano.
            guard name.count >= 4, let weekday = weekday(name) else { continue }
            // "martedì 19 gennaio" è già la data che segue.
            let isPartOfDate = found.contains { date in
                let end = match.range.upperBound
                return date.range.lowerBound >= end && date.range.lowerBound - end <= 2
                    && text.slice(end, date.range.lowerBound).allSatisfy(\.isWhitespace)
            }
            if isPartOfDate { continue }
            let past = match.group(1).hasPrefix("scors") || match.group(3).hasPrefix("scors")
            var day = base
            repeat { day = day + (past ? -1 : 1) } while day.weekday != weekday
            add(match.range, day, explicit: true)
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    static func trimmedEnd(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex, text[text.index(before: end)].isWhitespace { end = text.index(before: end) }
        return String(text[..<end])
    }
}

/// Le ore della giornata scritte in un testo ("alla terza ora", "2ª e 3ª ora", "ultime due ore").
nonisolated struct LessonHours: Hashable {
    /// Ore contate dall'inizio (1 = prima).
    var fromStart: Set<Int> = []
    /// Quante ore contate dalla fine (1 = l'ultima).
    var fromEnd = 0
    /// Minuti dalla mezzanotte, da "ore 10" o "alle 10:15".
    var minute: Int?

    var isEmpty: Bool { fromStart.isEmpty && fromEnd == 0 && minute == nil }
}

nonisolated enum SmartHours {
    private static let ordinals = ["prima", "seconda", "terza", "quarta", "quinta", "sesta", "settima", "ottava"]
    private static let roman = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii"]
    private static let numbers = ["due": 2, "tre": 3, "2": 2, "3": 3, "quattro": 4, "4": 4]
    private static let ordinalWord = "(?:prima|seconda|terza|quarta|quinta|sesta|settima|ottava|[1-8] ?[a°^ª]|viii|vii|vi|iv|v|iii|ii|i)"
    private static let ordinal = TextRule(ordinalWord)
    private static let single = TextRule("\\b(\(ordinalWord))((?: ?(?:,|e|-|/) ?\(ordinalWord))*) ?ora\\b")
    private static let firstHours = TextRule("\\bprime (due|tre|quattro|2|3|4) ore\\b")
    private static let lastHours = TextRule("\\bultime (due|tre|quattro|2|3|4) ore\\b")
    private static let last = TextRule("\\bultima ora\\b")
    private static let clock = TextRule("\\b(?:ore|h|alle|dalle|dalle ore|alle ore) ?(\\d{1,2})(?:[:.,](\\d{2}))?(?!\\d|/)")

    private static func number(_ token: String) -> Int? {
        let token = token.trimmingCharacters(in: .whitespaces)
        if let index = ordinals.firstIndex(of: token) { return index + 1 }
        if let digit = token.first?.wholeNumberValue { return digit }
        return roman.firstIndex(of: token).map { $0 + 1 }
    }

    static func find(_ text: String) -> LessonHours? {
        var hours: Set<Int> = []
        for match in single.all(in: text) {
            if let number = number(match.group(1)) { hours.insert(number) }
            for other in ordinal.all(in: match.group(2)) { if let number = number(other.text) { hours.insert(number) } }
        }
        if let match = firstHours.first(in: text) { hours.formUnion(1...(numbers[match.group(1)] ?? 1)) }
        let end = lastHours.first(in: text).flatMap { numbers[$0.group(1)] } ?? (last.matches(text) ? 1 : 0)
        var minute: Int?
        if hours.isEmpty, end == 0, let match = clock.first(in: text), let hour = Int(match.group(1)) {
            let minutes = Int(match.group(2)) ?? 0
            if (7...18).contains(hour), minutes < 60 { minute = hour * 60 + minutes }
        }
        let result = LessonHours(fromStart: hours, fromEnd: end, minute: minute)
        return result.isEmpty ? nil : result
    }
}
