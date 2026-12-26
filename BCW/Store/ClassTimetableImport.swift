import Compression
import Foundation

/// Orario esportato da Class Timetable (https://apps.apple.com/app/id425121147), un'altra app per
/// l'orario (richiesta dell'utente, 4.1). Il file `.timetable` è uno ZIP con dentro `Events.xml`, una
/// property list; le versioni più vecchie (e altri programmi che li scrivono, come
/// classcharts-to-classtimetable) salvano direttamente la property list, senza ZIP. Dentro:
/// - `WeekEvents`: le lezioni, con `dayNum` (0 = lunedì), `weekNum` (settimana della rotazione, da 0),
///   `time` ed `endTime` (secondi dalla mezzanotte), `title` e, facoltativo, `info` (testo libero, di
///   solito aula o docente: in BCW diventa la nota che vale ogni settimana);
/// - `Settings`: `NumberOfWeeks` (settimane della rotazione), `WeekendDaysAreActive`,
///   `ColorSettings` (per ogni titolo il colore come `[rosso, verde, blu]` da 0 a 1), `SelectedWeek` e
///   `SelectedWeekUpdateDate` (la settimana in corso e da quando);
/// - `TaskEvents`, `TaskCategories` e `Attachments` (compiti e allegati di Class Timetable): non servono,
///   i compiti arrivano da Classeviva.
struct ClassTimetableFile {
    struct Event: Hashable {
        /// Settimana della rotazione (0 = la prima).
        var week: Int
        /// 1 = lunedì … 7 = domenica.
        var weekday: Int
        /// Minuti dalla mezzanotte.
        var start: Int
        var end: Int
        var title: String
        var info: String
    }

    var events: [Event]
    /// Settimane della rotazione (1 = ogni settimana uguale).
    var weeks: Int
    /// Colore di ogni titolo (RGB esadecimale).
    var colors: [String: Int]
    /// Settimana della rotazione in corso, se il file lo dice.
    var currentWeek: Int

    enum ReadError: LocalizedError {
        case notATimetable, empty

        var errorDescription: String? {
            switch self {
            case .notATimetable: "Il file scelto non è un orario di Class Timetable."
            case .empty: "L'orario di Class Timetable è vuoto."
            }
        }
    }

    /// Legge un file `.timetable` (ZIP con `Events.xml`, oppure la property list da sola).
    static func read(_ data: Data) throws -> ClassTimetableFile {
        let bytes = [UInt8](data)
        var plistData = data
        if bytes.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            let entry = ZipArchive.file(in: bytes) { name in
                let file = (name as NSString).lastPathComponent.lowercased()
                return !name.hasPrefix("__MACOSX") && (file == "events.xml" || file.hasSuffix(".plist"))
            }
            guard let entry else { throw ReadError.notATimetable }
            plistData = entry
        }
        guard let root = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let list = root["WeekEvents"] as? [[String: Any]] else {
            throw ReadError.notATimetable
        }
        let settings = root["Settings"] as? [String: Any] ?? [:]
        let events: [Event] = list.compactMap { item in
            guard let day = number(item["dayNum"]), let start = number(item["time"]) else { return nil }
            let weekday = Int(day) + 1
            let startMinute = Int((start / 60).rounded())
            // Senza fine: un'ora, come in Class Timetable.
            let endMinute = number(item["endTime"]).map { Int(($0 / 60).rounded()) } ?? startMinute + 60
            guard (1...7).contains(weekday), (0..<24 * 60).contains(startMinute) else { return nil }
            let title = (item["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let info = (item["info"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return Event(week: max(0, Int(number(item["weekNum"]) ?? 0)), weekday: weekday, start: startMinute,
                         end: min(24 * 60, max(startMinute + 5, endMinute)), title: title, info: info)
        }
        guard !events.isEmpty else { throw ReadError.empty }

        var colors: [String: Int] = [:]
        for (title, value) in settings["ColorSettings"] as? [String: Any] ?? [:] {
            guard let channels = value as? [Any], channels.count >= 3 else { continue }
            let rgb = channels.prefix(3).compactMap(number).map { Int((min(max($0, 0), 1) * 255).rounded()) }
            guard rgb.count == 3 else { continue }
            colors[title] = rgb[0] << 16 | rgb[1] << 8 | rgb[2]
        }

        let weeks = max(1, Int(number(settings["NumberOfWeeks"]) ?? 1), (events.map(\.week).max() ?? 0) + 1)
        // La settimana in corso: quella scelta in Class Timetable, più le settimane passate da allora.
        var current = Int(number(settings["SelectedWeek"]) ?? 0)
        if weeks > 1, let since = date(settings["SelectedWeekUpdateDate"]) {
            let calendar = Calendar(identifier: .iso8601)
            let start = calendar.dateInterval(of: .weekOfYear, for: since)?.start ?? since
            let elapsed = calendar.dateComponents([.weekOfYear], from: start, to: Date()).weekOfYear ?? 0
            current += max(0, elapsed)
        }
        return ClassTimetableFile(events: events, weeks: weeks, colors: colors,
                                  currentWeek: ((current % weeks) + weeks) % weeks)
    }

    /// Le lezioni di una settimana della rotazione come eventi di BCW, con o senza i colori di Class
    /// Timetable. L'informazione aggiuntiva diventa la nota che vale ogni settimana.
    func entries(week: Int, includingColors: Bool) -> [TimetableEntry] {
        events.filter { $0.week == week }
            .sorted { ($0.weekday, $0.start) < ($1.weekday, $1.start) }
            .map { event in
                var entry = TimetableEntry(weekday: event.weekday, start: event.start, end: event.end, title: event.title,
                                           note: event.info)
                if includingColors, let color = color(for: event.title) { entry.color = .custom(color) }
                return entry
            }
    }

    /// Colore di un titolo: quello esatto, altrimenti uno con lo stesso nome a meno di maiuscole e accenti.
    func color(for title: String) -> Int? {
        if let color = colors[title] { return color }
        let key = TimetableEntry.normalized(title)
        return colors.first { TimetableEntry.normalized($0.key) == key }?.value
    }

    var hasColors: Bool { !colors.isEmpty }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text)
        default: nil
        }
    }

    private static func date(_ value: Any?) -> Date? {
        if let date = value as? Date { return date }
        guard let text = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}

/// Lettore minimo di archivi ZIP (i file `.timetable`, i documenti di Word e OpenDocument): trova un file dalla
/// directory centrale e lo estrae, se è salvato così com'è o compresso con DEFLATE (il formato
/// `COMPRESSION_ZLIB` di Compression). Niente cifratura né ZIP64: non servono.
nonisolated enum ZipArchive {
    static func file(in bytes: [UInt8], where matches: (String) -> Bool) -> Data? {
        func u16(_ offset: Int) -> Int { Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 }
        func u32(_ offset: Int) -> Int { u16(offset) | u16(offset + 2) << 16 }
        guard bytes.count >= 22 else { return nil }
        // Fine della directory centrale: in fondo, prima di un eventuale commento (al massimo 64 KB).
        var end = -1
        var offset = bytes.count - 22
        while offset >= max(0, bytes.count - 22 - 65_535) {
            if u32(offset) == 0x0605_4B50 { end = offset; break }
            offset -= 1
        }
        guard end >= 0 else { return nil }
        var position = u32(end + 16)
        for _ in 0..<u16(end + 10) {
            guard position + 46 <= bytes.count, u32(position) == 0x0201_4B50 else { return nil }
            let flags = u16(position + 8), method = u16(position + 10)
            let compressed = u32(position + 20), size = u32(position + 24)
            let nameLength = u16(position + 28), extraLength = u16(position + 30), commentLength = u16(position + 32)
            let local = u32(position + 42)
            guard position + 46 + nameLength <= bytes.count else { return nil }
            let name = String(decoding: bytes[(position + 46)..<(position + 46 + nameLength)], as: UTF8.self)
            position += 46 + nameLength + extraLength + commentLength
            guard matches(name), flags & 1 == 0 else { continue }
            guard local + 30 <= bytes.count, u32(local) == 0x0403_4B50 else { return nil }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + compressed <= bytes.count else { return nil }
            let raw = Array(bytes[start..<(start + compressed)])
            switch method {
            case 0: return Data(raw)
            case 8: return inflate(raw, size: size)
            default: return nil
            }
        }
        return nil
    }

    private static func inflate(_ raw: [UInt8], size: Int) -> Data? {
        guard size > 0, size <= 64 << 20, !raw.isEmpty else { return nil }
        var output = [UInt8](repeating: 0, count: size)
        let written = output.withUnsafeMutableBufferPointer { destination in
            raw.withUnsafeBufferPointer { source in
                compression_decode_buffer(destination.baseAddress!, size, source.baseAddress!, raw.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written == size ? Data(output) : nil
    }
}
