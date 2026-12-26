import Foundation

/// Chi ha deciso come si legge un evento.
nonisolated enum SmartSource: Hashable { case rules, model, user }

/// Cosa è successo a una prova secondo un altro avviso del registro (o il suo stesso testo).
nonisolated enum EventChange: Hashable {
    /// L'evento è in un altro giorno: prima era in questo.
    case movedFrom(LocalDay)
    /// La prova è stata spostata a un giorno in cui il registro ha già l'evento nuovo.
    case movedTo(LocalDay)
    /// Rinviata, senza un giorno nuovo.
    case postponed
    case cancelled
    /// Un avviso che parla dello spostamento di una prova.
    case notice(cancelled: Bool, to: LocalDay?)

    var isNotice: Bool { if case .notice = self { true } else { false } }
}

/// Una cosa che BCW non sa da sé e chiede.
nonisolated enum SmartQuestion: Hashable {
    case isTest
    /// Il giorno giusto potrebbe essere un altro: `lesson` = quel giorno c'è lezione di quella materia, altrimenti è scritto nel testo.
    case isOnDay(LocalDay, lesson: Bool)
}

/// Come BCW ha letto un evento, quando è diverso da com'è sul registro.
struct SmartInfo: Hashable {
    let registerKind: AgendaEvent.Kind
    var registerDay: LocalDay
    var source = SmartSource.rules
    /// La materia non c'è sul registro: BCW l'ha ricavata dal testo o dal docente.
    var subjectInferred = false
    /// Il docente ha più materie e non si capisce quale: si mostrano queste al posto del suo nome.
    var subjectOptions: [Subject] = []
    var hours: LessonHours?
    var change: EventChange?
    var question: SmartQuestion?
}

/// Una correzione dell'utente (`Preferences.eventCorrections`).
struct EventCorrection: Hashable {
    var kind: AgendaEvent.Kind?
    var day: LocalDay?
    /// Com'è sul registro, senza nessuna interpretazione.
    var asIs = false
    /// La materia, quando il docente ne ha più di una.
    var subjectId: Int?

    var isEmpty: Bool { self == EventCorrection() }
}

/// Tutto ciò che serve per leggere l'agenda.
struct SmartContext {
    var today: LocalDay
    var subjects: [Subject] = []
    /// Gli eventi dell'orario di un giorno (senza bozza).
    var entries: (LocalDay) -> [TimetableEntry] = { _ in [] }
    var isHoliday: (LocalDay) -> Bool = { _ in false }
    var corrections: [Int: EventCorrection] = [:]
    /// Il parere del modello sugli eventi su cui le regole non sono sicure.
    var guesses: [Int: AgendaEvent.Kind] = [:]
    /// Le lezioni già lette, per capire di che materia parla un docente che ne ha più di una.
    var lessons: () -> [Lesson] = { [] }
}

/// L'agenda del registro letta da BCW: verifiche segnate come eventi e viceversa, materie mancanti, prove
/// spostate o annullate. Non cambia nulla sul registro e si rifà da capo a ogni aggiornamento, quindi se il
/// docente corregge l'evento BCW lo segue. Le correzioni dell'utente vincono su tutto.
enum SmartAgenda {
    static func read(_ events: [AgendaEvent], context: SmartContext) -> [AgendaEvent] {
        guard !events.isEmpty else { return events }
        let subjects = schoolSubjects(context.subjects)
        let evidence = SubjectEvidence(events: events, context: context)
        var readings: [Int: TextReading] = [:]
        var list = events.map { event -> AgendaEvent in
            if context.corrections[event.id]?.asIs == true {
                var copy = event
                copy.smart = SmartInfo(registerKind: event.kind, registerDay: event.localDay, source: .user)
                return copy
            }
            let reading = EventReader.read(event.notes, code: event.code, day: event.localDay)
            readings[event.id] = reading
            return readKind(event, reading, subjects, context, evidence)
        }
        applyChanges(&list, readings, context)
        for index in list.indices { list[index] = finish(list[index], readings[list[index].id], in: list, context) }
        return list
    }

    private static var lastSubjects: SchoolSubjects?

    /// Le materie cambiano di rado e i loro nomi diventano molte regole: si rifanno solo quando servono.
    static func schoolSubjects(_ list: [Subject]) -> SchoolSubjects {
        if let lastSubjects, lastSubjects.subjects == list { return lastSubjects }
        let made = SchoolSubjects(list)
        lastSubjects = made
        return made
    }

    /// Gli eventi su cui le regole non bastano, da far leggere al modello. `isNamed`: una prova nominata senza essere
    /// sicuri che ci sia quel giorno; altrimenti un avviso di un docente che non dice cos'è ("Dante, canti I-III").
    /// Ciò che l'utente ha già corretto e le comunicazioni della scuola restano fuori.
    static func uncertain(_ events: [AgendaEvent], context: SmartContext) -> [(event: AgendaEvent, isNamed: Bool)] {
        let subjects = schoolSubjects(context.subjects)
        let evidence = SubjectEvidence(events: events, context: context)
        return events.compactMap { event in
            if let correction = context.corrections[event.id], correction.asIs || correction.kind != nil { return nil }
            let reading = EventReader.read(event.notes, code: event.code, day: event.localDay)
            let hasSubject = event.subjectName != nil || !subjects.byTeacher(event.authorName).isEmpty || !evidence.taught(by: event.authorName).isEmpty
            let verdict = EventReader.verdict(reading, code: event.code, base: event.kind, hasSubject: hasSubject)
            if verdict.question { return (event, true) }
            guard verdict.kind == .event, reading.finding == .none, reading.change == nil, hasSubject, !reading.isAdministrative,
                  !SmartText.topicWords(event.notes).isEmpty else { return nil }
            return (event, false)
        }
    }

    // MARK: Tipo e materia

    private static func readKind(_ event: AgendaEvent, _ reading: TextReading, _ subjects: SchoolSubjects,
                                 _ context: SmartContext, _ evidence: SubjectEvidence) -> AgendaEvent {
        let correction = context.corrections[event.id]
        let options = event.subjectName == nil && event.subjectId == nil ? inferSubject(event, subjects, context, evidence) : []
        let chosen = correction?.subjectId.flatMap { id in context.subjects.first { $0.id == id } }
        let inferred = chosen ?? (options.count == 1 ? options[0] : nil)
        let hasSubject = event.subjectName != nil || inferred != nil || !options.isEmpty
        let verdict = EventReader.verdict(reading, code: event.code, base: event.kind, hasSubject: hasSubject)
        var kind = verdict.kind
        var question: SmartQuestion? = verdict.question ? .isTest : nil
        var source = SmartSource.rules
        // Una verifica deve essere scritta: dove il testo non ne parla il modello può solo riconoscere un compito.
        if let guess = context.guesses[event.id],
           verdict.question || (guess == .homework && kind == .event && reading.finding == .none && reading.change == nil) {
            kind = guess
            question = nil
            source = .model
        }
        if let corrected = correction?.kind {
            kind = corrected
            question = nil
            source = .user
        }
        // La materia serve solo a compiti e verifiche: un'assemblea resta con il nome del docente.
        let named = kind != .event || reading.change != nil
        let subject = named ? inferred : nil
        let unclear = named && inferred == nil ? options : []
        let hours = kind == .test ? reading.hours : nil
        if kind == event.kind, subject == nil, unclear.isEmpty, hours == nil, question == nil, source == .rules { return event }
        var copy = event
        copy.kind = kind
        copy.subjectId = event.subjectId ?? subject?.id
        copy.subjectName = event.subjectName ?? subject?.registerName
        copy.smart = SmartInfo(registerKind: event.kind, registerDay: event.localDay, source: source, subjectInferred: subject != nil,
                               subjectOptions: unclear, hours: hours, question: question)
        return copy
    }

    /// La materia di un evento che sul registro non ce l'ha: dal testo, dal docente, dalla lezione di quell'ora o dagli
    /// argomenti che la classe ha già fatto. Più di una se non si capisce quale; vuoto se non si sa nulla.
    private static func inferSubject(_ event: AgendaEvent, _ subjects: SchoolSubjects, _ context: SmartContext, _ evidence: SubjectEvidence) -> [Subject] {
        let mentions = SmartText.clauses(event.notes).flatMap { subjects.mentions($0) }
        var all = subjects.byTeacher(event.authorName)
        if all.isEmpty { all = evidence.taught(by: event.authorName) }

        func narrowed(_ options: [Subject]) -> [Subject] {
            guard options.count > 1 else { return options }
            // Un docente con più materie: quella che ha in orario quel giorno (o a quell'ora).
            let lessons = context.entries(event.localDay).filter { !$0.isBreak }
            let there = options.filter { subject in lessons.contains { matches($0, subject) } }
            if there.count == 1 { return there }
            let minute = TimeOfDay.minutes(of: event.begin)
            if !event.isFullDay, minute != 0 {
                let then = there.filter { subject in lessons.contains { $0.start <= minute && minute < $0.end && matches($0, subject) } }
                if then.count == 1 { return then }
            }
            let left = there.isEmpty ? options : there
            return evidence.closest(to: event, among: left).map { [$0] } ?? left
        }
        func onlyOne(_ list: [Subject]) -> [Subject]? {
            let distinct = list.uniqued()
            return distinct.count == 1 ? distinct : nil
        }

        // "Verifica di storia": lo dice il testo, anche se la scrive un altro docente.
        for mention in mentions where mention.direct {
            let own = mention.subjects.filter(all.contains)
            let options = narrowed(own.isEmpty ? mention.subjects : own)
            if options.count == 1 { return options }
        }
        if !all.isEmpty {
            return onlyOne(mentions.flatMap(\.subjects).filter(all.contains)) ?? narrowed(subjects.own(all))
        }
        if let only = onlyOne(mentions.flatMap(\.subjects)) { return only }
        // Senza le materie del registro, il docente può essere scritto nell'orario.
        let author = SmartText.normalized(event.authorName)
        guard !author.isEmpty else { return [] }
        let lessons = context.entries(event.localDay).filter { !$0.isBreak && SmartText.normalized($0.teacher) == author }
        guard let entry = lessons.first, lessons.allSatisfy({ $0.matchKey == entry.matchKey }) else { return [] }
        return [context.subjects.first { $0.id == entry.subjectId } ?? subjects.named(entry.title)].compactMap(\.self)
    }

    /// Ciò che agenda e lezioni dicono già di docenti e materie. Si prepara solo se serve.
    private final class SubjectEvidence {
        private let events: [AgendaEvent]
        private let context: SmartContext

        init(events: [AgendaEvent], context: SmartContext) {
            self.events = events
            self.context = context
        }

        private lazy var byId = Dictionary(context.subjects.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        private lazy var lessons = context.lessons().filter { $0.subjectId.map { byId[$0] != nil } == true }

        private lazy var teachers: [Set<String>: [Subject]] = {
            var seen: [Set<String>: [Int: Int]] = [:]
            func note(_ author: String, _ id: Int?) {
                let key = Set(SmartText.words(author))
                guard let id, byId[id] != nil, !key.isEmpty else { return }
                seen[key, default: [:]][id, default: 0] += 1
            }
            for event in events { note(event.authorName, event.subjectId) }
            // Chi sostituisce un collega firma con la materia del collega: una volta sola non basta.
            for lesson in lessons where !lesson.type.localizedCaseInsensitiveContains("supplenza") { note(lesson.authorName, lesson.subjectId) }
            return seen.mapValues { counts in counts.filter { $0.value >= 2 }.keys.sorted().compactMap { byId[$0] } }
        }()

        /// Le materie con cui un docente ha già firmato, se il registro non lo elenca tra quelli delle materie.
        func taught(by author: String) -> [Subject] { teachers[Set(SmartText.words(author))] ?? [] }

        private var vocabulary: [Int: Set<String>] = [:]

        private func words(of subject: Subject) -> Set<String> {
            if let words = vocabulary[subject.id] { return words }
            var words: Set<String> = []
            for event in events where event.subjectId == subject.id { words.formUnion(topicStems(event.notes)) }
            for lesson in lessons where lesson.subjectId == subject.id { words.formUnion(topicStems(lesson.topic)) }
            vocabulary[subject.id] = words
            return words
        }

        /// La materia in cui si è già parlato di ciò che dice l'evento, se è una sola ("subordinate temporali": italiano, non latino).
        func closest(to event: AgendaEvent, among options: [Subject]) -> Subject? {
            let stems = topicStems(event.notes)
            guard !stems.isEmpty, options.count > 1 else { return nil }
            let scores = options.map { subject in (subject: subject, score: stems.intersection(words(of: subject)).count) }.sorted { $0.score > $1.score }
            return scores[0].score > 0 && scores[0].score >= 2 * scores[1].score ? scores[0].subject : nil
        }
    }

    /// Le radici delle parole che dicono di cosa si parla: "pagina", "esercizi" e "studiare" ci sono in tutte le materie.
    private static func topicStems(_ text: String) -> Set<String> {
        Set(SmartText.topicWords(text).map(SmartText.stem).filter { $0.count >= 4 && !commonStems.contains($0) })
    }

    private static let commonStems = Set((
        "pagina pagine esercizio esercizi numero numeri capitolo paragrafo paragrafi scheda schede libro testo quaderno appunti fotocopia compito compiti casa classe studiare studio leggere lettura "
            + "svolgere svolto fare fatto finire completare terminare ripassare ripasso rivedere imparare tradurre scrivere rispondere domande domanda preparare preparazione portare consegnare consegna verifica verifiche interrogazione "
            + "interrogazioni prova prove test scritta scritto orale recupero simulazione correzione spiegazione introduzione lezione lezioni teoria esempio esempi unita modulo argomento argomenti programma prima seconda terza primo secondo "
            + "terzo ultimo ultima nuovo nuova parte generale oggi domani settimana prossima prossimo lunedi martedi mercoledi giovedi venerdi sabato domenica gennaio febbraio marzo aprile maggio giugno settembre ottobre novembre dicembre "
            + "attivita laboratorio esercitazione analisi conclusione continuazione inizio approfondimento gruppo gruppi alunni studenti assenti video materiale classroom solo tutti anche dopo durante quanto fino questo questa sono"
    ).split(separator: " ").map { SmartText.stem(String($0)) })

    private static func matches(_ entry: TimetableEntry, _ subject: Subject) -> Bool {
        if let id = entry.subjectId { return id == subject.id }
        let key = entry.matchKey
        return [subject.registerName, subject.name].contains { name in
            let name = SmartText.normalized(name)
            return name == key || (key.count >= 4 && name.contains(key))
        }
    }

    // MARK: Spostamenti

    private static func sameSubject(_ a: AgendaEvent, _ b: AgendaEvent) -> Bool {
        if let first = a.subjectId, let second = b.subjectId { return first == second }
        if let first = a.subjectName, let second = b.subjectName { return SmartText.normalized(first) == SmartText.normalized(second) }
        return !a.authorName.isEmpty && SmartText.normalized(a.authorName) == SmartText.normalized(b.authorName)
    }

    /// L'evento con le informazioni di BCW cambiate.
    private static func updating(_ event: AgendaEvent, kind: AgendaEvent.Kind? = nil, _ change: (inout SmartInfo) -> Void) -> AgendaEvent {
        var copy = event
        var info = event.smart ?? SmartInfo(registerKind: event.kind, registerDay: event.localDay)
        change(&info)
        copy.smart = info
        if let kind { copy.kind = kind }
        return copy
    }

    /// Applica gli avvisi "la verifica del 12 è spostata al 19": sposta la prova a cui si riferiscono o, se
    /// quel giorno il registro ha già quella nuova, segna la vecchia come spostata. Solo quando la prova è
    /// una sola: con due possibili non tocca nulla.
    private static func applyChanges(_ list: inout [AgendaEvent], _ readings: [Int: TextReading], _ context: SmartContext) {
        for index in list.indices {
            let notice = list[index]
            guard let change = readings[notice.id]?.change else { continue }
            // L'utente ha già detto che cos'è questo evento.
            if context.corrections[notice.id]?.kind != nil { continue }
            let target = change.to
            let noticeDay = notice.localDay
            let tests = list.indices.filter { other in
                other != index && list[other].kind == .test && list[other].smart?.change == nil && sameSubject(list[other], notice)
                    && context.corrections[list[other].id]?.day == nil
            }
            let days = Dictionary(uniqueKeysWithValues: tests.map { ($0, list[$0].localDay) })
            let onTarget = target.flatMap { day in tests.first { days[$0] == day } }
            let candidates = if let from = change.from {
                tests.filter { days[$0] == from }
            } else {
                // Senza il giorno di prima: la prova più vicina, se è una sola nelle tre settimane dopo l'avviso.
                tests.filter { $0 != onTarget && days[$0] != target && (0...21).contains(days[$0]! - noticeDay) }
            }
            let old = candidates.count == 1 && candidates[0] != onTarget ? candidates[0] : nil
            let isSelf = target != nil && target == noticeDay
            let ending: EventChange = change.cancelled ? .cancelled : .postponed

            if let old {
                let from = days[old]!
                if let target, onTarget != nil || isSelf {
                    // Il registro ha già la prova nuova: la vecchia non c'è più.
                    list[old] = updating(list[old], kind: .event) { $0.change = .movedTo(target); $0.question = nil }
                    list[index] = isSelf && onTarget == nil ? asTest(notice, from: from) : noticed(notice, change)
                    if let onTarget { list[onTarget] = updating(list[onTarget]) { $0.change = .movedFrom(from) } }
                } else if let target {
                    let moved = updating(list[old]) { $0.change = .movedFrom(from); $0.question = nil }
                    list[old] = moved.moved(to: target)
                    list[index] = noticed(notice, change)
                } else {
                    list[old] = updating(list[old], kind: .event) { $0.change = ending; $0.question = nil }
                    list[index] = noticed(notice, change)
                }
            } else if onTarget != nil {
                list[index] = noticed(notice, change)
            } else if isSelf {
                // Nessuna prova a cui riferirsi: l'evento è la prova stessa, con il testo aggiornato dal docente.
                list[index] = asTest(notice, from: change.from)
            } else if let target {
                let isAlone = !tests.contains { days[$0] == change.from ?? noticeDay }
                if isAlone {
                    let moved = updating(notice) { _ in }
                    list[index] = asTest(moved.moved(to: target), from: change.from ?? noticeDay)
                } else {
                    list[index] = noticed(notice, change)
                }
            } else {
                list[index] = updating(notice) { $0.change = ending; $0.question = nil }
            }
        }
    }

    private static func noticed(_ event: AgendaEvent, _ change: TextChange) -> AgendaEvent {
        updating(event, kind: .event) { $0.change = .notice(cancelled: change.cancelled, to: change.to); $0.question = nil }
    }

    private static func asTest(_ event: AgendaEvent, from: LocalDay?) -> AgendaEvent {
        updating(event, kind: .test) { info in
            info.change = from.flatMap { $0 == event.localDay ? nil : .movedFrom($0) }
            info.question = nil
        }
    }

    // MARK: Giorno

    /// Il giorno scelto dall'utente e le domande sul giorno (scritto nel testo, o senza lezione in orario).
    private static func finish(_ event: AgendaEvent, _ reading: TextReading?, in all: [AgendaEvent], _ context: SmartContext) -> AgendaEvent {
        guard let reading else { return event }
        let correction = context.corrections[event.id]
        let day = event.localDay
        if let chosen = correction?.day {
            let corrected = updating(event) { info in
                info.source = .user
                if info.question != .isTest { info.question = nil }
                info.change = chosen == info.registerDay ? nil : .movedFrom(info.registerDay)
            }
            return chosen == day ? corrected : corrected.moved(to: chosen)
        }
        guard event.kind == .test, event.smart?.question == nil, event.smart?.change == nil, day >= context.today else { return event }
        if let announced = reading.announcedDay {
            let hasTwin = all.contains { $0.id != event.id && $0.kind == .test && $0.localDay == announced && sameSubject($0, event) }
            // La prova di quel giorno c'è già: questo è solo un avviso.
            if hasTwin, correction?.kind == nil { return noticed(event, TextChange(cancelled: false, from: nil, to: announced)) }
            return updating(event) { $0.question = .isOnDay(announced, lesson: false) }
        }
        guard let lesson = lessonDay(event, in: all, context) else { return event }
        return updating(event) { $0.question = .isOnDay(lesson, lesson: true) }
    }

    /// Il giorno più vicino con una lezione della materia, se nel giorno della verifica non c'è.
    private static func lessonDay(_ test: AgendaEvent, in all: [AgendaEvent], _ context: SmartContext) -> LocalDay? {
        guard test.subjectId != nil || test.subjectName != nil else { return nil }
        let day = test.localDay
        func hasLesson(_ day: LocalDay) -> Bool { context.entries(day).contains { !$0.isBreak && $0.matches(test) } }
        if hasLesson(day) { return nil }
        // Con l'orario ancora da finire la proposta sarebbe a caso.
        let schoolDays = (0...6).filter { offset in context.entries(day.startOfWeek + offset).contains { !$0.isBreak } }
        guard schoolDays.count >= 3 else { return nil }
        func fits(_ day: LocalDay) -> Bool {
            day >= context.today && !context.isHoliday(day) && hasLesson(day)
                && !all.contains { $0.id != test.id && $0.kind == .test && $0.localDay == day && sameSubject($0, test) }
        }
        for distance in 1...6 {
            if fits(day + distance) { return day + distance }
            if fits(day - distance) { return day - distance }
        }
        return nil
    }
}

extension AgendaEvent {
    /// Una prova che si farà davvero: non annullata, non rinviata e non spostata a un altro giorno.
    var isActiveTest: Bool {
        guard kind == .test else { return false }
        switch smart?.change {
        case .cancelled, .postponed, .movedTo: return false
        default: return true
        }
    }
}

extension LessonHours {
    /// Le lezioni a cui si riferisce "alla terza ora", "ultime due ore" o "ore 10".
    func lessons(in entries: [TimetableEntry]) -> [TimetableEntry] {
        let lessons = entries.filter { !$0.isBreak }.sorted(by: TimetableEntry.order)
        // Le lezioni di una giornata contate a ore: un evento di due ore vale due.
        var starts: [Int] = []
        for entry in lessons where !starts.contains(entry.start) {
            starts += Array(repeating: entry.start, count: max(1, Int((Double(entry.duration) / 60).rounded())))
        }
        let picked = Set(fromStart.compactMap { starts.indices.contains($0 - 1) ? starts[$0 - 1] : nil } + starts.suffix(fromEnd))
        // Gli eventi contemporanei (gruppi, alternativa) cominciano alla stessa ora.
        if !picked.isEmpty { return lessons.filter { picked.contains($0.start) } }
        guard let minute else { return [] }
        return lessons.filter { $0.start <= minute && minute < $0.end }
    }
}

extension SmartInfo {
    /// Cosa c'è di diverso dal registro, in una riga.
    func caption(for event: AgendaEvent) -> String? {
        switch change {
        case let .movedFrom(day):
            if source == .user { return "Spostata da te · sul registro è \(SmartText.elided("il \(day.dayMonth)"))" }
            return SmartText.elided("Spostata dal \(day.dayMonth)")
        case let .movedTo(day): return SmartText.elided("Spostata al \(day.dayMonth)")
        case .postponed: return "Rinviata, il nuovo giorno non c'è ancora"
        case .cancelled: return "Annullata"
        case let .notice(cancelled, day):
            if cancelled { return "Avviso: verifica annullata" }
            return day.map { SmartText.elided("Avviso: verifica spostata al \($0.dayMonth)") } ?? "Avviso: verifica rinviata"
        case nil: break
        }
        if event.kind == registerKind { return source == .user ? "Com'è sul registro" : nil }
        let register = switch registerKind { case .test: "una verifica"; case .homework: "un compito"; case .event: "un evento" }
        let who = switch source { case .user: "Corretto da te"; case .model: "Riconosciuto dal modello"; case .rules: "Riconosciuto da BCW" }
        return "\(who) · sul registro è \(register)"
    }
}

nonisolated extension SmartText {
    private static let unelided = TextRule("\\b([Dd]al|[Aa]l|[Dd]el|[Ii]l) (8|11)(?!\\d)")

    /// "dal 8 gennaio" → "dall'8 gennaio", "al 11" → "all'11", "il 8" → "l'8".
    static func elided(_ text: String) -> String {
        unelided.replacing(in: text) { match in
            let article = match.group(1)
            return (article.lowercased() == "il" ? (article == "Il" ? "L'" : "l'") : article + "l'") + match.group(2)
        }
    }
}

extension Array where Element: Hashable {
    /// Senza ripetizioni, nello stesso ordine.
    nonisolated func uniqued() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
