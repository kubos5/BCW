import Foundation
import Observation
import Testing
@testable import BCWCore

@Observable private final class Source {
    var numbers = [1, 2, 3]
    var factor = 10
    var unrelated = 0
}

/// I valori ricavati (`Derived`) e il formato delle scelte delle funzioni intelligenti nelle impostazioni sincronizzate.
@Suite struct DerivedTests {
    @Test func siRicalcolaSoloSeServe() {
        let source = Source()
        var runs = 0
        let total = Derived { runs += 1; return source.numbers.reduce(0, +) * source.factor }
        #expect(total.value == 60 && total.value == 60 && runs == 1)
        source.unrelated = 1
        #expect(total.value == 60 && runs == 1)
        source.numbers.append(4)
        source.factor = 1
        #expect(total.value == 10 && runs == 2, "Letto subito dopo il cambio è già quello nuovo")
        source.factor = 2
        #expect(total.value == 20 && runs == 3)
    }

    @Test func unoDentroLAltro() {
        let source = Source()
        let total = Derived { source.numbers.reduce(0, +) }
        let text = Derived { "Totale \(total.value)" }
        #expect(total.value == 6 && text.value == "Totale 6")
        source.numbers = [5]
        #expect(text.value == "Totale 5", "Anche se cambia ciò da cui dipende l'altro")
    }

    @Test func avvisaSoloSeCambiaIlRisultato() async {
        let source = Source()
        let isLarge = Derived { source.numbers.count > 3 }
        #expect(!isLarge.value)
        var changes = 0
        func watch() { withObservationTracking { _ = isLarge.value } onChange: { MainActor.assumeIsolated { changes += 1 } } }
        watch()
        source.numbers = [7]
        for _ in 0..<5 { await Task.yield() }
        #expect(changes == 0 && !isLarge.value)
        source.numbers = [1, 2, 3, 4]
        for _ in 0..<5 { await Task.yield() }
        #expect(changes == 1 && isLarge.value)
    }

    @Test func formatoDelleScelte() throws {
        let corrections = [12: EventCorrection(kind: .test, day: Fixture.day(2026, 12, 14), subjectId: 103), -5: EventCorrection(asIs: true)]
        let value = JSONValue(corrections: corrections)
        #expect(value.object?["12"] == .object(["kind": .string("test"), "day": .string("2026-12-14"), "subject": .number(103)]))
        #expect(value.corrections == corrections && JSONValue(saved: value.saved) == value)
        #expect(JSONValue.object(["12": .string("test")]).corrections == nil && JSONValue.object(["12": .object([:]), "x": .object([:])]).corrections == [:])

        let log = [12: Set([Fixture.day(2026, 12, 14), Fixture.day(2026, 12, 12)])]
        #expect(JSONValue(studyLog: log) == .object(["12": .array([.string("2026-12-12"), .string("2026-12-14")])]) && JSONValue(studyLog: log).studyLog == log)
        #expect(JSONValue.object(["storia": .string("Storia")]).subjectNames == ["storia": "Storia"])
        #expect(JSONValue.object(["storia": .string("")]).subjectNames == nil)
        #expect(JSONValue.array([.number(6), .number(7)]).studyDaysOff == [6, 7] && JSONValue.array((1...7).map { .number(Double($0)) }).studyDaysOff == nil)
        #expect(Dictionary(uniqueKeysWithValues: (1...400).map { ($0, true) }).keepingRecent().keys.min() == 101)
    }
}
