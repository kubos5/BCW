import Foundation

/// La cosa trovata.
enum SearchItem: Hashable {
    case event(AgendaEvent)
    case grade(Grade)
    case lesson(Lesson)
    case notice(Notice)
    case file(DidacticContent, folder: String, teacher: String)
    case note(DisciplinaryNote)
    case absence(AbsenceEvent)
}

/// Una cosa che si può trovare con la ricerca.
struct SearchDoc: Identifiable {
    let id: String
    let kind: SearchKind
    let item: SearchItem
    /// Il testo che dice di cosa parla: è quello che legge anche il modello.
    let content: String
    /// Il resto in cui si cerca: materia, docente, categoria.
    var details: [String?] = []
    var day: LocalDay?
    var subjectId: Int?
    var isOral = false
    var value: Double?
}

/// Tutto il registro pronto per la ricerca. Si costruisce una volta sola quando cambiano i dati, con la parte lunga
/// fuori dal thread principale; poi ogni lettera scritta costa pochi millisecondi.
final class SearchIndex {
    /// I testi di una cosa preparati per i confronti.
    private nonisolated struct Prepared: Sendable {
        let text: String
        let words: Set<String>
        let stems: Set<String>
        let joined: String
        let hasTopic: Bool

        init(_ source: Source) {
            text = SmartQuery.fold(source.text)
            let words = SmartText.words(text)
            self.words = Set(words)
            stems = Set(words.map(SmartText.stem))
            joined = " \(words.joined(separator: " ")) "
            hasTopic = !SmartText.topicWords(source.content).isEmpty
        }
    }

    private nonisolated struct Source: Sendable {
        let content: String
        let text: String
    }

    let docs: [SearchDoc]
    /// Le parole del registro e quante volte compaiono: servono a correggere gli errori di battitura.
    let known: [String: Int]
    private let prepared: [Prepared]
    private let positions: [String: Int]
    private let school: SchoolSubjects
    private let periods: [Period]
    /// Le materie nominate nei testi che non ne hanno una, lette quando servono.
    private var mentioned: [Int: Set<Int>] = [:]

    /// I dati del registro in cui si cerca.
    struct Contents {
        var agenda: [AgendaEvent] = []
        var grades: [Grade] = []
        var notices: [Notice] = []
        var notes: [DisciplinaryNote] = []
        var didactics: [DidacticTeacher] = []
        var lessons: [Lesson] = []
        var absences: [AbsenceEvent] = []
        var subjects: [Subject] = []
        var periods: [Period] = []
    }

    convenience init(_ contents: Contents) {
        let docs = Self.docs(contents)
        self.init(contents, docs: docs, prepared: Self.prepare(docs.map { Self.source($0) }, names: Self.names(contents)))
    }

    /// Come `init`, senza fermare l'interfaccia.
    static func make(_ contents: Contents) async -> SearchIndex {
        let docs = docs(contents)
        let sources = docs.map { source($0) }
        let names = names(contents)
        let prepared = await Task.detached(priority: .userInitiated) { prepare(sources, names: names) }.value
        return SearchIndex(contents, docs: docs, prepared: prepared)
    }

    private init(_ contents: Contents, docs: [SearchDoc], prepared: (docs: [Prepared], known: [String: Int])) {
        self.docs = docs
        self.prepared = prepared.docs
        known = prepared.known
        positions = Dictionary(docs.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        school = SmartAgenda.schoolSubjects(contents.subjects)
        periods = contents.periods
    }

    private static func source(_ doc: SearchDoc) -> Source {
        Source(content: doc.content, text: ([doc.content] + doc.details).compactMap(\.self).joined(separator: " \n "))
    }

    private static func names(_ contents: Contents) -> [String] { contents.subjects.flatMap { [$0.name, $0.registerName] + $0.teachers } }

    private nonisolated static let wholeWord = TextRule("(?<![\\p{L}\\d])[\\p{L}\\d]{4,}(?![\\p{L}\\d'’])")
    private static let oral = TextRule("interrog|\\boral", ignoringCase: true)

    private nonisolated static func prepare(_ sources: [Source], names: [String]) -> (docs: [Prepared], known: [String: Int]) {
        let docs = sources.map(Prepared.init)
        var known: [String: Int] = [:]
        // "Trent'anni" non insegna la parola "trent": altrimenti "treno" sembrerebbe un errore.
        for doc in docs { for match in wholeWord.all(in: doc.text) { known[match.text, default: 0] += 1 } }
        for word in names.flatMap(SmartText.words) where word.count >= 4 { known[word, default: 0] += 1 }
        return (docs, known)
    }

    private static func docs(_ contents: Contents) -> [SearchDoc] {
        let school = SmartAgenda.schoolSubjects(contents.subjects)
        var docs: [SearchDoc] = []
        for event in contents.agenda {
            let kind: SearchKind = switch event.kind { case .test: .tests; case .homework: .homework; case .event: .events }
            docs.append(SearchDoc(id: "a\(event.id)", kind: kind, item: .event(event), content: event.notes, details: [event.subjectName, event.authorName],
                                  day: event.localDay, subjectId: event.subjectId, isOral: oral.matches(event.notes)))
        }
        for grade in contents.grades {
            docs.append(SearchDoc(id: "g\(grade.id)", kind: .grades, item: .grade(grade), content: [grade.notes, grade.skillDescription].compactMap(\.self).joined(separator: ". "),
                                  details: [grade.subjectName, grade.kind, grade.teacherName, grade.displayValue], day: LocalDay(grade.date), subjectId: grade.subjectId,
                                  isOral: grade.kind.localizedCaseInsensitiveContains("oral"), value: grade.value))
        }
        var seen: Set<String> = []
        for lesson in contents.lessons where lesson.topic.contains(where: { !$0.isWhitespace }) {
            let day = LocalDay(lesson.date)
            guard seen.insert("\(day.epochDay)|\(lesson.subjectId ?? 0)|\(lesson.topic)").inserted else { continue }
            docs.append(SearchDoc(id: "l\(lesson.id)", kind: .lessons, item: .lesson(lesson), content: lesson.topic, details: [lesson.subjectName, lesson.authorName],
                                  day: day, subjectId: lesson.subjectId))
        }
        for notice in contents.notices where !notice.isDeleted {
            docs.append(SearchDoc(id: "n\(notice.id)", kind: .notices, item: .notice(notice), content: notice.title,
                                  details: [notice.category] + notice.attachments.map(\.fileName), day: notice.publishedAt.map(LocalDay.init)))
        }
        for teacher in contents.didactics {
            let own = school.byTeacher(teacher.name)
            for folder in teacher.folders {
                let named = school.mentions(SmartText.ruleText(folder.name)).first?.subjects ?? []
                let subject = own.count == 1 ? own[0].id : named.count == 1 ? named[0].id : nil
                for content in folder.contents {
                    docs.append(SearchDoc(id: "f\(content.id)", kind: .files, item: .file(content, folder: folder.name, teacher: teacher.name),
                                          content: "\(folder.name): \(content.name.replacingOccurrences(of: "_", with: " "))", details: [teacher.name],
                                          day: content.sharedAt.map(LocalDay.init), subjectId: subject))
                }
            }
        }
        for note in contents.notes {
            docs.append(SearchDoc(id: "o\(note.category.rawValue)\(note.id)", kind: .notes, item: .note(note), content: note.text,
                                  details: [note.authorName, note.category.singular], day: LocalDay(note.date)))
        }
        for absence in contents.absences {
            docs.append(SearchDoc(id: "b\(absence.id)", kind: .absences, item: .absence(absence), content: "\(absence.kind.title) \(absence.justificationReason ?? "")",
                                  day: LocalDay(absence.date)))
        }
        return docs
    }

    // MARK: Ricerca

    func parse(_ query: String, today: LocalDay = .today) -> SmartQuery {
        SmartQuery.parse(query, subjects: school, periods: periods, today: today, known: known)
    }

    /// Le cose trovate, per tipo e già in ordine: prima le più vicine a oggi, i voti e le lezioni dal più recente.
    func search(_ query: SmartQuery, today: LocalDay = .today) -> [(kind: SearchKind, docs: [SearchDoc])] {
        let found = docs.indices.filter { matches($0, query) }.map { docs[$0] }
        return Dictionary(grouping: found, by: \.kind).sorted { $0.key < $1.key }.map { ($0.key, sorted($0.value, for: query, today: today)) }
    }

    /// I filtri della frase, senza le parole: servono anche alla ricerca per significato.
    func passesFilters(_ doc: SearchDoc, _ query: SmartQuery) -> Bool {
        if !query.kinds.isEmpty, !query.kinds.contains(doc.kind) { return false }
        if query.from != nil || query.to != nil {
            guard let day = doc.day else { return false }
            if let from = query.from, day < from { return false }
            if let to = query.to, day > to { return false }
        }
        if let grades = query.grades, doc.kind == .grades, doc.value.map(grades.contains) != true { return false }
        if query.onlyOral, doc.kind == .tests || doc.kind == .grades, !doc.isOral { return false }
        guard !query.subjects.isEmpty, !query.subjects.contains(where: { $0.id == doc.subjectId }) else { return true }
        // Un evento senza materia, una circolare o una nota possono nominarla nel testo.
        guard doc.subjectId == nil, let position = positions[doc.id] else { return false }
        return query.subjects.contains { subjectsNamed(in: position).contains($0.id) }
    }

    private func subjectsNamed(in position: Int) -> Set<Int> {
        if let found = mentioned[position] { return found }
        let found = Set(school.mentions(SmartText.ruleText(docs[position].content)).flatMap(\.subjects).map(\.id))
        mentioned[position] = found
        return found
    }

    private func matches(_ position: Int, _ query: SmartQuery) -> Bool {
        let text = prepared[position]
        if let phrase = query.phrase { return text.text.contains(SmartQuery.fold(phrase)) }
        return query.words.allSatisfy { word in
            text.text.contains(word) || (word.count > 4 && text.stems.contains(SmartText.stem(word)))
        } && passesFilters(docs[position], query)
    }

    /// Un'assenza o "vedi allegato" non parlano di niente.
    func isMeaningful(_ doc: SearchDoc) -> Bool { doc.kind != .absences && positions[doc.id].map { prepared[$0].hasTopic } == true }

    /// Le cose che contengono almeno una delle parole suggerite da un modello. Una parola rara conta più di una comune;
    /// quelle che stanno ovunque ("verifica", "libro") non dicono niente e si saltano.
    func byAnyWord(_ query: SmartQuery, words: [String], limit: Int) -> [SearchDoc] {
        var scores: [Int: Double] = [:]
        for word in words.map(SmartQuery.fold) {
            let found = docs.indices.filter { hasWord($0, word) }
            guard !found.isEmpty, found.count <= max(6, docs.count / 6) else { continue }
            let weight = log(Double(docs.count) + 1) - log(Double(found.count))
            for position in found where isMeaningful(docs[position]) && passesFilters(docs[position], query) { scores[position, default: 0] += weight }
        }
        return scores.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            let (first, second) = (docs[a.key].day?.epochDay ?? 0, docs[b.key].day?.epochDay ?? 0)
            return first == second ? a.key < b.key : first > second
        }.prefix(limit).map { docs[$0.key] }
    }

    /// La parola intera (o la stessa con un'altra desinenza), non un pezzo di un'altra: "arte" non è in "parte".
    private func hasWord(_ position: Int, _ word: String) -> Bool {
        let text = prepared[position]
        if word.contains(" ") { return text.joined.contains(" \(word) ") }
        return text.words.contains(word) || (word.count > 4 && text.stems.contains(SmartText.stem(word)))
    }

    /// Dello stesso tipo, o tutti dell'agenda.
    func sorted(_ list: [SearchDoc], for query: SmartQuery, today: LocalDay = .today) -> [SearchDoc] {
        guard let kind = list.first?.kind else { return [] }
        func day(_ doc: SearchDoc) -> Int { doc.day?.epochDay ?? 0 }
        if kind == .grades, query.gradeOrder != 0 {
            return list.filter { $0.value != nil }.sorted { ($0.value! * Double(query.gradeOrder)) > ($1.value! * Double(query.gradeOrder)) }
        }
        if kind <= .events {
            if query.from != nil, query.to != nil { return list.sorted { day($0) < day($1) } }
            return list.sorted { abs(day($0) - today.epochDay) < abs(day($1) - today.epochDay) }
        }
        return list.sorted { day($0) > day($1) }
    }
}
