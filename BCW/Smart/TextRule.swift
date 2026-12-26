import Foundation

// Le funzioni intelligenti (dalla 4.2) sono le stesse di BCW per Android: le regole qui dentro vanno tenute
// uguali a `data/smart` di BCW-android, prove comprese.

/// Una parte di testo trovata da una regola. Le posizioni contano le unità UTF-16, come `NSString`.
nonisolated struct TextMatch {
    let range: Range<Int>
    /// Il testo trovato e, dopo, i gruppi della regola (`nil` se un gruppo non c'è).
    let groups: [String?]
    let groupRanges: [Range<Int>?]

    var text: String { groups[0] ?? "" }
    /// Il testo di un gruppo, vuoto se non c'è.
    func group(_ index: Int) -> String { groups[index] ?? "" }
}

/// Un'espressione regolare già pronta: le regole sono centinaia e si usano su tutti gli eventi dell'anno.
nonisolated struct TextRule: @unchecked Sendable {
    private let regex: NSRegularExpression

    /// `lineByLine`: `^` e `$` valgono per ogni riga.
    init(_ pattern: String, ignoringCase: Bool = false, lineByLine: Bool = false) {
        var options: NSRegularExpression.Options = []
        if ignoringCase { options.insert(.caseInsensitive) }
        if lineByLine { options.insert(.anchorsMatchLines) }
        do {
            regex = try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            fatalError("Regola sbagliata: \(pattern)")
        }
    }

    private static func match(_ result: NSTextCheckingResult, in text: NSString) -> TextMatch {
        var groups: [String?] = []
        var ranges: [Range<Int>?] = []
        for index in 0..<result.numberOfRanges {
            let range = result.range(at: index)
            guard range.location != NSNotFound else {
                groups.append(nil)
                ranges.append(nil)
                continue
            }
            groups.append(text.substring(with: range))
            ranges.append(range.location..<(range.location + range.length))
        }
        return TextMatch(range: ranges[0] ?? 0..<0, groups: groups, groupRanges: ranges)
    }

    /// La regola trova qualcosa nel testo.
    func matches(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
    }

    /// Il testo intero segue la regola.
    func matchesWhole(_ text: String) -> Bool {
        let length = text.utf16.count
        return regex.firstMatch(in: text, options: .anchored, range: NSRange(location: 0, length: length))?.range.length == length
    }

    func first(in text: String, from start: Int = 0) -> TextMatch? {
        let source = text as NSString
        guard start <= source.length else { return nil }
        // Le regole guardano anche cosa c'è prima di `start` (confini delle parole).
        let range = NSRange(location: start, length: source.length - start)
        return regex.firstMatch(in: text, options: [.withTransparentBounds, .withoutAnchoringBounds], range: range)
            .map { Self.match($0, in: source) }
    }

    func all(in text: String) -> [TextMatch] {
        let source = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: source.length)).map { Self.match($0, in: source) }
    }

    /// Sostituisce ogni parte trovata.
    func replacing(in text: String, with replacement: (TextMatch) -> String) -> String {
        let source = text as NSString
        var result = ""
        var cursor = 0
        for match in all(in: text) {
            result += source.substring(with: NSRange(location: cursor, length: match.range.lowerBound - cursor))
            result += replacement(match)
            cursor = match.range.upperBound
        }
        return cursor == 0 ? text : result + source.substring(from: cursor)
    }

    /// Toglie la prima parte trovata.
    func removingFirst(in text: String) -> String {
        guard let match = first(in: text) else { return text }
        return text.slice(0, match.range.lowerBound) + text.slice(match.range.upperBound)
    }
}

nonisolated extension String {
    /// La parte di testo tra due posizioni di `TextMatch` (unità UTF-16).
    func slice(_ start: Int, _ end: Int? = nil) -> String {
        let source = self as NSString
        let end = min(end ?? source.length, source.length)
        let start = min(max(0, start), end)
        return source.substring(with: NSRange(location: start, length: end - start))
    }
}
