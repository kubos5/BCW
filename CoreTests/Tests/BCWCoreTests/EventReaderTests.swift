import Foundation
import Testing
@testable import BCWCore

/// Le frasi dei docenti, come si trovano nell'agenda, e come devono essere lette dalle sole regole.
struct EventReaderTests {
    private let day = Fixture.day(2027, 1, 12) // martedì

    private func verdict(_ text: String, code: String = "AGNT", subject: Bool = true) -> EventReader.Verdict {
        let event = Fixture.event(1, day, text, subject: subject ? (103, "Matematica") : nil, author: "Rossi Giorgio", code: code, hour: 9)
        return EventReader.verdict(EventReader.read(event.notes, code: event.code, day: event.localDay), code: event.code, base: event.kind, hasSubject: subject)
    }

    private func check(_ expected: AgendaEvent.Kind, _ texts: [String], code: String = "AGNT", subject: Bool = true, _ location: SourceLocation = #_sourceLocation) {
        for text in texts {
            let found = verdict(text, code: code, subject: subject)
            #expect(found.kind == expected && !found.question, "«\(text)» → \(found.kind)\(found.question ? " (chiede)" : "")", sourceLocation: location)
        }
    }

    private func checkAsks(_ texts: [String], code: String = "AGNT", _ location: SourceLocation = #_sourceLocation) {
        for text in texts {
            let found = verdict(text, code: code)
            #expect(found.question, "«\(text)» → \(found.kind) senza chiedere", sourceLocation: location)
        }
    }

    @Test func verificheEInterrogazioni() {
        check(.test, [
            "Verifica di matematica", "VERIFICA SCRITTA: equazioni di secondo grado", "Verif. sui logaritmi", "verifica orale", "Verifiche orali",
            "Compito in classe", "Compito di matematica su cap. 3 e 4", "Tema in classe", "Versione in classe di Cicerone", "Dettato in classe",
            "Interrogazioni programmate: Rossi, Bianchi", "Interrogazione", "Interrogati: Verdi, Neri, Gialli pag. 20-30", "Interrogo i volontari",
            "Interrogherò chi manca", "Test sul capitolo 5", "Test", "TEST DI GRAMMATICA", "Test d'ingresso", "Prova scritta", "Prova orale", "Prova pratica di laboratorio",
            "Prova strutturata sui moduli 1 e 2", "Prove parallele", "Prova comune di matematica", "Prova di recupero", "Prova di matematica",
            "Simulazione prima prova", "Prima prova scritta comune", "Simulazione della seconda prova dell'esame di Stato", "Simulazione 2ª prova", "Simulazione del colloquio orale",
            "Written test unit 4", "Reading test", "Listening exam", "Klassenarbeit", "Quiz valutato sulla cellula", "Orale di storia", "Scritto di latino",
            "Studiare cap. 3 e 4\nVerifica scritta alla terza ora", "Portare la calcolatrice. Verifica", "Verifica di disegno: portare squadra e compasso",
            "Verifica: ripassare tutto il programma", "Recupero verifica di matematica per gli assenti", "Ricordo la verifica capitoli 1-3",
            "Verifica (recupero assenti)", "Verifica formativa sulle disequazioni",
            "Tema", "Tema di italiano", "TEMA ARGOMENTATIVO", "Tema su Manzoni", "Compito", "Compito matematica", "Compito sulle disequazioni", "Prova sui verbi irregolari",
            "Verifica pag. 30-45 ed esercizi", "Interrogazione da pag 20 a pag 30",
        ])
    }

    /// Pagine ed esercizi, comunque siano scritti, sono un compito: le prime due un modello le leggeva come verifiche.
    @Test func pagineEdEserciziSonoCompiti() {
        check(.homework, [
            "Geometria Pag 155 ex 15,16", "Grammatica: subordinate temporali, causali e finali es. 37 p. 645 ess. 42, 43 e 49 pp. 651-653",
            "Studiare da pag 141 a pag 146\nPag 158 ex 34,37,43,44,47,55", "Esercizi in preparazione alla verifica: dal 24 al 28, 37, dal 44 al 48, 51",
            "Algebra es 12-15", "Storia cap. 5 e 6", "Unità 3 pagine 40-42", "Letteratura pp.120-125", "Analisi logica: eserc. n. 4 e 5", "Versione n. 12",
            "Per casa la scheda sui volumi", "Correzione della verifica. Per casa es. 5 pag. 90", "Tema da consegnare pag. 12", "Compito sul libro pag. 30",
            "Compito pag. 23 n. 4", "Ripasso cap. 3", "Argomenti da studiare: pag. 30",
        ])
        // Anche se BCW non sa di che materia sono.
        check(.homework, ["Pag 155 ex 15,16", "Es. 37 e 38 p. 645"], subject: false)
        // Una lezione raccontata, un'aula o una classe non sono compiti.
        check(.event, [
            "Spiegazione cap. 5, pag. 90-95", "Correzione esercizi pag. 30", "Lezione in aula 12", "Assemblea con la ex 5C",
            "Uscita didattica, ritrovo ore 8 al binario 3",
        ])
        checkAsks(["Orale da pag. 20 a pag. 30"])
    }

    @Test func eventiCheNominanoUnaVerificaSenzaEsserlo() {
        check(.event, [
            "Correzione della verifica", "Correzione verifica di matematica", "Riconsegna delle verifiche", "Consegna verifiche corrette", "Restituzione compiti in classe",
            "Visione della verifica", "Risultati della verifica", "Simulazione di evacuazione", "Prova di evacuazione", "Prova evacuazione ore 10",
            "Prova generale dello spettacolo di Natale", "Esame Cambridge B2 First", "Esami di certificazione DELF", "Test di ammissione all'università", "Test di orientamento",
            "Prove INVALSI", "Verificare di aver restituito i moduli", "Verifica dei documenti per la gita", "Assemblea di classe",
            "Esercitazione in vista della verifica", "Ripasso in vista della verifica", "Spiegazione per la verifica", "Riportare la verifica firmata", "Verifica da far firmare ai genitori",
            "Colloqui con i genitori", "Corso di recupero di matematica", "Sportello di recupero", "Uscita didattica",
            "Calendario delle verifiche del pentamestre", "Commissione d'esame: incontro informativo", "Consiglio di classe", "Tampone: test antigenico",
        ])
    }

    @Test func compitiSegnatiComeEventiOComeVerifiche() {
        check(.homework, [
            "Studiare per la verifica", "Studiare in vista della verifica di venerdì", "Ripassare per l'interrogazione", "Esercizi in preparazione alla verifica",
            "Esercizi pag. 34 n. 5, 6, 7", "Es. 12 a pag. 40", "Leggere il capitolo 5", "Compiti: pag 23", "Completare la scheda", "Portare il libro di testo",
            "Finire gli esercizi iniziati in classe", "Studiare da pag. 100 a pag. 120", "Tradurre la versione n. 12", "Consegnare la relazione di laboratorio",
            "Preparare la verifica", "Guardare il video su YouTube", "Ripassare gli argomenti della verifica", "Correggere gli errori della verifica", "Per lunedì: leggere il canto V",
            "4. Studiare cap. Correzione verifica",
        ])
    }

    @Test func moduliEQuoteRestanoEventi() {
        check(.event, [
            "Portare l'autorizzazione firmata", "Consegnare il modulo per la gita", "Consegnare la quota di 20 euro", "Portare i documenti per lo stage",
        ])
    }

    @Test func compitiDelRegistroVerificheSoloSeLoSonoPerPrimaCosa() {
        check(.test, ["Verifica sui logaritmi", "Compito in classe di matematica", "Interrogazione"], code: "AGHW")
        check(.homework, ["Studiare per la verifica", "Esercizi pag. 30", "Correzione della verifica a casa", "Ripassare", "Studiare cap 4"], code: "AGHW")
        checkAsks(["Studiare cap. 3, verifica"], code: "AGHW")
    }

    @Test func seNonESicuraChiede() {
        checkAsks([
            "Orale", "Scritto", "Recupero", "Presentazioni orali", "Esposizione dei gruppi", "Quiz", "Listening", "Valutazione", "Prova", "Compito di realtà",
            "Esame", "Simulazione", "Attività con voto", "Argomenti della verifica: cap. 1-3",
        ])
    }

    @Test func senzaUnaMateriaNonChiedeENonInventaCompiti() {
        #expect(verdict("Orale", subject: false) == EventReader.Verdict(kind: .event, question: false))
        #expect(verdict("Portare la merenda", subject: false).kind == .event)
        // Una verifica scritta chiaramente lo è comunque.
        #expect(verdict("Verifica di storia", subject: false).kind == .test)
    }

    private func change(_ text: String) -> TextChange? { EventReader.read(text, code: "AGNT", day: day).change }
    private func d(_ month: Int, _ day: Int) -> LocalDay { Fixture.day(2027, month, day) }

    @Test func spostamentiEAnnullamenti() {
        #expect(change("La verifica del 12 è spostata al 19") == TextChange(cancelled: false, from: d(1, 12), to: d(1, 19)))
        #expect(change("Verifica spostata dal 12 al 19 gennaio") == TextChange(cancelled: false, from: d(1, 12), to: d(1, 19)))
        #expect(change("Verifica di matematica spostata al 19/01") == TextChange(cancelled: false, from: nil, to: d(1, 19)))
        #expect(change("Verifica rinviata a giovedì") == TextChange(cancelled: false, from: nil, to: d(1, 14)))
        #expect(change("L'interrogazione di giovedì 14 è rimandata a lunedì 18") == TextChange(cancelled: false, from: d(1, 14), to: d(1, 18)))
        #expect(change("Verifica rinviata a data da destinarsi") == TextChange(cancelled: false, from: nil, to: nil))
        #expect(change("Verifica annullata") == TextChange(cancelled: true, from: nil, to: nil))
        #expect(change("La verifica del 14 è annullata") == TextChange(cancelled: true, from: d(1, 14), to: nil))
        #expect(change("La verifica del 14 non si farà ma sarà recuperata il 20") == TextChange(cancelled: false, from: d(1, 14), to: d(1, 20)))
        #expect(change("Compito in classe del 28 posticipato al 3 febbraio") == TextChange(cancelled: false, from: d(1, 28), to: d(2, 3)))
        #expect(change("La verifica prevista per il 12 si terrà il 15") == TextChange(cancelled: false, from: d(1, 12), to: d(1, 15)))
        #expect(change("Verifica di storia.\nRinviata al 19") == TextChange(cancelled: false, from: nil, to: d(1, 19)))
        #expect(change("Non ci sarà la verifica") == TextChange(cancelled: true, from: nil, to: nil))
    }

    @Test(arguments: [
        "Uscita anticipata alle 12, verifica di storia", "Verifica di storia", "Correzione della verifica spostata", "Lezione sospesa per sciopero",
        "Verifica sulla guerra fredda e il disarmo del 1987",
    ])
    func nonSonoSpostamenti(_ text: String) {
        #expect(change(text) == nil)
    }

    @Test func laDataScrittaAccantoAllaVerifica() {
        func announced(_ text: String) -> LocalDay? { EventReader.read(text, code: "AGNT", day: day).announcedDay }
        #expect(announced("Verifica di storia il 20 gennaio") == d(1, 20))
        #expect(announced("Mercoledì 20: verifica di storia") == d(1, 20))
        #expect(announced("Verifica di storia il 12 gennaio") == nil)
        #expect(announced("Verifica di storia: argomenti dal 15 dicembre") == nil)
        #expect(announced("Verifica sulla Shoah e il 27 gennaio 1945") == nil)
        #expect(announced("Verifica pag. 20-30, es. 3/4") == nil)
    }

    @Test func leOreDellaGiornata() {
        func hours(_ text: String) -> LessonHours? { SmartHours.find(SmartText.ruleText(text)) }
        #expect(hours("Verifica alla terza ora") == LessonHours(fromStart: [3]))
        #expect(hours("Verifica 3ª ora") == LessonHours(fromStart: [3]))
        #expect(hours("Compito in classe 2ª e 3ª ora") == LessonHours(fromStart: [2, 3]))
        #expect(hours("III ora: verifica") == LessonHours(fromStart: [3]))
        #expect(hours("Verifica nelle prime due ore") == LessonHours(fromStart: [1, 2]))
        #expect(hours("Tema nelle ultime due ore") == LessonHours(fromEnd: 2))
        #expect(hours("Interrogazione all'ultima ora") == LessonHours(fromEnd: 1))
        #expect(hours("Verifica ore 10:10") == LessonHours(minute: 610))
        #expect(hours("Verifica alle 9") == LessonHours(minute: 540))
        #expect(hours("Verifica di un'ora") == nil)
        #expect(hours("Verifica pag. 10") == nil)
    }
}
