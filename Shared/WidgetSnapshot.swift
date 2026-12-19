import Foundation

/// Istantanea compatta dei dati per i widget: l'app la scrive nel contenitore dell'App Group
/// (`WidgetExporter`) ogni volta che cambiano i dati che servono, l'estensione la legge. Niente
/// credenziali: solo ciò che i widget mostrano, con i colori già risolti per il tema chiaro e scuro.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1
    /// Giorni dell'orario risolti (da oggi).
    static let dayCount = 8
    /// Giorni dell'agenda (da oggi).
    static let agendaDays = 14

    var version = WidgetSnapshot.currentVersion
    var generatedAt = Date()
    /// `false` senza account: i widget invitano ad aprire l'app.
    var signedIn = false
    var isDemo = false
    var accountName = ""
    /// Ultimo aggiornamento dei dati di Classeviva.
    var lastUpdated: Date?
    /// L'orario ha almeno un evento (altrimenti i widget invitano a crearlo).
    var hasTimetable = false
    /// Eventi dell'orario risolti per giorno (`dayCount` giorni da quello di `generatedAt`).
    var days: [Day] = []
    /// Eventi ricorrenti per giorno della settimana (indice 0 = lunedì), senza le verifiche dei
    /// singoli giorni: servono se l'app non viene aperta per più di `dayCount` giorni.
    var week: [[Event]] = []
    /// Compiti, verifiche ed eventi dell'agenda dei prossimi giorni, in ordine.
    var agenda: [AgendaItem] = []
    var grades: Grades?
    var theme = ThemeSnapshot()
    /// Build dell'App Store senza BCW+: i widget mostrano solo l'invito a sbloccarli (e l'istantanea non
    /// ha dati). Facoltativo: le istantanee precedenti (e quelle della build GitHub) non ce l'hanno.
    var locked: Bool?
    /// Prezzo di BCW+ nella valuta dell'utente, per i widget bloccati.
    var plusPrice: String?

    /// Giorni di lezione dell'anno, per la complicazione dell'anno scolastico di BCW Companion (solo
    /// sull'orologio). Facoltativo: le istantanee precedenti e quelle dell'iPhone non ce l'hanno.
    var schoolYear: SchoolYear?

    /// Nessun contenitore condiviso con l'app (App Group mancante o diverso, es. IPA installati con
    /// AltStore, SideStore, Feather…): lo segna l'estensione, l'app non lo scrive mai. I widget lo dicono
    /// invece di chiedere l'accesso.
    var storageUnavailable: Bool?

    /// I widget sono bloccati (BCW+ non acquistata nella build dell'App Store).
    var isLocked: Bool { locked == true }

    /// I widget non possono leggere i dati dell'app (`storageUnavailable`).
    var isStorageUnavailable: Bool { storageUnavailable == true }

    /// Ciò che legge l'estensione quando non trova l'istantanea: senza contenitore condiviso lo dice,
    /// altrimenti l'app non l'ha ancora scritta (nessun accesso).
    static func missing() -> WidgetSnapshot {
        var snapshot = WidgetSnapshot()
        if !AppGroup.isAvailable { snapshot.storageUnavailable = true }
        return snapshot
    }

    // MARK: Tipi

    /// Giorni di lezione del calendario della scuola.
    struct SchoolYear: Codable, Equatable, Sendable {
        /// Giorni di lezione dell'anno (`yyyy-MM-dd`, `BCWShared.dayKey`), in ordine.
        var days: [String]

        /// Giorni di lezione passati (prima di `day`) e in tutto.
        func progress(on day: Date) -> (done: Int, total: Int) {
            let key = BCWShared.dayKey(day)
            return (days.filter { $0 < key }.count, days.count)
        }
    }

    /// Colore chiaro e scuro (RGB esadecimale).
    struct Tint: Codable, Hashable, Sendable {
        var light: Int
        var dark: Int
    }

    struct Day: Codable, Equatable, Sendable {
        /// `yyyy-MM-dd` (`BCWShared.dayKey`).
        var key: String
        var events: [Event]
        var isHoliday = false
    }

    struct Event: Codable, Equatable, Sendable, Identifiable {
        enum Kind: String, Codable, Sendable { case lesson, breakTime }

        var id: String
        var title: String
        var room = ""
        var teacher = ""
        /// Minuti dalla mezzanotte.
        var start: Int
        var end: Int
        var kind: Kind = .lesson
        /// Verifica segnata nell'orario (a mano o da Classeviva), come nella vista Lista.
        var isTest = false
        /// Verifica in quell'ora anche con "Mostra le verifiche" spenta (per l'attività in diretta,
        /// che la segnala sempre). Facoltativo: le istantanee precedenti non ce l'hanno.
        var hasTest: Bool?
        /// Colore della materia o scelto dall'utente.
        var tint: Tint
        /// Scelta dell'evento per l'attività in diretta (`nil`: segue l'impostazione). Facoltativo: le
        /// istantanee precedenti non ce l'hanno.
        var liveActivity: LiveActivityChoice?

        var isBreak: Bool { kind == .breakTime }
        var duration: Int { end - start }
    }

    struct AgendaItem: Codable, Equatable, Sendable, Identifiable {
        enum Kind: String, Codable, Sendable { case homework, test, event }

        var id: Int
        var kind: Kind
        var begin: Date
        var end: Date
        var isFullDay: Bool
        /// Materia (o autore, per gli eventi senza materia).
        var title: String
        var text: String
        var author = ""
        /// Compito segnato come fatto.
        var isDone = false
        var tint: Tint
    }

    struct Grades: Codable, Equatable, Sendable {
        struct PeriodAverage: Codable, Equatable, Sendable {
            var position: Int
            var name: String
            var average: Double?
        }

        /// Media generale (tutto l'anno).
        var average: Double?
        /// Periodo in corso, o l'ultimo con dei voti.
        var current: PeriodAverage?
        var periods: [PeriodAverage] = []
        /// Voti che fanno media (tutto l'anno).
        var countingGrades = 0
        /// Materie insufficienti nel periodo in corso.
        var insufficientSubjects = 0
    }

    /// Ruoli di Material 3 del tema scelto in Impostazioni › Aspetto (più i toni degli stati),
    /// angoli e arrotondamento del testo.
    struct ThemeSnapshot: Codable, Equatable, Sendable {
        var light: [String: String] = ThemeDefaults.light.merging(ThemeDefaults.toneRoles.light) { a, _ in a }
        var dark: [String: String] = ThemeDefaults.dark.merging(ThemeDefaults.toneRoles.dark) { a, _ in a }
        /// `square`, `standard` o `round` (Impostazioni › Aspetto › Angoli).
        var corners = "standard"
        /// Asse ROND dei titoli e del testo.
        var rond: Double = 100
        var rondBody: Double = 30
    }

    // MARK: Lettura

    /// Eventi dell'orario di un giorno: quelli risolti dall'app o, oltre, quelli ricorrenti.
    func events(on day: Date) -> [Event] {
        let key = BCWShared.dayKey(day)
        if let resolved = days.first(where: { $0.key == key }) { return resolved.events }
        let weekday = BCWShared.weekday(of: day)
        guard week.indices.contains(weekday - 1) else { return [] }
        return week[weekday - 1]
    }

    /// Stesso contenuto (a parte l'istante in cui è stata costruita): non serve riscriverla.
    func hasSameContent(as other: WidgetSnapshot) -> Bool {
        var copy = other
        copy.generatedAt = generatedAt
        return copy == self
    }

    func isHoliday(_ day: Date) -> Bool {
        days.first { $0.key == BCWShared.dayKey(day) }?.isHoliday ?? false
    }

    /// Il giorno che l'orario mostra da solo a un certo istante (`TimetableDefaultDay`).
    func defaultTimetableDay(at date: Date) -> Date {
        TimetableDefaultDay.day(now: date) { day in
            events(on: day).filter { !$0.isBreak }.map { TimetableDefaultDay.Span(start: $0.start, end: $0.end) }
        }
    }

    // MARK: Archivio

    /// File dell'istantanea nel primo contenitore condiviso (`nil` senza App Group utilizzabile).
    static var fileURL: URL? { fileURLs.first }

    /// File dell'istantanea in ogni contenitore condiviso utilizzabile (`AppGroup`, di solito uno).
    static var fileURLs: [URL] {
        AppGroup.containers.map {
            $0.url.appendingPathComponent("Widgets", isDirectory: true).appendingPathComponent("snapshot.json")
        }
    }

    /// L'istantanea salvata, se c'è ed è di una versione conosciuta (la più recente, se l'app l'ha
    /// scritta in più contenitori).
    static func load() -> WidgetSnapshot? {
        if case let .found(snapshot) = read() { return snapshot }
        return nil
    }

    /// Esito della lettura dell'istantanea salvata.
    enum Stored {
        case found(WidgetSnapshot)
        /// Nessun file: l'app non l'ha ancora scritta (o non c'è un contenitore condiviso).
        case missing
        /// Il file c'è ma non si legge: dopo un riavvio, prima del primo sblocco, la protezione dei dati
        /// lo tiene chiuso (o è di una versione che questa estensione non conosce). Non vuol dire
        /// "nessun accesso": l'estensione riprova poco dopo.
        case unreadable
    }

    /// Codifica dell'istantanea. Una media non finita (NaN) farebbe fallire la codifica predefinita e i
    /// widget resterebbero senza dati: i valori non finiti diventano testo.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return decoder
    }

    static func read() -> Stored {
        let decoder = decoder()
        var exists = false
        var snapshots: [WidgetSnapshot] = []
        for url in fileURLs where FileManager.default.fileExists(atPath: url.path) {
            exists = true
            guard let data = try? Data(contentsOf: url),
                  let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
                  snapshot.version <= currentVersion else { continue }
            snapshots.append(snapshot)
        }
        if let newest = snapshots.max(by: { $0.generatedAt < $1.generatedAt }) { return .found(newest) }
        return exists ? .unreadable : .missing
    }

    /// Scrive l'istantanea in tutti i contenitori condivisi; riesce se almeno una scrittura riesce.
    func save() throws {
        let urls = Self.fileURLs
        guard !urls.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let data = try Self.encoder().encode(self)
        var lastError: Error?
        var saved = false
        for url in urls {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                saved = true
            } catch {
                lastError = error
            }
        }
        if !saved, let lastError { throw lastError }
    }
}

// MARK: - Dati di esempio

nonisolated extension WidgetSnapshot {
    /// Dati di esempio per l'anteprima nella galleria dei widget di iOS (e come segnaposto),
    /// quando l'app non ha ancora scritto un'istantanea.
    static func sample(now: Date = Date()) -> WidgetSnapshot {
        let calendar = BCWShared.calendar
        let today = calendar.startOfDay(for: now)
        func tint(_ light: Int, _ dark: Int) -> Tint { Tint(light: light, dark: dark) }
        let math = tint(0x5357A0, 0xBFC1FF), italian = tint(0x9E412B, 0xFFB4A3), english = tint(0x29685F, 0x94D2C7)
        let history = tint(0x7C5808, 0xEFBF6A), science = tint(0x306388, 0x9CCCF6), art = tint(0x854A78, 0xF8B0E4)
        let pe = tint(0x4C671D, 0xB1D27B), pause = tint(0x9A8C78, 0xB8AC98)
        let rows: [(String, Tint, String, String)] = [
            ("Matematica", math, "2B", "Rossi Giorgio"), ("Italiano", italian, "2B", "Bianchi Laura"),
            ("Inglese", english, "Lab 1", "Smith Anna"), ("Storia", history, "2B", "Verdi Andrea"),
            ("Scienze", science, "Lab 2", "Neri Paola"), ("Arte", art, "Aula disegno", "Gallo Marco"),
            ("Educazione fisica", pe, "Palestra", "Fontana Luca"),
        ]
        var week: [[Event]] = []
        for weekday in 1...7 {
            guard weekday <= 5 else { week.append([]); continue }
            var events: [Event] = []
            for hour in 0..<5 {
                let row = rows[(hour + weekday * 2) % rows.count]
                let start = 8 * 60 + hour * 60 + (hour >= 3 ? 10 : 0)
                events.append(Event(id: "\(weekday)-\(hour)", title: row.0, room: row.2, teacher: row.3,
                                    start: start, end: start + 60, tint: row.1))
                if hour == 2 {
                    events.append(Event(id: "\(weekday)-b", title: "Intervallo", start: 11 * 60, end: 11 * 60 + 10,
                                        kind: .breakTime, tint: pause))
                }
            }
            week.append(events)
        }
        var days: [Day] = []
        for offset in 0..<dayCount {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            var events = week[BCWShared.weekday(of: day) - 1]
            if offset == 2, let index = events.firstIndex(where: { !$0.isBreak }) { events[index].isTest = true }
            days.append(Day(key: BCWShared.dayKey(day), events: events))
        }
        func at(_ offset: Int, _ hour: Int = 0) -> Date {
            calendar.date(byAdding: .hour, value: hour, to: calendar.date(byAdding: .day, value: offset, to: today) ?? today) ?? today
        }
        let agenda = [
            AgendaItem(id: 1, kind: .homework, begin: at(1), end: at(1), isFullDay: true, title: "Matematica",
                       text: "Esercizi 12–18 a pagina 154", tint: math),
            AgendaItem(id: 2, kind: .homework, begin: at(1), end: at(1), isFullDay: true, title: "Inglese",
                       text: "Leggere il capitolo 4 e rispondere alle domande", tint: english),
            AgendaItem(id: 3, kind: .test, begin: at(2, 9), end: at(2, 10), isFullDay: false, title: "Storia",
                       text: "Verifica scritta sulla Rivoluzione francese", author: "Verdi Andrea", tint: history),
            AgendaItem(id: 4, kind: .event, begin: at(3, 10), end: at(3, 12), isFullDay: false, title: "Uscita didattica",
                       text: "Visita al museo di scienze naturali", tint: science),
            AgendaItem(id: 5, kind: .homework, begin: at(4), end: at(4), isFullDay: true, title: "Italiano",
                       text: "Tema: un viaggio che ricordi", tint: italian),
            AgendaItem(id: 6, kind: .test, begin: at(6, 8), end: at(6, 9), isFullDay: false, title: "Matematica",
                       text: "Verifica su equazioni di secondo grado", author: "Rossi Giorgio", tint: math),
        ]
        let grades = Grades(average: 7.42, current: .init(position: 1, name: "Trimestre", average: 7.42),
                            periods: [.init(position: 1, name: "Trimestre", average: 7.42)],
                            countingGrades: 18, insufficientSubjects: 0)
        return WidgetSnapshot(generatedAt: now, signedIn: true, isDemo: true, accountName: "Giulia Esposito",
                              lastUpdated: now, hasTimetable: true, days: days, week: week, agenda: agenda,
                              grades: grades)
    }
}
