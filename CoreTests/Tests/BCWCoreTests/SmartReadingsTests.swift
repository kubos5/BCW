import Foundation
import Testing
@testable import BCWCore

/// Le risposte del modello che viaggiano con l'account BCW: lo stesso formato su Android, iOS e web.
struct SmartReadingsTests {
    private let today = Fixture.day(2026, 12, 14)
    private func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }
    private func reading(_ answer: String, _ day: LocalDay? = nil, text: String = "abc") -> SmartReading { SmartReading(text: text, day: day ?? today, answer: answer) }

    /// I valori di riferimento per le altre versioni: cambiandoli le risposte già sul server non valgono più.
    @Test func impronte() {
        #expect(fingerprint("") == "cbf29ce484222325")
        #expect(fingerprint("a") == "af63dc4c8601ec8c")
        #expect(fingerprint("Sentirò chi manca sul capitolo 4") == "5f58241089547bd2", "Lettere accentate in UTF-8")
    }

    @Test func formato() throws {
        let readings = SmartReadings()
            .adding([12: reading("V"), -7: reading("C", today + 3, text: "9f")], as: .events, today: today)
            .adding([12: reading("301 288")], as: .similar, today: today)
            .adding([90: reading("P-E")], as: .notices, today: today)
        #expect(readings.json == (try json("""
            {"events": {"12": "abc|2026-12-14|V", "-7": "9f|2026-12-17|C"}, "similar": {"12": "abc|2026-12-14|301 288"}, "notices": {"90": "abc|2026-12-14|P-E"}}
            """)))
        #expect(readings.of(.events)[12] == reading("V"))
        #expect(readings.of(.similar)[12]?.ids == [301, 288])
        #expect(reading("").ids.isEmpty, "Nessun voto vicino è una risposta")
        #expect(SmartReadings(readings.json) == readings)
        #expect(SmartReadings(try json(#"{"events": "V"}"#)) == nil)
        #expect(SmartReadings(nil) == nil)
    }

    @Test func lettere() {
        #expect(AgendaEvent.Kind.allCases.map(SmartReadings.letter) == ["C", "V", "E"])
        for kind in AgendaEvent.Kind.allCases { #expect(SmartReadings.kind(SmartReadings.letter(kind)) == kind) }
        let actions: [Int: NoticeAction] = [0: .pay, 1: .handIn, 2: .join, 4: .event]
        #expect(SmartReadings.letters(actions, count: 5) == "PCI-E")
        #expect(SmartReadings.actions("PCI-E", count: 5) == actions)
        #expect(SmartReadings.actions("PCI-E", count: 4).isEmpty, "Lette altre frasi")
    }

    /// Il documento delle impostazioni ha un limite: le risposte su giorni passati se ne vanno, ciò che non si conosce resta.
    @Test func risposteVecchie() throws {
        let old = try #require(SmartReadings(try json(#"{"events": {"1": "a|2026-11-10|V", "2": "a|2026-11-20|V", "3": "rotta"}, "domani": {"x": 1}}"#)))
        #expect(Set(old.of(.events).keys) == [1, 2])
        #expect(old.adding([4: reading("E")], as: .events, today: today).json
            == (try json(#"{"events": {"2": "a|2026-11-20|V", "4": "abc|2026-12-14|E"}, "domani": {"x": 1}}"#)))
        let many = Dictionary(uniqueKeysWithValues: (1...500).map { ($0, reading("V", today + $0)) })
        let kept = SmartReadings().adding(many, as: .events, today: today)
        #expect(Set(kept.of(.events).keys) == Set(201...500), "I più lontani nel tempo")
        #expect(try JSONEncoder().encode(kept.json).count < 20_000)
    }

    @Test func unione() throws {
        let base = try json(#"{"events": {"1": "a|2026-12-14|V", "2": "a|2026-12-14|V", "3": "a|2026-11-01|V"}}"#)
        let local = try json(#"{"events": {"1": "a|2026-12-14|E", "2": "a|2026-12-14|V", "5": "a|2026-12-14|C"}}"#)
        let remote = try json("""
            {"events": {"1": "a|2026-12-14|V", "2": "b|2026-12-14|C", "3": "a|2026-11-01|V", "4": "a|2026-12-14|V"}, "similar": {"1": "a|2026-12-14|"}}
            """)
        #expect(SmartReadings.merge(base: base, local: local, remote: remote) == (try json("""
            {"events": {"1": "a|2026-12-14|E", "2": "b|2026-12-14|C", "4": "a|2026-12-14|V", "5": "a|2026-12-14|C"}, "similar": {"1": "a|2026-12-14|"}}
            """)), "Le risposte nuove di tutti e due, quella cambiata qui, quella cambiata là, e non quella tolta qui")
        #expect(SmartReadings.merge(base: nil, local: local, remote: nil) == local, "La prima volta")
        #expect(SmartReadings.merge(base: base, local: base, remote: remote) == remote)
    }
}
