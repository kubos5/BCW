import Foundation
import Testing
@testable import BCWCore

/// La ricerca a frasi: cosa si cerca, quando, di che materia, con quali voti, e gli errori di battitura.
struct SmartSearchTests {
    private let today = Fixture.day(2026, 12, 9)
    private let subjects = [
        Subject(id: 1, name: "Matematica", order: 0, teachers: ["Rossi Giorgio"]), Subject(id: 2, name: "Storia", order: 1, teachers: ["Bianchi Anna"]),
        Subject(id: 3, name: "Lingua e cultura inglese", order: 2, teachers: ["Smith Laura"]), Subject(id: 4, name: "Scienze naturali", order: 3, teachers: ["Verdi Luca"]),
        Subject(id: 5, name: "Fisica", order: 4, teachers: ["Rossi Giorgio"]),
    ]
    private var periods: [Period] {
        [Fixture.period(1, "Trimestre", from: day(2026, 9, 1), to: day(2026, 12, 23)), Fixture.period(2, "Pentamestre", from: day(2027, 1, 7), to: day(2027, 6, 8))]
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> LocalDay { Fixture.day(year, month, day) }

    private func event(_ id: Int, _ day: LocalDay, _ notes: String, _ subject: Int?, _ kind: AgendaEvent.Kind) -> AgendaEvent {
        Fixture.event(id, day, notes, subject: subjects.first { $0.id == subject }?.pair, author: "Rossi Giorgio", hour: 8, kind: kind)
    }

    private func grade(_ id: Int, _ day: LocalDay, _ value: Double, _ subject: Int, notes: String? = nil, component: String = "Scritto") -> Grade {
        Fixture.grade(id, day, value, subject: subjects.first { $0.id == subject }!.pair, notes: notes, component: component)
    }

    private func lesson(_ id: Int, _ day: LocalDay, _ topic: String, _ subject: Int) -> Lesson {
        Fixture.lesson(id, day, author: "Bianchi Anna", subject: subjects.first { $0.id == subject }!.pair, topic: topic)
    }

    private var index: SearchIndex {
        SearchIndex(SearchIndex.Contents(
            agenda: [
                event(1, day(2027, 1, 14), "Verifica sui logaritmi", 1, .test),
                event(2, day(2026, 12, 15), "Verifica sulle funzioni esponenziali", 1, .test),
                event(3, day(2026, 12, 11), "Interrogazione sulla rivoluzione francese", 2, .test),
                event(4, day(2027, 1, 12), "Esercizi pag. 120", 1, .homework),
                event(5, day(2026, 11, 10), "Verifica di storia", nil, .test),
            ],
            grades: [
                grade(1, day(2026, 10, 5), 5.5, 1, notes: "Verifica sulle disequazioni"), grade(2, day(2026, 11, 5), 7, 1), grade(3, day(2026, 11, 20), 4, 5),
                grade(4, day(2026, 10, 20), 8.5, 2, component: "Orale"), grade(5, day(2026, 12, 1), 6, 3),
            ],
            lessons: [lesson(1, day(2026, 10, 14), "La rivoluzione francese: gli Stati generali", 2), lesson(2, day(2026, 11, 3), "Napoleone", 2)],
            subjects: subjects, periods: periods
        ))
    }

    @Test func frasi() {
        let index = index
        func ids(_ query: String) -> [String] { index.search(index.parse(query, today: today), today: today).flatMap(\.docs).map(\.id) }
        #expect(ids("verifiche di matematica a gennaio") == ["a1"])
        #expect(ids("Verifiche di matematica") == ["a2", "a1"])
        #expect(ids("interrogazioni") == ["a3"])
        #expect(ids("voti sotto il 6") == ["g3", "g1"])
        #expect(ids("voti di matematica insufficienti") == ["g1"])
        #expect(ids("insufficienze") == ["g3", "g1"])
        #expect(ids("voti sopra l'8") == ["g4"])
        #expect(ids("voti orali") == ["g4"])
        #expect(ids("voti tra 6 e 7") == ["g5", "g2"])
        #expect(ids("voti da 6 in su") == ["g5", "g2", "g4"])
        #expect(ids("i miei voti migliori") == ["g4", "g2", "g5", "g1", "g3"])
        #expect(ids("compiti di gennaio") == ["a4"])
        #expect(ids("verifiche di storia a novembre") == ["a5"])
        // Quello che resta si cerca nei testi: anche al singolare, e nell'ordine che si vuole.
        #expect(ids("logaritmo") == ["a1"])
        #expect(ids("quando abbiamo fatto la rivoluzione francese") == ["a3", "l1"])
        #expect(ids("lezioni di storia di ottobre") == ["l1"])
        #expect(ids("verifiche di questa settimana") == ["a3"])
        #expect(ids("verifiche della prossima settimana") == ["a2"])
        #expect(ids("astronomia").isEmpty)
    }

    @Test func date() {
        let index = index
        func range(_ query: String) -> [LocalDay?] {
            let parsed = index.parse(query, today: today)
            return [parsed.from, parsed.to]
        }
        #expect(range("voti da ottobre a dicembre") == [day(2026, 10, 1), day(2026, 12, 31)])
        #expect(range("compiti dal 3 al 10 dicembre") == [day(2026, 12, 3), day(2026, 12, 10)])
        #expect(range("cosa c'è il 12 gennaio") == [day(2027, 1, 12), day(2027, 1, 12)])
        #expect(range("voti del trimestre") == [day(2026, 9, 1), day(2026, 12, 23)])
        #expect(range("verifiche del secondo periodo") == [day(2027, 1, 7), day(2027, 6, 8)])
        #expect(range("compiti per domani") == [day(2026, 12, 10), day(2026, 12, 10)])
        #expect(range("voti dell'ultimo mese") == [day(2026, 11, 9), today])
        #expect(range("voti degli ultimi 7 giorni") == [day(2026, 12, 2), today])
        #expect(range("voti da novembre") == [day(2026, 11, 1), nil])
        #expect(range("voti fino a ottobre") == [nil, day(2026, 10, 31)])
        // Cercando voti "lunedì" è quello passato, cercando compiti è il prossimo.
        #expect(range("voti di lunedì") == [day(2026, 12, 7), day(2026, 12, 7)])
        #expect(range("compiti di lunedì") == [day(2026, 12, 14), day(2026, 12, 14)])
        #expect(range("prossime verifiche") == [today, nil])
        #expect(range("esercizi pagina 12") == [nil, nil])
    }

    @Test func erroriDiBattitura() {
        let index = index
        func parse(_ query: String) -> SmartQuery { index.parse(query, today: today) }
        func ids(_ query: String) -> [String] { index.search(parse(query), today: today).flatMap(\.docs).map(\.id) }
        #expect(ids("verfiche di matemaitca a genaio") == ["a1"])
        #expect(parse("verfiche di matemaitca").isCorrected)
        #expect(ids("logarimti") == ["a1"])
        #expect(ids("rivoluzone") == ["a3", "l1"])
        // Una parola ancora a metà non è un errore.
        for query in ["logar", "matem", "interrog", "verif", "rivol"] { #expect(!parse(query).isCorrected, "\(query)") }
        // E una parola che non c'è non diventa un'altra.
        #expect(!parse("astronomia").isCorrected)
    }

    @Test func termini() {
        let index = index
        func parse(_ query: String) -> SmartQuery { index.parse(query, today: today) }
        let query = parse("verifiche di matematica a gennaio")
        #expect(query.terms.map(\.label) == ["Verifiche", "Matematica", "Gennaio"])
        #expect(query.removing(query.terms[2]) == "verifiche di matematica")
        #expect(query.removing(query.terms[0]) == "di matematica a gennaio")
        #expect(parse("voti sotto il 6").terms.map(\.label) == ["Voti", "Sotto il 6"])
        // Con la ricerca a frasi spenta conta il testo com'è.
        #expect(SmartQuery.plain(" sotto il 6 ").phrase == "sotto il 6")
        #expect(parse("la").phrase == "la")
    }

    @Test func significato() async {
        let index = index
        func parse(_ query: String) -> SmartQuery { index.parse(query, today: today) }
        #expect(parse("lezioni su come funziona il cuore").meaning == "su come funziona il cuore", "Senza i pezzi capiti")
        #expect(parse("lezioni napoleon").meaning == "napoleon", "Con le parole dell'utente, non con quelle corrette")
        let war = SearchIndex(SearchIndex.Contents(agenda: [event(9, today, "La guerra dei Trent'anni", 2, .test)], subjects: subjects, periods: periods))
        #expect(!war.parse("treno a vapore", today: today).isCorrected, "\"Trent'anni\" non insegna la parola \"trent\"")
        #expect(parse("verifiche di matematica a gennaio").meaning == "", "Solo filtri: non c'è niente da cercare per significato")
        let query = parse("la caduta del re")
        #expect(index.byAnyWord(query, words: ["rivoluzione francese", "stati generali", "parte"], limit: 6).map(\.id) == ["l1", "a3"])
        #expect(index.byAnyWord(query, words: ["arti"], limit: 6).isEmpty, "Una parola dentro un'altra non conta")
        #expect(index.byAnyWord(parse("verifiche sulla caduta del re"), words: ["rivoluzione"], limit: 6).map(\.id) == ["a3"], "I filtri della frase restano")
        // Costruito in disparte è lo stesso indice.
        let other = await SearchIndex.make(SearchIndex.Contents(agenda: [event(9, today, "La guerra dei Trent'anni", 2, .test)], subjects: subjects, periods: periods))
        #expect(other.docs.map(\.id) == war.docs.map(\.id) && other.known == war.known)
    }
}
