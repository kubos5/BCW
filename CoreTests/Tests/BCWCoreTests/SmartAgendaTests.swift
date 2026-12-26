import Foundation
import Testing
@testable import BCWCore

/// L'agenda letta da BCW: materie ricavate, prove spostate, giorni sbagliati e correzioni dell'utente. Nomi inventati.
struct SmartAgendaTests {
    private let italian = Subject(id: 101, name: "Italiano", order: 1, teachers: ["Bianchi Laura"])
    private let latin = Subject(id: 102, name: "Lingua e cultura latina", order: 2, teachers: ["Bianchi Laura"])
    private let math = Subject(id: 103, name: "Matematica", order: 3, teachers: ["Rossi Giorgio"])
    private let history = Subject(id: 106, name: "Storia", order: 4, teachers: ["Verdi Andrea"])
    private let art = Subject(id: 109, name: "Disegno e storia dell'arte", order: 5, teachers: ["Moretti Paolo"])
    private let pe = Subject(id: 110, name: "Scienze motorie e sportive", order: 6, teachers: ["Conti Marco"])
    private let today = Fixture.day(2027, 1, 11) // lunedì

    private func day(_ day: Int, _ month: Int = 1) -> LocalDay { Fixture.day(2027, month, day) }

    /// Orario: lunedì mate, ita, storia · martedì ita, latino, arte · mercoledì mate, mate, storia · giovedì latino, ed. fisica · venerdì arte, mate.
    private func entries(_ day: LocalDay) -> [TimetableEntry] {
        let week = [1: [math, italian, history], 2: [italian, latin, art], 3: [math, math, history], 4: [latin, pe], 5: [art, math]]
        return (week[day.weekday] ?? []).enumerated().map { index, subject in
            TimetableEntry(id: Self.id(day.weekday, index), weekday: day.weekday, start: 480 + index * 60, end: 540 + index * 60, title: subject.name, subjectId: subject.id)
        }
    }

    private static func id(_ weekday: Int, _ index: Int) -> UUID { UUID(uuidString: "00000000-0000-0000-000\(weekday)-00000000000\(index)")! }

    private func event(_ id: Int, _ day: LocalDay, _ text: String, _ subject: Subject? = nil, author: String = "", code: String = "AGNT", hour: Int? = nil) -> AgendaEvent {
        Fixture.event(id, day, text, subject: subject?.pair, author: author, code: code, hour: hour)
    }

    private func read(_ events: AgendaEvent..., corrections: [Int: EventCorrection] = [:], guesses: [Int: AgendaEvent.Kind] = [:], timetable: Bool = true) -> [Int: AgendaEvent] {
        let context = SmartContext(today: today, subjects: [italian, latin, math, history, art, pe], entries: timetable ? entries : { _ in [] },
                                   corrections: corrections, guesses: guesses)
        return Dictionary(uniqueKeysWithValues: SmartAgenda.read(events, context: context).map { ($0.id, $0) })
    }

    @Test func laMateriaDalTestoDalDocenteODallOrario() {
        let list = read(
            event(1, day(13), "Verifica scritta", author: "Rossi Giorgio"),
            event(2, day(18), "Verifica di storia", author: "Rossi Giorgio"),
            // La docente ha due materie: martedì ha italiano e latino, giovedì solo latino.
            event(3, day(14), "Compito in classe", author: "Bianchi Laura"),
            event(4, day(12), "Compito in classe", author: "Bianchi Laura", hour: 9),
            event(5, day(12), "Compito in classe", author: "Bianchi Laura"),
            event(6, day(12), "Verifica di storia dell'arte sul Rinascimento"),
            event(7, day(14), "Verifica ed. fisica"),
            event(8, day(12), "Assemblea di classe", author: "Rossi Giorgio"),
            event(9, day(19), "Interrogazione su Cicerone, latino", author: "Bianchi Laura")
        )
        #expect(list[1]?.subjectName == "Matematica")
        #expect(list[2]?.subjectName == "Storia")
        #expect(list[3]?.subjectId == latin.id)
        #expect(list[4]?.subjectId == latin.id)
        #expect(list[5]?.subjectName == nil)
        #expect(list[5]?.title == "Italiano o Latino")
        #expect(list[6]?.subjectId == art.id)
        #expect(list[7]?.subjectId == pe.id)
        #expect(list[8]?.subjectName == nil)
        #expect(list[9]?.subjectId == latin.id)
        #expect(list[1]?.smart?.subjectInferred == true)
    }

    private func lesson(_ id: Int, _ subject: Subject, _ topic: String, author: String? = nil) -> Lesson {
        Fixture.lesson(id, today - 3, author: author ?? subject.teachers[0], subject: subject.pair, topic: topic)
    }

    @Test func maiIlNomeDelDocenteAlPostoDellaMateria() {
        let civics = Subject(id: 120, name: "Educazione civica", order: 9, teachers: ["Rossi Giorgio", "Bianchi Laura"])
        let physics = Subject(id: 104, name: "Fisica", order: 10, teachers: ["Rossi Giorgio"])
        func title(_ event: AgendaEvent, _ subjects: [Subject], lessons: [Lesson] = [], correction: EventCorrection? = nil) -> String {
            let context = SmartContext(today: today, subjects: subjects, corrections: correction.map { [event.id: $0] } ?? [:], lessons: { lessons })
            return SmartAgenda.read([event], context: context)[0].title
        }
        let pages = event(1, day(13), "Studiare da pag 141 a pag 146\nPag 158 ex 34,37,43", author: "Rossi Giorgio")
        // Educazione civica ce l'hanno in tanti: conta solo se il testo la nomina.
        #expect(title(pages, [math, civics]) == "Matematica")
        #expect(title(event(2, day(13), "Educazione civica: leggere pag. 30", author: "Rossi Giorgio"), [math, civics]) == "Educazione civica")
        // Con due materie vere e nessun indizio si mostrano tutte e due, finché l'utente non sceglie.
        #expect(title(pages, [math, physics, civics]) == "Matematica o Fisica")
        #expect(title(pages, [math, physics, civics], correction: EventCorrection(subjectId: physics.id)) == "Fisica")
        // "Geometria" è matematica, e ciò di cui si è parlato a lezione dice il resto.
        #expect(title(event(3, day(13), "Geometria Pag 155 ex 15,16", author: "Rossi Giorgio"), [math, physics]) == "Matematica")
        let lessons = [lesson(1, italian, "Subordinate temporali e causali"), lesson(2, latin, "Il participio")]
        #expect(title(event(4, day(13), "Grammatica: subordinate temporali es. 37 p. 645", author: "Bianchi Laura"), [italian, latin], lessons: lessons) == "Italiano")
        // Un secondo nome scritto solo da una parte, o un docente che il registro non elenca tra quelli delle materie.
        #expect(title(event(5, day(13), "Es. 3 pag. 4", author: "Rossi Giorgio Maria"), [math]) == "Matematica")
        let signed = [lesson(3, history, "Napoleone", author: "Neri Piero"), lesson(4, history, "Napoleone", author: "Neri Piero")]
        #expect(title(event(6, day(13), "Studiare pag. 90", author: "Neri Piero"), [history], lessons: signed) == "Storia")
    }

    @Test func unaVerificaSenzaMateriaTrovaLaSuaLezione() throws {
        func matched(_ event: AgendaEvent?) -> [UUID] { TimetableEntry.match([event].compactMap(\.self), to: entries(day(13))).matched.keys.sorted { $0.uuidString < $1.uuidString } }
        #expect(matched(read(event(1, day(13), "Verifica scritta", author: "Rossi Giorgio"))[1]) == [Self.id(3, 0)])
        // L'ora scritta nel testo sceglie tra le due ore di matematica.
        #expect(matched(read(event(2, day(13), "Verifica alla seconda ora", math))[2]) == [Self.id(3, 1)])
        // Senza materia né docente basta l'ora.
        #expect(matched(read(event(3, day(13), "Verifica alla terza ora"))[3]) == [Self.id(3, 2)])
        // Come prima quando il testo non dice nulla in più.
        #expect(matched(event(4, day(13), "Verifica", math)) == [Self.id(3, 0)])
    }

    @Test func proponeIlGiornoConLaLezione() throws {
        // Martedì non c'è matematica: il giorno più vicino è mercoledì.
        let test = try #require(read(event(1, day(12), "Verifica di matematica", math))[1])
        #expect(test.smart?.question == .isOnDay(day(13), lesson: true))
        #expect(test.localDay == day(12))
        #expect(read(event(1, day(13), "Verifica di matematica", math))[1]?.smart == nil)
        // Senza orario non propone nulla.
        #expect(read(event(1, day(12), "Verifica di matematica", math), timetable: false)[1]?.smart == nil)
        // Risposte: sposta, oppure resta.
        let moved = try #require(read(event(1, day(12), "Verifica", math), corrections: [1: EventCorrection(day: day(13))])[1])
        #expect(moved.localDay == day(13))
        #expect(moved.smart?.change == .movedFrom(day(12)))
        #expect(moved.smart?.caption(for: moved) == "Spostata da te · sul registro è il 12 gennaio")
        let kept = try #require(read(event(1, day(12), "Verifica", math), corrections: [1: EventCorrection(day: day(12))])[1])
        #expect(kept.smart?.question == nil && kept.localDay == day(12))
    }

    @Test func unaVerificaSpostataCambiaGiorno() throws {
        let list = read(event(1, day(13), "Verifica di matematica", math), event(2, day(11), "La verifica del 13 è spostata al 20", math))
        let test = try #require(list[1]), notice = try #require(list[2])
        #expect(test.localDay == day(20) && test.kind == .test)
        #expect(test.smart?.caption(for: test) == "Spostata dal 13 gennaio")
        #expect(notice.kind == .event && notice.localDay == day(11))
        #expect(notice.smart?.caption(for: notice) == "Avviso: verifica spostata al 20 gennaio")
    }

    @Test func seIlRegistroHaGiaLaVerificaNuovaLaVecchiaESegnataComeSpostata() {
        let list = read(event(1, day(13), "Verifica di matematica", math), event(2, day(20), "Verifica di matematica", math),
                        event(3, day(11), "Verifica spostata dal 13 al 20", math))
        #expect(list[1]?.kind == .event && list[1]?.localDay == day(13))
        #expect(list[1]?.smart?.change == .movedTo(day(20)))
        #expect(list[2]?.kind == .test)
        #expect(list[2]?.smart?.change == .movedFrom(day(13)))
        // Scritto nel giorno nuovo.
        let onNewDay = read(event(1, day(13), "Verifica di matematica", math), event(2, day(20), "Verifica di matematica spostata dal 13", math))
        #expect(onNewDay[1]?.kind == .event)
        #expect(onNewDay[2]?.kind == .test && onNewDay[2]?.localDay == day(20))
    }

    @Test func verificaAnnullataRinviataOCorrettaNelloStessoEvento() {
        let cancelled = read(event(1, day(13), "Verifica di storia", history), event(2, day(11), "La verifica di storia è annullata", history))
        #expect(cancelled[1]?.kind == .event && cancelled[1]?.smart?.change == .cancelled)
        let own = read(event(1, day(13), "Verifica di storia ANNULLATA", history))[1]
        #expect(own?.smart?.change == .cancelled && own?.kind == .event)
        let postponed = read(event(1, day(13), "Verifica di storia rinviata a data da destinarsi", history))[1]
        #expect(postponed?.smart?.change == .postponed)
        let rewritten = read(event(1, day(13), "Verifica di storia spostata al 18", history))[1]
        #expect(rewritten?.localDay == day(18) && rewritten?.kind == .test)
    }

    @Test func conDueVerifichePossibiliNonToccaNulla() {
        let list = read(event(1, day(13), "Verifica di matematica", math), event(2, day(15), "Interrogazioni", math), event(3, day(11), "Verifica rinviata", math))
        #expect(list[1]?.kind == .test && list[2]?.kind == .test)
        #expect(list[1]?.localDay == day(13))
        // Un'altra materia non c'entra.
        let other = read(event(1, day(13), "Verifica di storia", history), event(2, day(11), "Verifica del 13 annullata", math))
        #expect(other[1]?.kind == .test)
        #expect(other[1]?.smart == nil)
    }

    @Test func ilGiornoScrittoNelTesto() {
        let asks = read(event(1, day(11), "Verifica di matematica mercoledì 20", math))[1]
        #expect(asks?.smart?.question == .isOnDay(day(20), lesson: false))
        // Se quel giorno la verifica c'è già, è solo un avviso.
        let notice = read(event(1, day(11), "Verifica di matematica mercoledì 20", math), event(2, day(20), "Verifica", math))
        #expect(notice[1]?.kind == .event)
        #expect(notice[2]?.kind == .test)
    }

    @Test func leCorrezioniDellUtenteVincono() throws {
        let raw = event(1, day(13), "Correzione della verifica", math)
        #expect(raw.kind == .test)
        #expect(read(raw)[1]?.kind == .event)
        let asIs = try #require(read(raw, corrections: [1: EventCorrection(asIs: true)])[1])
        #expect(asIs.kind == .test)
        #expect(asIs.smart?.caption(for: asIs) == "Com'è sul registro")
        let chosen = try #require(read(raw, corrections: [1: EventCorrection(kind: .homework)])[1])
        #expect(chosen.kind == .homework)
        #expect(chosen.smart?.caption(for: chosen) == "Corretto da te · sul registro è una verifica")
    }

    @Test func ilModelloDecideSoloDoveLeRegoleNonSonoSicure() throws {
        let doubtful = event(1, day(13), "Orale", math)
        #expect(read(doubtful)[1]?.smart?.question == .isTest)
        let guessed = try #require(read(doubtful, guesses: [1: .test])[1])
        #expect(guessed.kind == .test)
        #expect(guessed.smart?.caption(for: guessed) == "Riconosciuto dal modello · sul registro è un evento")
        #expect(read(event(2, day(13), "Correzione della verifica", math), guesses: [2: .test])[2]?.kind == .event)
    }

    @Test func chiNonHaBisognoDiNienteRestaComEra() {
        let plain = event(1, day(13), "Verifica di matematica", math)
        let homework = event(2, day(13), "Esercizi pag. 20", math, code: "AGHW")
        let trip = event(3, day(13), "Uscita didattica", author: "Rossi Giorgio")
        let list = read(plain, homework, trip)
        #expect([list[1], list[2], list[3]] == [plain, homework, trip])
    }

    @Test func articoliDavantiAiGiorni() {
        #expect(SmartText.elided("Spostata dal 8 gennaio") == "Spostata dall'8 gennaio")
        #expect(SmartText.elided("spostata al 11 gennaio") == "spostata all'11 gennaio")
        #expect(SmartText.elided("Spostata dal 18 gennaio") == "Spostata dal 18 gennaio")
    }
}
