import Foundation

/// La materia effettiva di ogni ora, prima di ricavarne l'orario (4.2, richiesta dell'utente). Una supplenza o
/// un'attività di tutti (educazione civica, orientamento, sorveglianza…) si registra nell'ora di un docente che di
/// solito insegna altro: qui quell'ora torna alla materia del suo docente. Di chi è l'ora lo dice chi ci insegna di
/// solito la propria materia; le attività di tutti si riconoscono dal nome e da come si usano: le registrano in tanti
/// e nessuno ne fa la sua materia. Una di queste resta nell'orario solo se quel docente non insegna altro e l'ora non
/// è di nessun altro.
enum EffectiveSubjects {
    /// Un'attività di tutti conta meno di una lezione vera per dire di chi è l'ora.
    private static let sharedWeight = 0.5
    /// Sotto questa parte delle settimane una materia capitata a quell'ora è un caso, non la materia dell'ora.
    private static let chance = 0.2
    /// Da quanti docenti in su una materia può essere un'attività di tutti, e quanta parte al massimo ne fanno i primi due.
    private static let manyTeachers = 4
    private static let fewHands = 0.6

    private typealias Teacher = Set<String>
    private typealias Slot = TimetableGenerator.Slot
    private struct Taught { let id: Int?; let name: String }

    /// Chi ha un'ora: quanto ci ha insegnato ognuna delle sue materie, e quanto ci ha fatto altro.
    private struct Owner {
        var own = Ranking<TimetableSubject>()
        var shared = 0.0
        var total: Double { own.total + shared }
        var score: Double { own.total + shared * EffectiveSubjects.sharedWeight }
    }

    /// Pesi in ordine di arrivo: a parità vince chi è comparso prima, così il risultato non dipende dal caso.
    private struct Ranking<Key: Hashable> {
        private(set) var weights: [Key: Double] = [:]
        private(set) var order: [Key] = []
        var total: Double { weights.values.reduce(0, +) }
        var isEmpty: Bool { order.isEmpty }
        var best: Key? { order.enumerated().max { (weights[$0.element]!, $1.offset) < (weights[$1.element]!, $0.offset) }?.element }

        mutating func add(_ weight: Double, to key: Key) {
            if weights[key] == nil { order.append(key) }
            weights[key, default: 0] += weight
        }
    }

    private struct Owners {
        private(set) var list: [Teacher: Owner] = [:]
        private(set) var order: [Teacher] = []

        mutating func update(_ teacher: Teacher, _ change: (inout Owner) -> Void) {
            if list[teacher] == nil { order.append(teacher) }
            change(&list[teacher, default: Owner()])
        }

        /// Dal più probabile.
        var ranked: [(teacher: Teacher, owner: Owner)] {
            order.enumerated().map { (offset: $0.offset, teacher: $0.element, owner: list[$0.element]!) }
                .sorted { ($0.owner.score, $1.offset) > ($1.owner.score, $0.offset) }.map { ($0.teacher, $0.owner) }
        }
    }

    static func resolve(_ lessons: [Lesson], subjects: [Subject] = [], today: LocalDay = .today) -> [Lesson] {
        let everyone = sharedSubjects(lessons, subjects: subjects)
        // In una supplenza la materia registrata può essere quella del supplente.
        func isDoubtful(_ lesson: Lesson) -> Bool { everyone.contains(TimetableSubject(lesson)) || SchoolSubjects.isCover(lesson.type) }
        let doubtful = lessons.filter(isDoubtful)
        if doubtful.isEmpty { return lessons }
        let sure = lessons.filter { !isDoubtful($0) }

        var examples: [TimetableSubject: Taught] = [:]
        var slots: [Slot: Owners] = [:]
        var taught: [Teacher: Ranking<TimetableSubject>] = [:]
        var names: [Teacher: String] = [:]
        func weight(_ lesson: Lesson) -> Double { TimetableGenerator.weight(of: LocalDay(lesson.date), today: today) }
        for lesson in sure {
            let teacher = teacher(of: lesson), subject = TimetableSubject(lesson), weight = weight(lesson)
            examples[subject] = Taught(id: lesson.subjectId, name: lesson.subjectName)
            names[teacher] = lesson.authorName
            taught[teacher, default: Ranking()].add(weight, to: subject)
            for hour in lesson.hours { slots[Slot(lesson, hour), default: Owners()].update(teacher) { $0.own.add(weight, to: subject) } }
        }
        for lesson in doubtful {
            let teacher = teacher(of: lesson), weight = weight(lesson)
            if names[teacher] == nil { names[teacher] = lesson.authorName }
            for hour in lesson.hours { slots[Slot(lesson, hour), default: Owners()].update(teacher) { $0.shared += weight } }
        }

        let register = SmartAgenda.schoolSubjects(subjects)
        /// La materia di un docente nelle altre ore, o secondo il registro.
        func elsewhere(_ teacher: Teacher) -> Taught? {
            if teacher.isEmpty { return nil }
            if let subject = taught[teacher]?.best { return examples[subject] }
            let known = register.own(register.byTeacher(names[teacher] ?? "")).first { !SchoolSubjects.isShared($0.registerName) }
            return known.map { Taught(id: $0.id, name: $0.name) }
        }
        /// Di chi è un'ora e che materia è: prima chi ce l'ha davvero, poi la materia che il docente insegna altrove.
        func decide(_ owners: Owners) -> (author: String, subject: Taught)? {
            let ranked = owners.ranked
            let total = ranked.reduce(0) { $0 + $1.owner.total }
            let own = ranked.filter { !$0.owner.own.isEmpty }
            func answer(_ found: (teacher: Teacher, owner: Owner)?) -> (author: String, subject: Taught)? {
                guard let found, let subject = found.owner.own.best.flatMap({ examples[$0] }) else { return nil }
                return (names[found.teacher] ?? "", subject)
            }
            if let owner = answer(own.first { $0.owner.own.total >= chance * total }) { return owner }
            for (teacher, _) in ranked { if let subject = elsewhere(teacher) { return (names[teacher] ?? "", subject) } }
            return answer(own.first)
        }
        let decided = slots.mapValues(decide)

        let taken = Set(sure.flatMap { lesson in lesson.hours.map { DayHour(day: LocalDay(lesson.date), hour: $0) } })
        return sure + doubtful.flatMap { lesson in
            // Insieme a una lezione vera (sostegno, codocenza) l'ora ha già la sua materia.
            lesson.hours.filter { !taken.contains(DayHour(day: LocalDay(lesson.date), hour: $0)) }.map { hour in
                var piece = lesson
                piece.hour = hour
                piece.duration = 1
                let slot = Slot(lesson, hour)
                // Se quell'ora si è sempre fatta in supplenza, la materia registrata è l'unica che si conosce.
                if !everyone.contains(TimetableSubject(lesson)), slots[slot]?.list.values.allSatisfy(\.own.isEmpty) != false { return piece }
                guard let (author, subject) = decided[slot] ?? nil else { return piece }
                piece.authorName = author
                piece.subjectId = subject.id
                piece.subjectName = subject.name
                return piece
            }
        }
    }

    private struct DayHour: Hashable { let day: LocalDay; let hour: Int }

    /// Le materie che non sono di nessuno, per nome o perché le registrano in tanti che di solito insegnano altro.
    static func sharedSubjects(_ lessons: [Lesson], subjects: [Subject]) -> Set<TimetableSubject> {
        let registerNames = Dictionary(subjects.map { ($0.id, $0.registerName) }, uniquingKeysWith: { a, _ in a })
        var counts: [Teacher: Ranking<TimetableSubject>] = [:]
        for lesson in lessons where !SchoolSubjects.isCover(lesson.type) { counts[teacher(of: lesson), default: Ranking()].add(1, to: TimetableSubject(lesson)) }
        let main = counts.mapValues(\.best)
        return Set(Dictionary(lessons.map { (TimetableSubject($0), $0) }, uniquingKeysWith: { a, _ in a }).filter { subject, lesson in
            let name = lesson.subjectId.flatMap { registerNames[$0] } ?? lesson.subjectName
            if SchoolSubjects.isShared(name) || SchoolSubjects.isShared(lesson.subjectName) { return true }
            let byTeacher = counts.compactMap { teacher, own in own.weights[subject].map { (teacher: teacher, count: $0) } }.sorted { $0.count > $1.count }
            let total = byTeacher.reduce(0) { $0 + $1.count }
            return byTeacher.count >= manyTeachers && byTeacher.prefix(2).reduce(0) { $0 + $1.count } < fewHands * total
                && byTeacher.filter { main[$0.teacher] == subject }.reduce(0) { $0 + $1.count } * 2 < total
        }.keys)
    }

    private static func teacher(of lesson: Lesson) -> Teacher { Set(SmartText.words(lesson.authorName)) }
}

private extension TimetableGenerator.Slot {
    init(_ lesson: Lesson, _ hour: Int) { self.init(weekday: LocalDay(lesson.date).weekday, hour: hour) }
}

/// La materia di una lezione per il generatore dell'orario: l'id del registro o, senza, il nome.
nonisolated struct TimetableSubject: Hashable {
    let id: Int?
    let name: String

    @MainActor init(_ lesson: Lesson) {
        id = lesson.subjectId
        name = lesson.subjectId == nil ? TimetableEntry.normalized(lesson.subjectName) : ""
    }
}

extension Lesson {
    /// Le ore della giornata che occupa.
    var hours: Range<Int> { hour <= 0 ? 0..<0 : hour..<(hour + max(1, Int(duration.rounded()))) }
}
