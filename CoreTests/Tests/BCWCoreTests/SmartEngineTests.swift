import Foundation
import Testing
@testable import BCWCore

/// I motori delle funzioni intelligenti: cosa si chiede ai modelli e quanto ci si fida delle risposte. Nomi inventati.
/// Una per volta: le ultime cambiano le domande, che sono le stesse per tutte.
@Suite(.serialized) struct SmartEngineTests {
    private let monday = Fixture.day(2026, 12, 14)
    private let subjects = [Subject(id: 1, name: "Matematica", order: 0, teachers: ["Rossi Giorgio"]), Subject(id: 2, name: "Storia", order: 1, teachers: ["Bianchi Anna"])]

    @Test func tipiDegliAvvisi() {
        #expect(SmartPrompts.readClasses("1 V\n2 C\n3 E", count: 3) == [0: .test, 1: .homework, 2: .event])
        #expect(SmartPrompts.readClasses("Ecco:\n**1. V**\n- 2: e (uscita)", count: 2) == [0: .test, 1: .event], "Anche con un po' di decorazioni")
        #expect(SmartPrompts.readClasses("1 V\n1 E\n2 C\n9 V", count: 2) == [1: .homework], "Due risposte diverse non valgono, i numeri inventati nemmeno")
        #expect(SmartPrompts.readClasses("Il primo avviso è una verifica, il secondo un compito.", count: 2).isEmpty, "Una spiegazione non è una risposta")
    }

    /// Le domande di `Resources/prove-modello.json`, provate con i modelli veri (`ModelProbe`), sono quelle di BCW.
    @Test func domandeProvate() throws {
        struct Question: Decodable {
            let domanda: String
            let prompt: String
        }
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/prove-modello.json")
        let questions = try JSONDecoder().decode([Question].self, from: Data(contentsOf: file))
        #expect(Set(questions.map(\.domanda)) == Set(SmartTask.allCases.map(\.rawValue)))
        for question in questions {
            let task = try #require(SmartTask(rawValue: question.domanda))
            var rest = Substring(question.prompt)
            for text in task.prompt.split(separator: #/\{[a-z]+\}/#) {
                let range = try #require(rest.range(of: text), "\(task): manca \"\(text)\"")
                rest = rest[range.upperBound...]
            }
        }
    }

    @Test func dateDelleCircolari() {
        #expect(SmartPrompts.readNoticeDates("1 P\n2 N\n3 e\n4 C\n4 I", count: 4) == [0: .pay, 2: .event])
    }

    @Test func paroleVicine() {
        #expect(SmartPrompts.readRelated("fotosintesi, clorofilla, Cloroplasti, piante", query: "come mangiano le piante") == ["fotosintesi", "clorofilla", "cloroplasti"])
        #expect(SmartPrompts.readRelated("Ecco le parole che potrebbero comparire nei testi giusti", query: "piante").isEmpty, "Una frase non è una parola da cercare")
        let many = (0..<30).map { "parola\(Character(UnicodeScalar(UInt8(97 + $0 % 26))))\($0 / 26 == 0 ? "a" : "b")" }.joined(separator: ", ")
        #expect(SmartPrompts.readRelated(many, query: "x").count == 10)
    }

    @Test func frasiDegliEventi() {
        let notes = ["AUTORE IN BIBLIOTECA", "Raccolta alimentare Caritas", "Conteggio ore"]
        #expect(SmartPrompts.readPhrases("1. un autore in biblioteca\n2 una festa di carnevale\n3 0", notes: notes) == [0: "un autore in biblioteca", 1: "", 2: ""])
        #expect(SmartPrompts.readPhrases("1. 1. Domani c'è un autore in biblioteca.", notes: notes) == [0: "un autore in biblioteca"], "L'ora e \"domani c'è\" li aggiunge BCW")
        #expect(SmartPrompts.phrases(notes).hasSuffix("1. AUTORE IN BIBLIOTECA\n2. Raccolta alimentare Caritas\n3. Conteggio ore"))
    }

    @Test func nomiBrevi() {
        let names = ["Tecniche di comunicazione e relazione", "Laboratorio di tecnologie musicali", "Teoria, analisi e composizione", "Esecuzione e interpretazione"]
        #expect(SmartPrompts.readSubjectNames("Ecco i nomi:\n1. comunicazione\n2. **Tecnologie musicali**\n3 Musica\n4 Musica", names: names)
            == [0: "Comunicazione", 1: "Tecnologie musicali"])
        #expect(SmartPrompts.readSubjectNames("1. 1. Tecniche di comunicazione e relazione - Comunicazione", names: names) == [0: "Comunicazione"], "Il nome dopo quello del registro")
        #expect(SmartPrompts.readSubjectNames("4 Esecuzione e interpretazione musicale", names: names).isEmpty, "Un nome più lungo non serve")
    }

    /// L'orario con il modello: una lettera per ora, solo tra le materie che a quell'ora ci sono state.
    @Test func orario() {
        let math = (id: 1, name: "Matematica"), history = (id: 2, name: "Storia"), science = (id: 3, name: "Scienze")
        var id = 0
        func lesson(_ week: Int, _ hour: Int, _ subject: (id: Int, name: String)) -> Lesson {
            id += 1
            return Fixture.lesson(id, monday - 7 * week, hour: hour, author: "Rossi Giorgio", subject: subject)
        }
        // Prima ora sempre matematica; alla seconda da due settimane scienze al posto di storia; alla terza una supplenza sola.
        let lessons = (1...6).flatMap { [lesson($0, 1, math), lesson($0, 2, $0 <= 2 ? science : history)] } + [lesson(3, 3, history)]
        let evidence = TimetableEvidence(lessons, today: monday)
        let prompt = evidence.prompt(1)
        #expect(prompt.contains("A = Matematica (docente 1)\nB = Storia (docente 1)\nC = Scienze (docente 1)"))
        #expect(prompt.contains("ora 1: A 6 su 6; ultime 3 settimane: A A A\nora 2: B 4 su 6, C 2 su 6; ultime 3 settimane: B C C\nora 3: nessuna lezione 5 su 6, B 1 su 6; ultime 3 settimane: B - -"))
        #expect(!prompt.contains("Rossi"), "Al modello va un numero, non il nome del docente")
        #expect(prompt.contains("di lunedì"))
        let settings = GenerationSettings()
        func titles(_ answer: String?) -> [String] {
            TimetableGenerator.generate(from: lessons, settings: settings, today: monday, choices: answer.map { evidence.choices(1, answer: $0) } ?? [:]).entries.map { "\($0.start) \($0.title)" }
        }
        #expect(titles("1 A\n2 C\n3 -") == ["480 Matematica", "540 Scienze"])
        #expect(titles("1 -\n2 A\n3 A") == titles(nil), "Una materia di tutte le settimane non sparisce, e una mai vista a quell'ora non compare")
        #expect(titles("1A\n2C\n3-") == ["480 Matematica", "540 Scienze"], "Anche scritta attaccata")
        #expect(titles("Il lunedì c'è matematica alla prima ora.") == titles(nil), "Una risposta a parole non vale")
    }

    @Test func numeri() {
        #expect(SmartPrompts.readNumbers("1, 3", count: 4) == [0, 2])
        #expect(SmartPrompts.readNumbers("0", count: 4).isEmpty)
        #expect(SmartPrompts.readNumbers("1, 2, 3, 4", count: 4).isEmpty, "\"Tutte\" non aiuta")
        #expect(SmartPrompts.readNumbers("Le prove 1 e 3 perché…", count: 4).isEmpty)
    }

    @Test func indirizzoDelServizio() {
        func base(_ text: String) -> String? { CloudSettings.base(text)?.absoluteString }
        #expect(base("https://api.esempio.com/v1/") == "https://api.esempio.com/v1")
        #expect(base(" api.esempio.com/v1/chat/completions ") == "https://api.esempio.com/v1")
        #expect(base("http://api.esempio.com/v1") == nil, "La chiave non viaggia in chiaro")
        #expect(base("https://utente:password@api.esempio.com/v1") == nil)
        #expect(base("prova") == nil)
        #expect(base("") == nil)
        let settings = CloudSettings(address: "api.esempio.com", model: "modello", key: "segreto")
        #expect(!"\(settings) \(String(reflecting: settings)) \(String(describing: Optional(settings)))".contains("segreto"), "La chiave non finisce nei messaggi")
    }

    @Test func risposteDelServizio() throws {
        func body(_ tokens: Int?) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: CloudModel.body(model: "modello", prompt: "Domanda", maximumTokens: tokens)) as? [String: Any])
        }
        #expect(try body(50)["model"] as? String == "modello")
        #expect(try body(50)["max_tokens"] as? Int == 50)
        #expect(try body(50)["top_p"] == nil)
        #expect(try body(nil).keys.sorted() == ["messages", "model"])
        #expect(CloudModel.read(Data(#"{"choices":[{"message":{"role":"assistant","content":"1 V"}}]}"#.utf8)) == "1 V")
        #expect(CloudModel.read(Data("<html>".utf8)) == nil)
        #expect(CloudModel.message(401, host: "api.esempio.com").contains("chiave"))
        #expect(CloudModel.message(429, host: "api.esempio.com").contains("limite"))
    }

    @Test func soloIDubbiVannoAlModello() {
        let doubt = Fixture.event(1, monday, "Orale sulla guerra dei Trent'anni", subject: subjects[1].pair, author: "Bianchi Anna")
        let terse = Fixture.event(2, monday, "Dante, canti I-III", subject: subjects[1].pair, author: "Bianchi Anna")
        let clear = Fixture.event(3, monday, "Verifica scritta sui logaritmi", subject: subjects[0].pair, kind: .test)
        let school = Fixture.event(4, monday, "Assemblea di istituto", author: "Segreteria")
        let moved = Fixture.event(5, monday, "La verifica è rinviata", subject: subjects[0].pair)
        let context = SmartContext(today: monday, subjects: subjects)
        let uncertain = SmartAgenda.uncertain([doubt, terse, clear, school, moved], context: context)
        #expect(uncertain.map(\.event.id) == [1, 2])
        #expect(uncertain.map(\.isNamed) == [true, false])
        let corrected = SmartContext(today: monday, subjects: subjects, corrections: [1: EventCorrection(kind: .event)])
        #expect(SmartAgenda.uncertain([doubt], context: corrected).isEmpty, "Ciò che ha deciso l'utente non si chiede")
        // La risposta del modello vale finché l'utente non dice altro.
        let read = SmartAgenda.read([doubt, terse], context: SmartContext(today: monday, subjects: subjects, guesses: [1: .test, 2: .homework]))
        #expect(read.map(\.kind) == [.test, .homework])
        #expect(read.allSatisfy { $0.smart?.source == .model && $0.smart?.question == nil })
        // Dove il testo non parla di una prova, il modello non può inventarla.
        #expect(SmartAgenda.read([terse], context: SmartContext(today: monday, subjects: subjects, guesses: [2: .test]))[0].kind == .event)
    }

    @Test func iVotiSimiliContanoDiPiu() throws {
        func grade(_ id: Int, _ value: Double, _ notes: String) -> Grade { Fixture.grade(id, monday - (60 - id), value, subject: subjects[0].pair, notes: notes) }
        let grades = [grade(1, 5, "Funzioni esponenziali"), grade(2, 8, "Geometria"), grade(3, 5, "Logaritmi"), grade(4, 8, "Statistica"), grade(5, 8, "Geometria solida")]
        let plain = try #require(AverageForecast.subject(grades, count: 1, weighted: false))
        let near = try #require(AverageForecast.subject(grades, count: 1, weighted: false, similar: [1, 3]))
        #expect(near.expected < plain.expected)
        #expect(near.similarGrades == 2)
        #expect(try abs(#require(AverageForecast.subject(grades, count: 1, weighted: false, similar: [1, 2, 3, 4, 5])).expected - plain.expected) < 0.0001,
                "Se sono tutti simili non cambia nulla")
    }

    // MARK: Menu di debug

    @Test func domandeDiSerie() {
        #expect(SmartDebug.tuning.isDefault)
        for task in SmartTask.allCases {
            #expect(!task.slots.isEmpty, "\(task): senza dati il modello non vede niente")
            #expect(SmartDebug.tuning.mark(task) == "")
        }
        // Il testo di un avviso non può spostare la domanda, nemmeno con una graffa o un dollaro.
        let asked = SmartPrompts.classify(["Portare {avvisi} e $1"])
        #expect(asked.hasSuffix("\n\n1. Portare {avvisi} e $1"))
        #expect(asked.components(separatedBy: "Leggi gli avvisi").count == 2)
    }

    @Test func domandeCambiate() throws {
        defer { SmartDebug.reset() }
        SmartDebug.set("Che cosa sono? {avvisi}", for: .events)
        SmartDebug.set(50, for: .textLength)
        #expect(SmartPrompts.classify([String(repeating: "x", count: 80)]) == "Che cosa sono? 1. " + String(repeating: "x", count: 50))
        #expect(SmartDebug.isChanged(.events))
        #expect(SmartDebug.tuning.mark(.events) != "", "Le risposte alla domanda di prima non valgono")
        #expect(SmartDebug.tuning.mark(.search) == "", "Le altre domande non sono cambiate")
        SmartDebug.set(7, for: .temperature)
        #expect(SmartDebug.tuning.mark(.search) != "", "La temperatura cambia tutte le risposte")
        SmartDebug.set(900, for: .temperature)
        #expect(SmartDebug.tuning[.temperature] == SmartValue.temperature.range.upperBound, "Mai fuori dai limiti")

        SmartDebug.set(isOn: false, for: .events)
        SmartDebug.set(maximumTokens: 100, for: .events)
        SmartDebug.set(false, for: .noticeTitle)
        #expect(!SmartPrompts.noticeDates(title: "Gita a Roma", sentences: ["Entro il 3 maggio"]).contains("Gita"))
        #expect(try SmartDebug.decode(#require(SmartDebug.encode(SmartDebug.tuning))) == SmartDebug.tuning, "Si salva e si rilegge")
        #expect(SmartDebug.decode(Data(#"{"prompts": {"vecchia": "x"}, "off": ["vecchia"]}"#.utf8)) == SmartTuning(), "Una voce che non c'è più si salta")

        // Una domanda per volta torna com'era.
        SmartDebug.restore(.events)
        #expect(!SmartDebug.isChanged(.events))
        #expect(SmartDebug.isChanged(.notices))
        SmartDebug.set(true, for: .noticeTitle)
        SmartDebug.set(0, for: .temperature)
        #expect(SmartDebug.tuning.isDefault, "Rimesso tutto a mano: non resta niente")
    }

    @Test func datiCheIlModelloVede() {
        defer { SmartDebug.reset() }
        let event = Fixture.event(1, monday, "Capitolo 4", subject: (1, "Storia"), author: "Rossi Anna", hour: 9)
        #expect(SmartPrompts.event(event, isRemote: false) == "Capitolo 4")
        for detail in [SmartDetail.eventSubject, .eventTeacher, .eventTime] { SmartDebug.set(true, for: detail) }
        #expect(SmartPrompts.event(event, isRemote: false) == "Storia · Rossi Anna · Lunedì 14, 09:00 – 10:00: Capitolo 4")
        #expect(SmartPrompts.event(event, isRemote: true) == "Capitolo 4", "Il consenso per il servizio online non ne parla: non partono")
    }

    @Test func ultimeDomande() {
        defer { DebugOverrides.shared.menuVisible = false; SmartDebug.clearQuestions() }
        func record(_ prompt: String) { SmartDebug.record(.search, engine: "finto", prompt: prompt, answer: "risposta", error: nil, duration: 0.01) }
        record("domanda")
        #expect(SmartDebug.questions.isEmpty, "Senza menu di debug non si tiene niente")
        DebugOverrides.shared.menuVisible = true
        for index in 0..<60 { record("domanda \(index)") }
        #expect(SmartDebug.questions.count == 40)
        #expect(SmartDebug.questions.first?.prompt == "domanda 59")
    }
}
