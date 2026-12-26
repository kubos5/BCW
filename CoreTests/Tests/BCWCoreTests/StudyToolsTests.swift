import Foundation
import Testing
@testable import BCWCore

/// Argomenti delle prove, riassunto della giornata, piano di studio e previsione della media.
@Suite(.serialized) struct StudyToolsTests {
    private let monday = Fixture.day(2027, 1, 11)
    private static let ids = ["Matematica": 1, "Storia": 2, "Scienze": 3, "Lingua e cultura latina": 4, "Lingua e letteratura italiana": 5]
    private final class Counter { var next = 0; func take() -> Int { next += 1; return next } }
    private let counter = Counter()

    private func event(_ kind: AgendaEvent.Kind, _ day: LocalDay, _ subject: String?, _ notes: String = "Verifica", isFullDay: Bool = false) -> AgendaEvent {
        Fixture.event(counter.take(), day, notes, subject: subject.map { (Self.ids[$0]!, $0) }, author: "Rossi Giorgio", hour: isFullDay ? nil : 8, kind: kind)
    }

    private func test(_ day: LocalDay, _ subject: String, _ notes: String = "Verifica scritta") -> AgendaEvent { event(.test, day, subject, notes) }

    private func grade(_ value: Double, _ day: LocalDay, _ subject: String = "Matematica") -> Grade {
        Fixture.grade(counter.take(), day, value, subject: (Self.ids[subject]!, subject))
    }

    @Test func argomenti() {
        let cases: [(String, String?)] = [
            ("Verifica scritta: il DNA e la sintesi proteica", "Il DNA e la sintesi proteica"),
            ("Compito in classe di matematica sui logaritmi", "Logaritmi"),
            ("Verifica di matematica", nil),
            ("Verifica di storia sulla guerra dei Trent'anni alla terza ora", "Guerra dei Trent'anni"),
            ("Verifica di fisica (dinamica), portare la calcolatrice", "Dinamica"),
            ("Verifica di italiano. Argomenti: Petrarca e il Canzoniere", "Petrarca e il Canzoniere"),
            ("Test di inglese unit 4 and 5", "Unit 4 and 5"),
            ("Verifica di storia dell'arte: Giotto", "Giotto"),
            ("Verifica di matematica il 20 gennaio sulle equazioni esponenziali", "Equazioni esponenziali"),
            ("Interrogazione di filosofia per tutti", nil),
            ("Verifica orale su Kant", "Kant"),
            ("Verifica scritta", nil),
            ("Verifica di latino: versione da Cesare", "Versione da Cesare"),
            ("VERIFICA SCRITTA DI CHIMICA SULLA STECHIOMETRIA", "STECHIOMETRIA"),
            ("Prova comune di matematica (disequazioni e parabola) dalle 8 alle 10", "Disequazioni e parabola"),
            ("Verifica scienze: apparato digerente ed escretore", "Apparato digerente ed escretore"),
            ("Lunedì verifica di geografia sull'Asia orientale", "Asia orientale"),
            ("Test sui verbi irregolari", "Verbi irregolari"),
            ("Interrogazioni programmate (gruppo 2)", nil),
            ("Verifica di diritto: art. 1-12 della Costituzione", "Art. 1-12 della Costituzione"),
            ("Compito in classe di italiano: analisi del testo e tema argomentativo", "Analisi del testo e tema argomentativo"),
            ("Verifica di informatica in laboratorio su array e cicli", "Array e cicli"),
        ]
        for (notes, expected) in cases { #expect(TestTopic.of(notes) == expected, "\(notes)") }
        #expect(!TestTopic.isSearchable("Capitolo 3 e 4"))
        #expect(TestTopic.isSearchable("Equazioni esponenziali"))
        #expect(TestTopic.ofLesson("Introduzione ai logaritmi, esercizi pag. 34 n. 5") == "Logaritmi")
        #expect(TestTopic.ofLesson("Spiegazione: equazioni logaritmiche. Correzione compiti.") == "Equazioni logaritmiche")
        #expect(TestTopic.ofLesson("Verifica scritta di matematica") == nil)
        #expect(TestTopic.ofLesson("Supplenza") == nil)
    }

    @Test func nomiDelleMaterie() {
        #expect(SubjectNames.short("Lingua e cultura straniera (inglese)") == "Inglese")
        #expect(SubjectNames.short("Lingua e letteratura italiana") == "Italiano")
        #expect(SubjectNames.short("Scienze motorie e sportive") == "Educazione fisica")
        #expect(SubjectNames.short("Scienze naturali") == "Scienze")
        #expect(SubjectNames.inSentence("Storia dell'arte") == "storia dell'arte")
        #expect(SubjectNames.inSentence("Tecnologie e progettazione di sistemi informatici") == "TPSIT")
        #expect(SubjectNames.inSentence("Topografia") == "topografia")
        #expect(SubjectNames.short("DISEGNO E STORIA DELL'ARTE") == "Arte")
        #expect(SubjectNames.short("Arte") == "Arte", "Un nome già corto resta com'è")
        #expect(SubjectNames.inSentence("Matematica o Fisica") == "matematica o fisica")
    }

    private func subject(_ id: Int, _ name: String, chosen: String? = nil) -> Subject {
        var subject = Subject(id: id, name: name, order: id)
        if let chosen { subject.name = chosen }
        return subject
    }

    @Test func proposteDeiNomi() {
        let list = [
            subject(1, "Lingua e letteratura italiana"), subject(2, "Matematica"), subject(3, "Scienze motorie e sportive"), subject(4, "Scienze naturali"),
            subject(5, "Scienze integrate (biologia)"), subject(6, "Disegno e storia dell'arte", chosen: "Disegno"), subject(7, "Tecniche di comunicazione e relazione"),
        ]
        // Due materie non finiscono con lo stesso nome, e quelle già rinominate restano come sono.
        #expect(SubjectNames.proposals(list, extra: [7: "Comunicazione"]) == [1: "Italiano", 3: "Educazione fisica", 7: "Comunicazione"])
        #expect(Set(SubjectNames.proposals(list, extra: [7: "Matematica"]).keys) == [1, 3], "Nemmeno con quello di un'altra materia")
    }

    @Test func nomiScelti() {
        let naming = SubjectNaming(["lingua e letteratura italiana": "Italiano"])
        #expect(naming.name(of: "LINGUA E LETTERATURA ITALIANA") == "Italiano")
        #expect(naming.name(of: "Storia") == "Storia")
        let subjects = naming.subjects([subject(1, "Lingua e letteratura italiana")])
        #expect(subjects.map(\.name) == ["Italiano"] && subjects.map(\.registerName) == ["Lingua e letteratura italiana"])
        let agenda = naming.agenda([test(monday, "Lingua e letteratura italiana"), test(monday, "Storia")])
        #expect(agenda.map(\.subjectName) == ["Italiano", "Storia"])
        #expect(agenda.map(\.registerSubject) == ["Lingua e letteratura italiana", nil])
    }

    @Test func frasiDegliEventi() {
        let cases: [(String, String?)] = [
            ("ASSEMBLEA ISTITUTO", "un'assemblea di istituto"),
            ("Assemblea d'istituto dalle ore 10", "un'assemblea di istituto"),
            ("USCITA DIDATTICA AL MUSEO EGIZIO", "un'uscita didattica al museo egizio"),
            ("Uscita didattica a Torino, ritrovo ore 7:30", "un'uscita didattica a Torino"),
            ("Incontro con la Polizia postale in Aula Magna alle 11", "un incontro con la Polizia postale in Aula Magna"),
            ("Scrutini primo quadrimestre", "gli scrutini"),
            ("Sciopero", "uno sciopero"),
            ("Prova di evacuazione", "una prova di evacuazione"),
            ("Autore in biblioteca", nil),
        ]
        for (notes, expected) in cases { #expect(EventPhrase(notes: notes)?.text == expected, "\(notes)") }
        #expect(EventPhrase("gli scrutini").isPlural)
        // Le parole di un modello valgono solo se ci sono anche nell'evento.
        func checked(_ answer: String, _ notes: String) -> String? { EventPhrase.checked(answer, notes: notes)?.text }
        #expect(checked("un autore in biblioteca", "AUTORE IN BIBLIOTECA") == "un autore in biblioteca")
        #expect(checked("un incontro con un famoso scrittore", "AUTORE IN BIBLIOTECA") == nil)
        #expect(checked("un autore in biblioteca alle 12", "Autore in biblioteca alle 10") == nil, "Un'ora inventata")
        #expect(checked("Domani c'è un autore in biblioteca alle ore 10", "Autore in biblioteca ore 10") == "un autore in biblioteca", "L'inizio e l'ora li aggiunge BCW")
        #expect(checked("0", "Autore in biblioteca") == nil)
        #expect(checked("Domani ci sarà un autore in biblioteca", "Autore in biblioteca") == nil)
    }

    private func facts(_ day: LocalDay, entries: [TimetableEntry] = [], events: [AgendaEvent] = [], nextTests: [AgendaEvent] = [], grades: [Grade] = [],
                       phrases: [Int: EventPhrase] = [:]) -> [String] {
        DaySummary.sentences(DayFacts(day: day, today: monday, minute: 16 * 60, entries: entries, events: events, nextTests: nextTests, grades: grades, phrases: phrases))
    }

    @Test func riassuntoDiDomani() {
        let day = monday + 1
        let entries = [TimetableEntry(weekday: 2, start: 480, end: 540, title: "Italiano"), TimetableEntry(weekday: 2, start: 600, end: 660, title: "Matematica")]
        let list = facts(day, entries: entries,
                         events: [test(day, "Matematica", "Verifica di matematica sui logaritmi"), event(.homework, day, "Lingua e cultura latina", "Versione")],
                         nextTests: [test(monday + 3, "Storia")])
        #expect(list == ["Domani c'è la verifica di matematica alle 10:00: logaritmi.", "Resta il compito di latino.", "Giovedì c'è la verifica di storia."])
    }

    /// Solo eventi, verifiche, compiti e voti, con parole di tutti i giorni.
    @Test func riassuntoDegliEventi() {
        let day = monday + 1
        func school(_ notes: String, isFullDay: Bool = false) -> AgendaEvent { event(.event, day, nil, notes, isFullDay: isFullDay) }
        #expect(facts(day, events: [school("ASSEMBLEA ISTITUTO")]) == ["Domani c'è un'assemblea di istituto alle 8:00."])
        #expect(facts(day, events: [school("ASSEMBLEA ISTITUTO", isFullDay: true)]) == ["Domani c'è un'assemblea di istituto."])
        #expect(facts(day, events: [test(day, "Storia"), school("Assemblea di classe")]) == ["Domani c'è la verifica di storia.", "C'è anche un'assemblea di classe alle 8:00."])
        #expect(facts(day, events: [event(.event, day, "Storia", "Correzione della verifica")]) == ["Domani c'è la correzione della verifica di storia alle 8:00."])
        let author = school("AUTORE IN BIBLIOTECA", isFullDay: true)
        #expect(facts(day, events: [author]).isEmpty, "Un evento che non si sa raccontare non si cita alla lettera")
        #expect(facts(day, events: [author], phrases: [author.id: EventPhrase("un autore in biblioteca")]) == ["Domani c'è un autore in biblioteca."])
        #expect(facts(day, events: [event(.homework, day, "Lingua e cultura latina", "Versione")]) == ["Per domani resta il compito di latino."])
    }

    @Test func riassuntoDegliAltriGiorni() {
        #expect(facts(monday + 1, nextTests: [test(monday + 3, "Storia")]) == ["La prossima verifica è giovedì: storia."])
        #expect(facts(monday, entries: [TimetableEntry(weekday: 1, start: 480, end: 540, title: "Storia")], events: [test(monday, "Storia")]) == ["Oggi c'era la verifica di storia."])
        #expect(facts(monday - 3, grades: [grade(8, monday - 3)]) == ["Venerdì 8 è arrivato un voto: 8 di matematica."])
        #expect(facts(monday + 1).isEmpty)
        // Una prova annullata non si annuncia.
        var cancelled = test(monday + 1, "Storia")
        cancelled.smart = SmartInfo(registerKind: .test, registerDay: monday, change: .cancelled)
        #expect(facts(monday + 1, events: [cancelled]).isEmpty)
    }

    @Test func ilPianoDistribuisceLoStudio() {
        let tests = [test(monday + 7, "Matematica"), test(monday + 8, "Storia"), test(monday + 9, "Scienze")]
        let plan = StudyPlanner.plan(tests: tests, today: monday)
        for test in tests {
            let own = plan.sessions.filter { $0.test.id == test.id }
            #expect(own.count == 3)
            #expect(Set(own.map(\.day)).count == own.count, "Una sessione al giorno per prova")
            #expect(own.allSatisfy { $0.day < test.localDay && $0.day >= monday })
            #expect(own.last?.step == .review)
        }
        #expect(plan.days.allSatisfy { plan.sessions(on: $0).count <= 2 }, "Troppo in un giorno")
        #expect(plan.heavy.map(\.tests.count) == [3])
        // Ripeterlo dà lo stesso piano.
        #expect(StudyPlanner.plan(tests: tests, today: monday).sessions == plan.sessions)
    }

    @Test func ilPianoSegueCioCheEFatto() {
        let math = test(monday + 4, "Matematica")
        let plan = StudyPlanner.plan(tests: [math], today: monday, done: [math.id: [monday - 1, monday]])
        #expect(plan.sessions.map(\.isDone) == [true, false])
        #expect(plan.sessions.first?.total == 3)
        // Il giorno prima resta comunque un ripasso, e i giorni liberi si saltano.
        #expect(StudyPlanner.plan(tests: [test(monday + 1, "Storia")], today: monday).sessions.map(\.day) == [monday])
        let rest = StudyPlanner.plan(tests: [test(monday + 8, "Storia")], today: monday, daysOff: [6, 7])
        #expect(rest.sessions.allSatisfy { $0.day.weekday < 6 })
        #expect(rest.sessions.count == 3)
    }

    private func grades(_ values: [Double], _ subject: String = "Matematica") -> [Grade] { values.enumerated().map { grade($1, monday + $0, subject) } }

    @Test func previsione() throws {
        #expect(AverageForecast.subject(grades([7, 7]), count: 1, weighted: false) == nil)
        let steady = try #require(AverageForecast.subject(grades(Array(repeating: 7, count: 6)), count: 2, weighted: false))
        #expect(abs(steady.expected - 7) < 0.01)
        #expect(steady.direction == 0)
        #expect(steady.low < 7 && steady.high > 7 && steady.high - steady.low < 0.8)
        let rising = try #require(AverageForecast.subject(grades([5, 5.5, 6, 7, 7.5, 8]), count: 2, weighted: false))
        #expect(rising.direction == 1)
        // Voti molto diversi: un intervallo più largo.
        let wild = try #require(AverageForecast.subject(grades([4, 9, 5, 9.5, 4, 9]), count: 2, weighted: false))
        #expect(wild.high - wild.low > steady.high - steady.low)
        let book = GradeBook(grades: grades([7, 7, 7, 7, 7]) + grades([9, 9, 9, 9], "Storia"), periods: [], mode: .subjectAverages)
        let overall = try #require(AverageForecast.overall(book, period: nil, upcoming: [1: 1, 2: 1]))
        #expect(abs(overall.expected - 8) < 0.01)
        #expect(overall.newGrades == 2)
        #expect(AverageForecast.overall(book, period: nil, upcoming: [:]) == nil)
    }

    /// L'intervallo promette circa 8 volte su 10: si controlla con studenti inventati di ogni tipo.
    @Test func laPrevisioneEOnesta() {
        var random = SeededRandom(seed: 42)
        func gaussian() -> Double { (-2 * log(Double.random(in: 1e-12..<1, using: &random))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &random)) }
        // I voti si creano dal JSON: gli stessi si riusano, sono poche centinaia in tutto.
        var known: [String: Grade] = [:]
        func grade(_ value: Double, _ index: Int) -> Grade {
            let key = "\(value) \(index)"
            if let grade = known[key] { return grade }
            let grade = Fixture.grade(index, monday + index, value, subject: (1, "Matematica"))
            known[key] = grade
            return grade
        }
        var inside = 0
        let trials = 4000
        for _ in 0..<trials {
            let level = 5 + Double.random(in: 0..<1, using: &random) * 4, deviation = 0.4 + Double.random(in: 0..<1, using: &random) * 1.1, drift = gaussian() * 0.06
            let past = 3 + Int.random(in: 0..<8, using: &random), future = 1 + Int.random(in: 0..<4, using: &random)
            let values: [Double] = (0..<(past + future)).map { index in
                let value: Double = level + drift * Double(index) + gaussian() * deviation
                return min(max((value * 4).rounded() / 4, 1), 10)
            }
            let list = values.prefix(past).enumerated().map { grade($1, $0) }
            guard let forecast = AverageForecast.subject(list, count: future, weighted: false) else { continue }
            if (forecast.low...forecast.high).contains(values.reduce(0, +) / Double(values.count)) { inside += 1 }
        }
        let share = Double(inside) / Double(trials)
        #expect((0.76...0.90).contains(share), "Dentro l'intervallo: \(share)")
    }

    @Test func ricerche() throws {
        func query(_ text: String, _ kind: StudySearch) throws -> String? {
            let url = try #require(kind.url(for: text))
            return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.last?.value?.replacingOccurrences(of: "+", with: " ")
        }
        #expect(try query("proprietà dei logaritmi matematica", .video) == "proprietà dei logaritmi matematica spiegazione")
        #expect(try query("proprietà dei logaritmi matematica", .exercises) == "proprietà dei logaritmi matematica esercizi svolti")
        // In storia non ci sono esercizi svolti: servono domande.
        #expect(try query("guerra dei Trent'anni storia", .exercises) == "guerra dei Trent'anni storia domande e risposte verifica")
        #expect(try query("guerra dei Trent'anni storia", .notes) == "guerra dei Trent'anni storia riassunto schema pdf")
    }
}

/// Numeri a caso sempre uguali (SplitMix64).
private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
