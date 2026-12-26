import Foundation

/// Che cosa cercare su un argomento, fuori dal registro.
nonisolated enum StudySearch: String, CaseIterable, Identifiable {
    case video, exercises, notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .video: "Video"
        case .exercises: "Esercizi"
        case .notes: "Appunti"
        }
    }

    var icon: String {
        switch self {
        case .video: "film"
        case .exercises: "edit"
        case .notes: "fileText"
        }
    }

    /// Le materie in cui ci si esercita: nelle altre servono domande, non esercizi.
    private static let practical = TextRule("\\b(?:matematic|fisic|chimic|algebr|geometri|statistic|informatic|latin|grec|ingles|frances|tedesc|spagnol|economi|ragioneri|elettr|meccanic|topografi|disegn)")

    /// L'indirizzo di una ricerca, mai quello di una pagina o di un video: BCW non può sapere se esiste.
    func url(for search: String) -> URL? {
        var components = URLComponents(string: self == .video ? "https://www.youtube.com/results" : "https://www.google.com/search")
        let text = switch self {
        case .video: "\(search) spiegazione"
        case .exercises: Self.practical.matches(SmartText.ruleText(search)) ? "\(search) esercizi svolti" : "\(search) domande e risposte verifica"
        case .notes: "\(search) riassunto schema pdf"
        }
        components?.queryItems = [URLQueryItem(name: self == .video ? "search_query" : "q", value: text)]
        return components?.url
    }
}

/// Un argomento fatto a lezione dopo l'ultima prova. `isMentioned` = il testo della prova ne parla.
struct StudyLesson: Hashable, Identifiable {
    let lesson: Lesson
    let isMentioned: Bool
    var id: Int { lesson.id }
}

/// Un file, un link o un testo condiviso da un docente della materia.
struct StudyMaterial: Hashable, Identifiable {
    let teacher: String
    let folder: String
    let content: DidacticContent
    let isMentioned: Bool
    var id: Int { content.id }
}

/// "Cosa studiare" per una prova: lezioni, compiti e materiale dall'ultima prova della stessa materia.
struct StudyGuide {
    let test: AgendaEvent
    /// L'argomento scritto nel testo della prova, se c'è.
    let topic: String?
    /// Il giorno dell'ultima prova della materia (escluso); `nil` se prima non ce n'è una.
    let previousTest: LocalDay?
    let from: LocalDay
    let lessons: [StudyLesson]
    let homework: [AgendaEvent]
    let materials: [StudyMaterial]
    /// Voti già presi su argomenti simili.
    let grades: [Grade]
    /// Le parole da cercare per trovare altro materiale (`StudySearch`): vengono dal registro.
    let searches: [String]

    private static let maximumMaterials = 12
    private static let maximumSearches = 4

    /// `similar`: i voti che un modello trova sullo stesso argomento.
    init(test: AgendaEvent, agenda: [AgendaEvent], lessons allLessons: [Lesson], didactics: [DidacticTeacher],
         grades: [Grade], subjects: [Subject], yearStart: LocalDay, similar: Set<Int> = []) {
        self.test = test
        let day = test.localDay
        let previous = Self.previousTest(before: test, agenda: agenda, grades: grades)
        let from = Self.start(for: test, previous: previous, yearStart: yearStart)
        let topic = TestTopic.of(test.notes)
        previousTest = previous
        self.from = from
        self.topic = topic
        func isMentioned(_ text: String) -> Bool { topic.map { TestTopic.commonStems($0, text) > 0 } ?? false }

        // Più ore di seguito hanno spesso lo stesso argomento, scritto due volte.
        var seen: Set<String> = []
        let own = allLessons.map { (lesson: $0, day: LocalDay($0.date)) }
            .filter { $0.day >= from && $0.day < day && $0.lesson.subjectId == test.subjectId && TestTopic.isStudyTopic($0.lesson.topic) }
            .sorted { ($1.day, $0.lesson.hour) < ($0.day, $1.lesson.hour) }
            .filter { seen.insert(SmartText.words($0.lesson.topic).joined(separator: " ")).inserted }
            .map { StudyLesson(lesson: $0.lesson, isMentioned: isMentioned($0.lesson.topic)) }
        lessons = own

        homework = agenda.filter {
            $0.kind == .homework && $0.localDay >= from && $0.localDay <= day && Self.isSameSubject($0, id: test.subjectId, name: test.subjectName)
        }.sorted { $0.begin > $1.begin }

        let teachers = Set(((subjects.first { $0.id == test.subjectId }?.teachers ?? []) + [test.authorName]).map(Self.personKey).filter { !$0.isEmpty })
        // Un docente con più materie mette tutto insieme: senza un argomento in comune contano le date,
        // e si lascia fuori ciò che nomina un'altra delle sue ("Fisica: termodinamica" per matematica).
        let names = SmartAgenda.schoolSubjects(subjects)
        func isOther(_ text: String) -> Bool {
            let found = names.mentions(SmartText.ruleText(text))
            return !found.isEmpty && !found.contains { $0.subjects.contains { $0.id == test.subjectId } }
        }
        var materials: [StudyMaterial] = []
        for teacher in didactics where teachers.contains(Self.personKey(teacher.name)) {
            for folder in teacher.folders {
                for content in folder.contents {
                    let name = content.name.replacingOccurrences(of: "_", with: " ")
                    let isMentioned = isMentioned("\(name) \(folder.name)") || own.contains { TestTopic.commonStems($0.lesson.topic, name) > 0 }
                    let shared = content.sharedAt.map(LocalDay.init)
                    let isRecent = shared.map { $0 >= from - 7 && $0 <= day } ?? false
                    guard isMentioned || (isRecent && !isOther("\(name) \(folder.name)")) else { continue }
                    materials.append(StudyMaterial(teacher: teacher.name, folder: folder.name, content: content, isMentioned: isMentioned))
                }
            }
        }
        self.materials = Array(materials.sorted {
            $0.isMentioned != $1.isMentioned ? $0.isMentioned : ($0.content.sharedAt ?? .distantPast) > ($1.content.sharedAt ?? .distantPast)
        }.prefix(Self.maximumMaterials))
        self.grades = Array(Self.similarGrades(for: test, in: grades, suggested: similar).prefix(4))
        searches = Self.searches(for: test, topic: topic, lessons: own)
    }

    static func isSameSubject(_ event: AgendaEvent, id: Int?, name: String?) -> Bool {
        if let id, let other = event.subjectId { return id == other }
        guard let name, let other = event.subjectName else { return false }
        return name.localizedCaseInsensitiveCompare(other) == .orderedSame
    }

    /// L'ultima prova della materia prima di questa: dall'agenda o, se lì non c'è, l'ultimo voto scritto.
    static func previousTest(before test: AgendaEvent, agenda: [AgendaEvent], grades: [Grade]) -> LocalDay? {
        let day = test.localDay
        let inAgenda = agenda.filter {
            $0.id != test.id && $0.isActiveTest && $0.localDay < day && isSameSubject($0, id: test.subjectId, name: test.subjectName)
        }.map(\.localDay)
        let graded = grades.filter { $0.code == "GRV0" && !$0.canceled && $0.subjectId == test.subjectId }.map { LocalDay($0.date) }.filter { $0 < day - 6 }
        return (inAgenda + graded).max()
    }

    /// Da quando servono le lezioni: il giorno dopo l'ultima prova, o al massimo tre mesi.
    static func start(for test: AgendaEvent, previous: LocalDay?, yearStart: LocalDay) -> LocalDay {
        max(previous.map { $0 + 1 } ?? yearStart, yearStart, test.localDay - 92)
    }

    /// I voti già presi su argomenti simili: con una parola in comune, o indicati dal modello (`suggested`).
    static func similarGrades(for test: AgendaEvent, in grades: [Grade], suggested: Set<Int> = []) -> [Grade] {
        guard let topic = TestTopic.of(test.notes) else { return [] }
        return grades.filter { grade in
            guard grade.subjectId == test.subjectId, !grade.canceled, grade.value != nil, LocalDay(grade.date) < test.localDay else { return false }
            return suggested.contains(grade.id) || [grade.notes, grade.skillDescription].contains { TestTopic.commonStems(topic, $0 ?? "") > 0 }
        }.sorted { $0.date > $1.date }
    }

    private nonisolated static func personKey(_ name: String) -> String { SmartText.words(name).sorted().joined(separator: " ") }

    private static func searches(for test: AgendaEvent, topic: String?, lessons: [StudyLesson]) -> [String] {
        let subject = test.subjectName.map(SubjectNames.inSentence) ?? ""
        var result: [String] = []
        func stems(_ text: String) -> Set<String> { Set(SmartText.topicWords(text).map(SmartText.stem)) }
        func add(_ text: String) {
            // Lo stesso argomento detto due volte basta una volta sola.
            let own = stems(text)
            guard !own.isEmpty, !result.contains(where: { stems($0).isSuperset(of: own) }) else { return }
            let namesSubject = Set(SmartText.words(text)).isSuperset(of: SmartText.words(subject))
            result.append(namesSubject ? text : "\(text) \(subject)")
        }
        if let topic, TestTopic.isSearchable(topic) { add(topic) }
        for item in lessons.filter(\.isMentioned) + lessons.filter({ !$0.isMentioned }) where result.count < maximumSearches {
            if let topic = TestTopic.ofLesson(item.lesson.topic) { add(topic) }
        }
        return result
    }
}
