import Foundation
import Testing
@testable import BCWCore

/// Le scadenze dalle circolari: frasi come le scrivono le segreterie, con date che contano e date che no.
struct NoticeReaderTests {
    private func read(_ text: String, _ title: String = "Circolare", on day: LocalDay? = nil) -> NoticeReading {
        NoticeReader.read(title: title, texts: [text], published: day ?? Fixture.day(2027, 1, 12))
    }

    /// "20/1 Da pagare € 25", una riga per data.
    private func lines(_ text: String, _ title: String = "Circolare", on day: LocalDay? = nil) -> [String] {
        read(text, title, on: day).dates.map { date in
            func short(_ day: LocalDay) -> String { "\(day.day)/\(day.month)" }
            let end = date.to.map { "-" + short($0) } ?? ""
            let time = date.minute.map { " " + TimeOfDay.string($0) } ?? ""
            return "\(short(date.day))\(end)\(time) \(date.title)\(date.amount.map { " " + $0 } ?? "")"
        }
    }

    private let trip = """
        Milano, 12 gennaio 2027
        Prot. n. 1234/C27 del 11/01/2027
        Agli studenti e alle famiglie delle classi terze
        Oggetto: uscita didattica al Museo della Scienza
        Si comunica che venerdì 29 gennaio 2027 le classi terze parteciperanno all'uscita didattica al Museo della Scienza e della Tecnologia. La quota di partecipazione è di € 25,00 e va versata tramite PagoPA entro il 20 gennaio 2027.
        L'autorizzazione firmata va consegnata al coordinatore entro e non oltre lunedì 18 gennaio.
        Il Dirigente scolastico
        """

    @Test func uscita() throws {
        #expect(lines(trip, "Circ. 45 – Uscita didattica al Museo della Scienza") == ["18/1 Da consegnare", "20/1 Da pagare € 25", "29/1 Uscita didattica"])
        let first = try #require(read(trip).dates.first)
        #expect(first.quote == "L'autorizzazione firmata va consegnata al coordinatore entro e non oltre lunedì 18 gennaio")
        #expect(first.when == "Entro lunedì 18 gennaio")
        #expect(first.shortWhen == "Entro 18 gen")
    }

    @Test func scadenze() {
        #expect(lines("Le adesioni devono pervenire in segreteria... Chi è interessato può iscriversi compilando il modulo Google entro le ore 12:00 di venerdì 22 gennaio.") == ["22/1 12:00 Adesione"])
        #expect(lines("Le iscrizioni ai corsi pomeridiani sono aperte dal 18 al 30 gennaio.") == ["30/1 Adesione"])
        #expect(lines("L'acconto di € 100 va versato entro il 10 febbraio, il saldo di 250,50 euro entro il 10 marzo.") == ["10/2 Da pagare € 100", "10/3 Da pagare € 250,50"])
        #expect(lines("Si prega di riconsegnare il tagliando firmato. Scadenza per la consegna del tagliando: 05/02/2027.") == ["5/2 Da consegnare"])
        #expect(lines("Il termine ultimo è fissato al 31 gennaio.") == ["31/1 Scadenza"])
        #expect(lines("Il contributo volontario va versato entro il 15 maggio.", on: Fixture.day(2026, 10, 10)) == ["15/5 Da pagare"])
        #expect(lines("Chi partecipa all'uscita del 29 gennaio deve consegnare l'autorizzazione entro il 20 gennaio e versare 25 euro entro il 22.")
            == ["20/1 Da consegnare", "22/1 Da pagare € 25", "29/1 Uscita didattica"])
    }

    @Test func appuntamenti() {
        #expect(lines("Si informa che per l'intera giornata del 22 gennaio 2027 è stato proclamato uno sciopero del personale docente e ATA.", "Sciopero del comparto scuola") == ["22/1 Sciopero"])
        #expect(lines("I colloqui generali con le famiglie si terranno giovedì 21 gennaio dalle ore 15:00 alle ore 18:00.") == ["21/1 15:00 Colloqui"])
        #expect(lines("Il viaggio d'istruzione a Praga si svolgerà dall'8 al 12 febbraio 2027.") == ["8/2-12/2 Viaggio d'istruzione"])
        #expect(lines("Gita sulla neve da lunedì 8 a venerdì 12 febbraio: seguirà il programma.") == ["8/2-12/2 Viaggio d'istruzione"])
        #expect(lines("La prima fase si svolgerà il 26 gennaio alle ore 10 in aula magna.", "Olimpiadi di matematica") == ["26/1 10:00 Gara"])
        #expect(lines("Venerdì 5 febbraio le lezioni termineranno alle ore 11:00.").map { $0.replacingOccurrences(of: " 11:00", with: "") } == ["5/2 Uscita anticipata"])
        #expect(lines("Si ricorda la sospensione delle lezioni dal 8 al 9 febbraio per il carnevale.") == ["8/2-9/2 Niente lezioni"])
    }

    @Test func dateCheNonContano() {
        #expect(lines("Vista la circolare n. 12 del 10 novembre e il D.M. 5 febbraio 1998, si ricorda il divieto di fumo.").isEmpty)
        #expect(lines("Roma, lì 13/01/2027\nIl decreto del 3 marzo 2026 resta valido per l'a.s. 2026/27.").isEmpty)
        #expect(lines("Le verifiche si svolgono di norma il sabato. Gli alunni escono alle 13.15, esercizi 12/13.").isEmpty)
        #expect(lines("Il ritiro va fatto entro 5 giorni dalla comunicazione.").isEmpty)
        // Una data che le regole non sanno spiegare resta un dubbio, non una scadenza.
        let reading = read("Le famiglie riceveranno maggiori informazioni sul progetto lettura il 28 gennaio attraverso il sito della scuola.")
        #expect(reading.dates.isEmpty)
        #expect(reading.doubts.map(\.day) == [Fixture.day(2027, 1, 28)])
    }

    /// Frasi scritte sul modello delle circolari di tutti i giorni: titoli, elenchi, periodi, orari, più importi.
    @Test func altreCircolari() {
        #expect(lines("Si informano gli studenti che sono aperte le iscrizioni ai corsi Cambridge. I corsi avranno inizio lunedì 1 febbraio 2027 e termineranno il 30 aprile. Le domande dovranno essere inviate entro sabato 23 gennaio a segreteria@example.it.")
            == ["23/1 Adesione", "1/2 Corso"])
        #expect(lines("Martedì 26 gennaio p.v. è indetta l'assemblea d'istituto. Al termine dell'assemblea gli studenti potranno lasciare la scuola.") == ["26/1 Assemblea"])
        #expect(lines("Come da delibera del Consiglio di Istituto del 28 giugno 2026, le lezioni saranno sospese lunedì 8 e martedì 9 febbraio 2027. Le lezioni riprenderanno mercoledì 10 febbraio.")
            == ["8/2 Niente lezioni", "9/2 Niente lezioni", "10/2 Rientro a scuola"])
        #expect(lines("I partecipanti al viaggio d'istruzione a Vienna (15-19 marzo 2027) sono invitati a versare il saldo di € 230,00 entro e non oltre il 15/02/2027. Riunione informativa il 10 marzo alle ore 18:00 in aula magna.")
            == ["15/2 Da pagare € 230", "10/3 18:00 Riunione", "15/3-19/3 Viaggio d'istruzione"])
        #expect(lines("Le iscrizioni alle classi prime si effettuano dalle ore 8:00 del 13 gennaio alle ore 20:00 del 10 febbraio 2027 sul portale Unica.") == ["10/2 20:00 Adesione"])
        #expect(lines("Le classi 3A e 3B si recheranno al Teatro Carcano il 21/01. Costo del biglietto 14 €. La quota va consegnata al rappresentante di classe entro lunedì.")
            == ["18/1 Da pagare € 14", "21/1 Spettacolo"])
        #expect(lines("Le prove si svolgeranno dal 1° al 31 marzo 2027.", "Prove INVALSI") == ["1/3-31/3 Prove Invalsi"])
        #expect(lines("Il termine per il versamento della quota assicurativa di € 7,50 e del contributo di € 80,00 è fissato al 28/02/2027.") == ["28/2 Da pagare"])
    }

    @Test func promemoria() throws {
        let dates = read(trip).dates
        let event = AgendaEvent(notice: NoticeReminder(noticeId: 5000, noticeTitle: "Circ. 45 – Uscita didattica", date: dates[0]))
        #expect(event.localDay == Fixture.day(2027, 1, 18) && event.isFullDay && event.notice?.noticeId == 5000)
        // Ogni data ha il suo promemoria, anche nella stessa circolare.
        #expect(Set(dates.map { NoticeReminder(noticeId: 5000, noticeTitle: "", date: $0).id }).count == 3)
        let copy = try JSONDecoder().decode(NoticeReminder.self, from: JSONEncoder().encode(event.notice))
        #expect(copy == event.notice)
    }

    @Test func oraEFraseLunga() throws {
        let long = "Si comunica a tutti gli studenti delle classi quarte e quinte interessati ai percorsi per le competenze trasversali e per l'orientamento, compresi quelli che hanno già partecipato lo scorso anno alle attività proposte dai partner, che le domande vanno presentate entro le ore 13.30 del 3 febbraio 2027 all'indirizzo di posta della segreteria didattica"
        let date = try #require(read(long).dates.first)
        #expect(date.minute == 13 * 60 + 30)
        #expect(date.quote.count <= 224 && date.quote.hasPrefix("…") && date.quote.contains("3 febbraio 2027"))
    }
}
