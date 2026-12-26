import Foundation

struct AgendaEvent: Decodable, Identifiable, Hashable {
    let id: Int
    let code: String
    private(set) var begin: Date
    private(set) var end: Date
    let isFullDay: Bool
    let notes: String
    let authorName: String
    let classDescription: String?
    var subjectId: Int?
    var subjectName: String?
    let homeworkId: Int?
    /// File e link del docente di un compito del modulo Compiti (sono sul sito di Classeviva).
    let attachments: Int
    /// Il tipo che dice il registro, o quello letto da BCW (`SmartAgenda`, dalla 4.2).
    var kind = Kind.event
    /// Come BCW ha letto l'evento, se è diverso da com'è sul registro (dalla 4.2): tipo, materia ricavata,
    /// spostamenti e domande. `nil` negli eventi che restano com'erano.
    var smart: SmartInfo?
    /// Un promemoria preso da una circolare della Bacheca: non è un evento del registro.
    var notice: NoticeReminder?
    /// Il nome della materia sul registro, se l'utente l'ha cambiato (`SubjectNaming`).
    var registerSubject: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        code = c.string("evtCode") ?? "AGNT"
        begin = CVDate.parse(c.string("evtDatetimeBegin")) ?? .distantPast
        end = CVDate.parse(c.string("evtDatetimeEnd")) ?? begin
        isFullDay = c.bool("isFullDay")
        notes = (c.string("notes") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        authorName = (c.string("authorName") ?? "").nameCased
        classDescription = c.string("classDesc")?.nilIfEmpty
        subjectId = c.int("subjectId")
        subjectName = c.string("subjectDesc")?.nilIfEmpty?.sentenceCased
        homeworkId = c.int("homeworkId")
        id = c.int("evtId") ?? StableID.make(code, notes, CVDate.dayKey(begin))
        attachments = 0
        kind = registerKind
    }

    /// Un avviso d'esempio, per le anteprime.
    init(sample id: Int, on day: LocalDay, hour: Int, notes: String, authorName: String) {
        self.id = id
        code = "AGNT"
        begin = day.date.addingTimeInterval(TimeInterval(hour * 3600))
        end = begin.addingTimeInterval(3600)
        isFullDay = false
        self.notes = notes
        self.authorName = authorName
        classDescription = nil
        subjectId = nil
        subjectName = nil
        homeworkId = nil
        attachments = 0
    }

    /// La data di una circolare che l'utente vuole ricordare, come evento dell'agenda (4.2).
    init(notice: NoticeReminder) {
        let date = notice.date
        id = notice.id
        code = "BCWNT"
        begin = date.day.date.addingTimeInterval(TimeInterval((date.minute ?? 0) * 60))
        end = begin
        isFullDay = date.minute == nil
        notes = date.quote
        authorName = date.fullTitle
        classDescription = nil
        subjectId = nil
        subjectName = nil
        homeworkId = nil
        attachments = 0
        self.notice = notice
    }

    /// Un compito del modulo Compiti come evento dell'agenda (issue 16), nel giorno di consegna.
    init(homework: Homework) {
        id = Self.homeworkEventID(homework.id)
        code = Self.homeworkModuleCode
        begin = homework.due
        end = homework.due
        isFullDay = !homework.hasDueTime
        notes = homework.text
        authorName = homework.teacherName
        classDescription = nil
        subjectId = homework.subjectId
        subjectName = homework.subjectName
        homeworkId = homework.id
        attachments = homework.attachments
        kind = registerKind
    }

    /// L'evento in un altro giorno, alla stessa ora.
    func moved(to day: LocalDay) -> AgendaEvent {
        var copy = self
        let days = day - localDay
        copy.begin = begin.adding(days: days)
        copy.end = end.adding(days: days)
        return copy
    }

    /// Eventi di `agenda/all` più i compiti del modulo Compiti, in ordine. Un compito che l'agenda ha già
    /// (un evento AGHW con il suo `homeworkId`) non viene ripetuto.
    static func merging(_ events: [AgendaEvent], homework: [AgendaEvent]) -> [AgendaEvent] {
        guard !homework.isEmpty else { return events.sorted { $0.begin < $1.begin } }
        let linked = Set(events.lazy.filter { !$0.isFromHomeworkModule }.compactMap(\.homeworkId))
        let extra = homework.filter { !linked.contains($0.homeworkId ?? 0) }
        return (events + extra).sorted { $0.begin < $1.begin }
    }

    enum Kind: String, CaseIterable, Identifiable {
        case homework, test, event
        var id: String { rawValue }

        var title: String {
            switch self {
            case .homework: "Compiti"
            case .test: "Verifiche"
            case .event: "Eventi"
            }
        }

        /// Icona di Material Symbols.
        var icon: String {
            switch self {
            case .homework: "book"
            case .test: "clipboardPen"
            case .event: "calendar"
            }
        }

        var symbol: String {
            switch self {
            case .homework: "book.closed"
            case .test: "pencil.and.list.clipboard"
            case .event: "calendar"
            }
        }
    }

    /// Classeviva distingue i compiti (AGHW, e NEWDC quelli del modulo Compiti) dagli altri eventi
    /// (AGNT/AGCR); le verifiche non hanno un codice dedicato, quindi le riconosciamo dal testo.
    private var registerKind: Kind {
        if code == "AGHW" || code == Self.homeworkModuleCode { return .homework }
        let text = notes.lowercased()
        let testWords = ["verifica", "compito in classe", "interrogazion", "test ", "prova scritta",
                         "prova orale", "simulazione", "esame", "compito di", "verifiche"]
        if testWords.contains(where: { text.contains($0) }) { return .test }
        let homeworkWords = ["per casa", "esercizi", "studiare", "pag.", "pagina", "leggere", "ripassare"]
        if code == "AGNT" && subjectName != nil && homeworkWords.contains(where: { text.contains($0) }) {
            return .homework
        }
        return .event
    }

    var day: Date { begin.startOfDay }
    var localDay: LocalDay { LocalDay(begin) }

    var title: String {
        if let subjectName { return subjectName }
        // Il docente insegna più materie e non si capisce quale: si dicono tutte, mai il suo nome.
        if let options = smart?.subjectOptions, !options.isEmpty { return SubjectNames.either(options) }
        return authorName.isEmpty ? "Evento" : authorName
    }

    var timeDescription: String {
        if isFullDay { return "Tutto il giorno" }
        if begin == end { return begin.time }
        return "\(begin.time) – \(end.time)"
    }
}

struct AgendaResponse: Decodable {
    let events: [AgendaEvent]
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        events = c.array("agenda")
    }
}

struct Lesson: Decodable, Identifiable, Hashable {
    let id: Int
    let date: Date
    let code: String
    var hour: Int
    var duration: Double
    let classDescription: String?
    var authorName: String
    var subjectId: Int?
    var subjectName: String
    let type: String
    let topic: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        date = CVDate.parse(c.string("evtDate")) ?? .distantPast
        code = c.string("evtCode") ?? ""
        hour = c.int("evtHPos") ?? 0
        duration = c.double("evtDuration") ?? 1
        classDescription = c.string("classDesc")?.nilIfEmpty
        authorName = (c.string("authorName") ?? "").nameCased
        subjectId = c.int("subjectId")
        subjectName = (c.string("subjectDesc") ?? "Lezione").sentenceCased
        type = (c.string("lessonType") ?? "").sentenceCased
        topic = (c.string("lessonArg") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        id = c.int("evtId") ?? StableID.make(subjectName, String(hour), CVDate.dayKey(date))
    }

    var day: Date { date.startOfDay }

    var hoursDescription: String {
        let d = Int(duration.rounded())
        if d <= 1 { return "\(hour)ª ora" }
        return "\(hour)ª–\(hour + d - 1)ª ora"
    }
}

struct LessonsResponse: Decodable {
    let lessons: [Lesson]
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        lessons = c.array("lessons")
    }
}

struct AbsenceEvent: Decodable, Identifiable, Hashable {
    let id: Int
    let code: String
    let date: Date
    let hour: Int?
    let value: Int?
    let isJustified: Bool
    let justificationReason: String?
    /// Orario di ritardi e uscite ("HH:MM"), se Classeviva lo dà.
    let time: String?
    /// Giustificazione online: 1 = in attesa di approvazione, -1 = respinta (`Justification.swift`).
    let webStatus: Int?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        code = c.string("evtCode") ?? "ABA0"
        date = CVDate.parse(c.string("evtDate")) ?? .distantPast
        hour = c.int("evtHPos")
        value = c.int("evtValue")
        isJustified = c.bool("isJustified")
        justificationReason = c.string("justifReasonDesc")?.nilIfEmpty
        time = c.string("evtTime")?.nilIfEmpty
        webStatus = c.int("webJustifStatus")
        id = c.int("evtId") ?? StableID.make(code, CVDate.dayKey(date))
    }

    enum Kind: String, CaseIterable, Identifiable {
        case absence, late, shortLate, earlyExit
        var id: String { rawValue }

        var title: String {
            switch self {
            case .absence: "Assenza"
            case .late: "Ritardo"
            case .shortLate: "Ritardo breve"
            case .earlyExit: "Uscita anticipata"
            }
        }

        var pluralTitle: String {
            switch self {
            case .absence: "Assenze"
            case .late: "Ritardi"
            case .shortLate: "Ritardi brevi"
            case .earlyExit: "Uscite"
            }
        }

        /// Icona di Material Symbols.
        var icon: String {
            switch self {
            case .absence: "userX"
            case .late: "clockAlert"
            case .shortLate: "clock"
            case .earlyExit: "doorOpen"
            }
        }

        var symbol: String {
            switch self {
            case .absence: "person.crop.circle.badge.xmark"
            case .late: "clock.badge.exclamationmark"
            case .shortLate: "clock"
            case .earlyExit: "figure.walk.departure"
            }
        }

        var letter: String {
            switch self {
            case .absence: "A"
            case .late: "R"
            case .shortLate: "Rb"
            case .earlyExit: "U"
            }
        }
    }

    var kind: Kind {
        switch code {
        case "ABR0": .late
        case "ABR1": .shortLate
        case "ABU0": .earlyExit
        default: .absence
        }
    }

    var day: Date { date.startOfDay }

    var detail: String {
        switch kind {
        case .absence: return "Giornata intera"
        case .late, .shortLate:
            if let hour { return "Entrata alla \(hour)ª ora" }
            return "Entrata in ritardo"
        case .earlyExit:
            if let hour { return "Uscita alla \(hour)ª ora" }
            return "Uscita anticipata"
        }
    }
}

struct AbsencesResponse: Decodable {
    let events: [AbsenceEvent]
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        events = c.array("events")
    }
}
