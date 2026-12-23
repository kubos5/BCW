import Foundation
import Testing
@testable import BCWCore

struct SmartDatesTests {
    private let base = Fixture.day(2027, 1, 12) // martedì

    private func days(_ text: String, on day: LocalDay? = nil) -> [String] {
        SmartDates.find(SmartText.ruleText(text), base: day ?? base).map { String($0.from.key.dropFirst(5)) }
    }

    @Test func giorni() {
        #expect(base.weekday == 2)
        #expect(Fixture.day(2028, 2, 29) + 1 == Fixture.day(2028, 3, 1))
        #expect(LocalDay(2027, 2, 29) == nil)
        #expect(LocalDay(Fixture.day(2027, 3, 28).date) == Fixture.day(2027, 3, 28))
        #expect(LocalDay(key: "2027-01-12") == base && base.key == "2027-01-12")
        #expect(Fixture.day(2027, 1, 17).startOfWeek == Fixture.day(2027, 1, 11))
    }

    @Test func dateInItaliano() {
        #expect(days("al 19") == ["01-19"])
        #expect(days("il 19/01") == ["01-19"])
        #expect(days("martedì 19 gennaio") == ["01-19"])
        #expect(days("19 gen.") == ["01-19"])
        #expect(days("1° febbraio") == ["02-01"])
        #expect(days("primo febbraio") == ["02-01"])
        #expect(days("giovedì") == ["01-14"])
        #expect(days("martedì prossimo") == ["01-19"])
        #expect(days("martedì scorso") == ["01-05"])
        #expect(days("domani o dopodomani") == ["01-13", "01-14"])
        #expect(days("dal 12 al 19") == ["01-12", "01-19"])
        #expect(days("il 22 dicembre") == ["12-22"])
        // Il giorno più vicino, anche nel mese dopo.
        #expect(days("al 3", on: Fixture.day(2027, 1, 28)) == ["02-03"])
        #expect(days("a lunedì 18") == ["01-18"])
        #expect(SmartDates.find(SmartText.ruleText("15/01/2028"), base: base).map(\.from) == [Fixture.day(2028, 1, 15)])
    }

    @Test(arguments: ["pag. 12", "es. 3/4", "pag. 20 es. 3/4 e 5/6", "alle 8:30", "cap. 3 e 4", "il 50% dei punti", "20 pagine", "la 3ª ora", "20 euro", "del 1987", "ore 10.30"])
    func numeriCheNonSonoDate(_ text: String) {
        #expect(days(text).isEmpty)
    }

    @Test func preposizioni() {
        let found = SmartDates.find(SmartText.ruleText("Consegnare entro lunedì 18 gennaio il modulo del 5 gennaio"), base: base)
        #expect(found.map(\.preposition) == ["entro", "del"])
    }
}
