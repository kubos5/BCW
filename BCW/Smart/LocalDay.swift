import Foundation

/// Un giorno del calendario, senza ora e senza fuso orario. Le regole confrontano e spostano giorni di continuo:
/// con `Date` e `Calendar` leggere l'agenda di un anno sarebbe molto più lento.
nonisolated struct LocalDay: Hashable, Comparable, Codable, Sendable {
    /// Giorni dal 1° gennaio 1970.
    let epochDay: Int

    init(epochDay: Int) { self.epochDay = epochDay }

    /// `nil` se il giorno non esiste (31 febbraio).
    init?(_ year: Int, _ month: Int, _ day: Int) {
        guard (1...12).contains(month), day >= 1, day <= Self.length(ofMonth: month, year: year) else { return nil }
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        epochDay = era * 146_097 + dayOfEra - 719_468
    }

    /// Il giorno di un istante, nel calendario di BCW (ora di Roma).
    init(_ date: Date) {
        let c = BCWShared.calendar.dateComponents([.year, .month, .day], from: date)
        self = LocalDay(c.year ?? 1970, c.month ?? 1, c.day ?? 1) ?? LocalDay(epochDay: 0)
    }

    /// `yyyy-MM-dd`.
    init?(key: String) {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        self.init(year, month, day)
    }

    static var today: LocalDay { LocalDay(.now) }

    // Nei file un giorno è `yyyy-MM-dd`.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = LocalDay(key: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Giorno non valido")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }

    static func length(ofMonth month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    var components: (year: Int, month: Int, day: Int) {
        let z = epochDay + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shifted = (5 * dayOfYear + 2) / 153
        let month = shifted < 10 ? shifted + 3 : shifted - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * shifted + 2) / 5 + 1)
    }

    var year: Int { components.year }
    var month: Int { components.month }
    var day: Int { components.day }

    /// 1 = lunedì … 7 = domenica.
    var weekday: Int { ((epochDay + 3) % 7 + 7) % 7 + 1 }
    var isWeekend: Bool { weekday > 5 }
    var startOfWeek: LocalDay { self - (weekday - 1) }

    /// L'inizio della giornata.
    var date: Date {
        let c = components
        return BCWShared.calendar.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? .distantPast
    }

    /// `yyyy-MM-dd`, come `CVDate.dayKey`.
    var key: String {
        let c = components
        return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
    }

    static func < (a: LocalDay, b: LocalDay) -> Bool { a.epochDay < b.epochDay }
    static func + (day: LocalDay, days: Int) -> LocalDay { LocalDay(epochDay: day.epochDay + days) }
    static func - (day: LocalDay, days: Int) -> LocalDay { LocalDay(epochDay: day.epochDay - days) }
    /// Quanti giorni passano tra due giorni.
    static func - (a: LocalDay, b: LocalDay) -> Int { a.epochDay - b.epochDay }

    // MARK: Come si scrive

    static let monthNames = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]
    static let weekdayNames = ["lunedì", "martedì", "mercoledì", "giovedì", "venerdì", "sabato", "domenica"]

    /// "12 gennaio".
    var dayMonth: String { "\(day) \(Self.monthNames[month - 1])" }
    /// "12 gen".
    var shortDay: String { "\(day) \(Self.monthNames[month - 1].prefix(3))" }
    /// "lunedì".
    var weekdayName: String { Self.weekdayNames[weekday - 1] }
    /// "lunedì 12 gennaio".
    var longDay: String { "\(weekdayName) \(dayMonth)" }
}
