import Foundation
import Testing
@testable import BCWCore

/// L'orario generato usa sempre la materia del docente di quell'ora, non l'attività registrata al suo posto. Nomi inventati.
struct EffectiveSubjectsTests {
    private let monday = Fixture.day(2026, 11, 30)
    private final class Known { var ids: [String: Int] = [:]; var next = 1 }
    private let known = Known()

    private func lesson(_ week: Int, _ hour: Int, _ teacher: String, _ subject: String, day: Int = 0, type: String = "Lezione", hours: Double = 1) -> Lesson {
        let id = known.ids[subject] ?? 100 + known.ids.count
        known.ids[subject] = id
        known.next += 1
        return Fixture.lesson(known.next, monday - 7 * week + day, hour: hour, duration: hours, author: teacher, subject: (id, subject), type: type)
    }

    private func weeks(_ hour: Int, _ teacher: String, _ subject: String, day: Int = 0, in range: ClosedRange<Int> = 1...6) -> [Lesson] {
        range.map { lesson($0, hour, teacher, subject, day: day) }
    }

    /// Le materie dell'orario per giorno e ora ("1.2" = lunedì, seconda ora).
    private func timetable(_ lessons: [Lesson], _ subjects: [Subject] = []) -> [String: String] {
        let resolved = EffectiveSubjects.resolve(lessons, subjects: subjects, today: monday)
        let entries = TimetableGenerator.generate(from: resolved, settings: GenerationSettings(), today: monday).entries
        return Dictionary(grouping: entries) { "\($0.weekday).\(($0.start - 480) / 60 + 1)" }.mapValues { $0.map(\.title).sorted().joined(separator: "+") }
    }

    @Test func laSuaMateriaAQuellOra() {
        // Lunedì alla prima il docente di matematica ha fatto educazione civica quattro volte su sei.
        let lessons = (1...6).map { lesson($0, 1, "Bianchi Anna", $0 <= 4 ? "Educazione civica" : "Matematica") } + weeks(2, "Verdi Luca", "Storia")
        #expect(timetable(lessons) == ["1.1": "Matematica", "1.2": "Storia"])
    }

    @Test func laSuaMateriaNelleAltreOre() {
        // Sempre educazione civica a quell'ora, ma la docente nelle altre insegna italiano (e qualche volta storia).
        let lessons = weeks(1, "Bianchi Anna", "Educazione civica") + weeks(1, "Bianchi Anna", "Italiano", day: 1) + weeks(2, "Bianchi Anna", "Italiano", day: 1)
            + weeks(1, "Bianchi Anna", "Storia", day: 2)
        #expect(timetable(lessons)["1.1"] == "Italiano")
        // Senza altre lezioni nel periodo lo dice l'elenco delle materie del registro.
        let subjects = [Subject(id: 1, name: "Educazione civica", order: 0, teachers: ["Bianchi Anna"]), Subject(id: 2, name: "Fisica", order: 1, teachers: ["Bianchi Anna"])]
        #expect(timetable(weeks(1, "Bianchi Anna", "Educazione civica"), subjects) == ["1.1": "Fisica"])
    }

    @Test func docenteSostituito() {
        // La docente di storia è stata sostituita quattro volte su sei: due supplenze con la materia del supplente, due con civica.
        let lessons = [5, 6].map { lesson($0, 3, "Verdi Luca", "Storia") } + [1, 2].map { lesson($0, 3, "Neri Carlo", "Diritto", type: "Supplenza") }
            + [3, 4].map { lesson($0, 3, "Neri Carlo", "Educazione civica") } + weeks(1, "Neri Carlo", "Diritto", day: 1)
        #expect(timetable(lessons) == ["1.3": "Storia", "2.1": "Diritto"])
        let resolved = EffectiveSubjects.resolve(lessons, today: monday)
        #expect(Set(resolved.filter { $0.subjectName == "Storia" }.map(\.authorName)) == ["Verdi Luca"])
    }

    @Test func attivitaRiconosciutaDaComeSiUsa() {
        // "Settimana della memoria" non è in nessun elenco: la registrano cinque docenti che insegnano altro.
        let names = ["Italiano", "Matematica", "Inglese", "Scienze", "Arte"]
        let regular = names.enumerated().flatMap { weeks(1, "Docente \($1)", $1, day: $0, in: 4...6) }
        let common = names.enumerated().flatMap { weeks(1, "Docente \($1)", "Settimana della memoria", day: $0, in: 1...3) }
        #expect(timetable(regular + common) == Dictionary(uniqueKeysWithValues: names.enumerated().map { ("\($0 + 1).1", $1) }))
        // Una materia vera resta sua anche se qualche supplente l'ha registrata.
        let math = weeks(1, "Docente Matematica", "Matematica") + ["Italiano", "Inglese", "Arte"].enumerated().map { lesson($0 + 1, 4, "Docente \($1)", "Matematica", day: 3) }
        #expect(EffectiveSubjects.sharedSubjects(math + regular, subjects: []).isEmpty)
    }

    @Test func leAltreRestanoComeSono() {
        let lessons = weeks(1, "Bianchi Anna", "Italiano") + weeks(2, "Bianchi Anna", "Storia") + weeks(3, "Verdi Luca", "Religione")
        #expect(EffectiveSubjects.resolve(lessons, today: monday) == lessons)
        // Un docente che ha solo educazione civica, in un'ora che non è di nessun altro.
        #expect(timetable(weeks(1, "Neri Carlo", "Educazione civica")) == ["1.1": "Educazione civica"])
        // Il sostegno insieme alla lezione non aggiunge una materia; con una lezione di due ore resta la prima, l'altra è della sua materia.
        #expect(timetable(weeks(1, "Bianchi Anna", "Italiano") + weeks(1, "Gialli Eva", "Sostegno")) == ["1.1": "Italiano"])
        let long = weeks(1, "Bianchi Anna", "Italiano") + weeks(2, "Bianchi Anna", "Italiano", in: 1...2) + (3...6).map { lesson($0, 2, "Bianchi Anna", "Educazione civica", hours: 2) }
        #expect(timetable(long) == ["1.1": "Italiano", "1.2": "Italiano", "1.3": "Italiano"])
    }

    @Test func soloSupplenze() {
        // Un'ora sempre fatta in supplenza: la materia registrata è l'unica che si conosce.
        #expect(timetable((1...6).map { lesson($0, 1, "Neri Carlo", "Latino", type: "Supplenza") }) == ["1.1": "Latino"])
    }
}
