import Foundation

// Le funzioni intelligenti sopra ai dati di `AppModel`: qui si raccolgono i dati, la logica sta nei file accanto. Solo
// nell'app per iPhone e iPad: a BCW Companion bastano l'agenda letta dalle regole e i nomi delle materie, che sono in
// `AppModel`.

extension AppModel {
    // MARK: Agenda

    /// L'utente dice com'è davvero un evento (tipo, giorno, o com'è sul registro); `nil` toglie la correzione e torna
    /// a decidere BCW. La correzione non è una novità: non parte nessuna notifica.
    func correct(_ event: AgendaEvent, _ correction: EventCorrection?) {
        preferences.setEventCorrection(correction, of: event.id)
        if !isDemo { NewsNotifications.markAgendaSeen(model: self) }
        remindersChanged()
    }

    func setSmart(_ feature: SmartFeature, _ enabled: Bool) {
        preferences.setSmart(feature, enabled)
        smart.refresh()
        // Verifiche e scadenze trovate hanno anche il loro promemoria.
        if feature == .events || feature == .notices { remindersChanged() }
    }

    /// Cambiato ciò che va ricordato: si rifanno i promemoria (widget e attività in diretta seguono da sé).
    func remindersChanged() {
        Task { await rescheduleReminders() }
    }

    /// BCW+ è arrivata o non c'è più: le funzioni intelligenti si accendono o si spengono, con i loro promemoria. Le
    /// verifiche che BCW riconosce adesso c'erano già: non sono novità.
    func plusChanged() {
        if !isDemo { NewsNotifications.markRecognizedSeen(model: self) }
        remindersChanged()
        smart.refresh()
    }

    // MARK: Riassunto della giornata

    /// Le frasi del riassunto di un giorno; vuoto se è spento o se non c'è niente da dire.
    func daySummary(_ day: LocalDay) -> [String] {
        guard preferences.uses(.summary) else { return [] }
        // L'orario dice solo a che ora è una prova: con la scheda nascosta non conta.
        let showsEntries = preferences.showsTimetableTab && calendarStatus(on: day.date)?.isHoliday != true
        return DaySummary.sentences(DayFacts(
            day: day, today: .today, minute: TimeOfDay.nowMinutes(of: .now),
            entries: showsEntries ? timetable.entries(on: day.date, includingDraft: false) : [],
            events: events(on: day.date), isDone: { [preferences] in preferences.isCompleted($0) },
            nextTests: agenda.filter { $0.isActiveTest && $0.localDay > day && $0.localDay <= day + 21 }.sorted { $0.begin < $1.begin },
            grades: grades.filter { LocalDay($0.date) == day }, phrases: smart.phrases))
    }

    // MARK: Studio

    /// Il calcolo di `studyPlan`.
    func planStudy() -> StudyPlan {
        guard preferences.uses(.study) else { return StudyPlan() }
        // Anche a dati uguali un aggiornamento lo rifà: "oggi" può essere cambiato.
        _ = lastUpdated
        return StudyPlanner.plan(
            tests: agenda, today: .today, done: preferences.studyLog, daysOff: preferences.studyDaysOff,
            homework: { [unowned self] day in events(on: day.date).count { $0.kind == .homework && !preferences.isCompleted($0) } },
            // La sera tardi non si comincia a studiare: il piano parte da domani.
            startsTomorrow: TimeOfDay.nowMinutes(of: .now) >= 21 * 60)
    }

    private func yearStart(of day: LocalDay) -> LocalDay { LocalDay(CVDate.schoolYear(containing: day.date).start) }

    /// Le lezioni che servono per una prova: da dopo la prova precedente fino a oggi.
    func studyLessons(for test: AgendaEvent) async throws -> [Lesson] {
        let from = StudyGuide.start(for: test, previous: StudyGuide.previousTest(before: test, agenda: agenda, grades: grades),
                                    yearStart: yearStart(of: test.localDay))
        let to = min(.today, test.localDay)
        return from > to ? [] : try await fetchLessons(from: from.date, to: to.date)
    }

    func studyGuide(for test: AgendaEvent, lessons: [Lesson]) -> StudyGuide {
        StudyGuide(test: test, agenda: agenda, lessons: lessons, didactics: didactics, grades: grades, subjects: subjects,
                   yearStart: yearStart(of: test.localDay), similar: smart.similarGrades[test.id] ?? [])
    }

    // MARK: Previsione della media

    /// Le prove in agenda di ogni materia, da domani alla fine del periodo (o dell'anno).
    private func testsAhead(in period: Int?) -> [Int: [AgendaEvent]] {
        let today = LocalDay.today
        let end = period.flatMap { position in periods.first { $0.position == position }?.end } ?? CVDate.schoolYear().end
        let tests = agenda.filter { $0.isActiveTest && $0.localDay > today && $0.localDay <= LocalDay(end) && $0.subjectId != nil }
        return Dictionary(grouping: tests.sorted { $0.begin < $1.begin }) { $0.subjectId ?? 0 }
    }

    /// I voti su argomenti vicini alla prossima prova di ogni materia: con parole in comune, o secondo il modello.
    private func similarGrades(subject: Int? = nil) -> Set<Int> {
        let next = testsAhead(in: nil).filter { subject == nil || $0.key == subject }.compactMap(\.value.first)
        return Set(next.flatMap { test in
            StudyGuide.similarGrades(for: test, in: grades, suggested: smart.similarGrades[test.id] ?? []).map(\.id)
        })
    }

    /// Un periodo già finito non ha più niente da prevedere.
    private func isOver(_ period: Int?) -> Bool {
        guard let end = periods.first(where: { $0.position == period })?.end else { return false }
        return LocalDay(end) < .today
    }

    /// La previsione della media di una materia, contando le prove in agenda (almeno una).
    func forecast(subject: Int, period: Int?) -> Forecast? {
        guard preferences.uses(.forecast), !isOver(period) else { return nil }
        let book = gradeBook
        return AverageForecast.subject(book.grades(in: period).filter { $0.subjectId == subject },
                                       count: AverageForecast.expectedGrades(testsInAgenda: testsAhead(in: period)[subject]?.count ?? 0),
                                       weighted: book.weighted, similar: similarGrades(subject: subject))
    }

    /// La previsione della media generale (di un periodo o dell'anno).
    func overallForecast(period: Int?) -> Forecast? {
        guard preferences.uses(.forecast), !isOver(period) else { return nil }
        let book = gradeBook
        let tests = testsAhead(in: period)
        let upcoming = Dictionary(uniqueKeysWithValues: book.subjects(in: period).map {
            ($0.subjectId, AverageForecast.expectedGrades(testsInAgenda: tests[$0.subjectId]?.count ?? 0))
        })
        return AverageForecast.overall(book, period: period, upcoming: upcoming, similar: similarGrades())
    }

    /// Tutto ciò che mostra la pagina di una previsione (`subject` `nil`: la media generale).
    func forecastReport(subject: Int?, period: Int?) -> ForecastReport? {
        let book = gradeBook
        let periodName = period.flatMap { position in book.activePeriods.first { $0.position == position }?.name }
        let tests = testsAhead(in: period)
        let subjects = book.subjects(in: period).filter { $0.average != nil }
        if let subject {
            guard let forecast = forecast(subject: subject, period: period),
                  let summary = subjects.first(where: { $0.subjectId == subject }) else { return nil }
            return ForecastReport(forecast: forecast, subjectName: summary.name, periodName: periodName, tests: tests[subject] ?? [],
                                  basis: AverageForecast.basis(summary.grades, similar: similarGrades(subject: subject)))
        }
        guard let forecast = overallForecast(period: period) else { return nil }
        let each = subjects.map { ForecastReport.SubjectForecast(summary: $0, forecast: self.forecast(subject: $0.subjectId, period: period)) }
        let counted = each.filter { $0.forecast != nil }.flatMap { tests[$0.id] ?? [] }
        return ForecastReport(forecast: forecast, subjectName: nil, periodName: periodName, tests: counted.sorted { $0.begin < $1.begin },
                              basis: nil, subjects: each)
    }

    // MARK: Nomi delle materie

    /// Nomi più corti per le materie che hanno ancora quello del registro: con le regole e, dove non bastano, con il
    /// modello. `lessons`: anche le materie di queste lezioni (nell'introduzione l'elenco può non essere ancora
    /// arrivato).
    func shortSubjectNames(lessons: [Lesson] = []) async -> [Int: String] {
        var list = subjects
        var known = Set(list.map(\.id))
        for lesson in lessons {
            if let id = lesson.subjectId, known.insert(id).inserted {
                list.append(Subject(id: id, name: lesson.subjectName, order: 0, teachers: []))
            }
        }
        return SubjectNames.proposals(list, extra: await smart.subjectNames(list.filter { $0.name == $0.registerName }))
    }

    /// Cambia il nome di alcune materie (id → nome; vuoto = quello del registro), anche negli eventi dell'orario che
    /// lo usavano.
    func renameSubjects(_ names: [Int: String]) {
        preferences.subjectProposalsClosed = true
        var chosen = preferences.subjectNames.names
        var titles: [Int: (old: Set<String>, new: String)] = [:]
        for subject in subjects {
            guard let written = names[subject.id] else { continue }
            let clean = String(written.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(SubjectNames.maxLength))
            let name = clean.isEmpty ? subject.registerName : clean
            guard name != subject.name else { continue }
            chosen[SmartText.normalized(subject.registerName)] = name == subject.registerName ? nil : name
            titles[subject.id] = ([TimetableEntry.normalized(subject.name), TimetableEntry.normalized(subject.registerName)], name)
        }
        guard !titles.isEmpty else { return }
        preferences.setSubjectNames(chosen)
        timetable.renameSubjects(titles)
    }

    // MARK: Ricerca

    /// Il registro pronto per la ricerca, preparato fuori dal thread principale.
    func searchIndex() async -> SearchIndex {
        await SearchIndex.make(SearchIndex.Contents(
            agenda: agenda, grades: grades, notices: notices, notes: notes, didactics: didactics,
            lessons: lessonsByDay.values.flatMap(\.self), absences: absences, subjects: subjects, periods: periods))
    }

    /// I mesi dell'anno scolastico fino a oggi, dal più recente.
    private var yearMonths: [(from: Date, to: Date)] {
        let today = Date().startOfDay
        var months: [(from: Date, to: Date)] = []
        var from = CVDate.schoolYear().start
        while from <= today, let next = CVDate.calendar.date(byAdding: .month, value: 1, to: from) {
            months.append((from, min(next.adding(days: -1), today)))
            from = next
        }
        return months.reversed()
    }

    private func hasLessons(_ month: (from: Date, to: Date)) -> Bool { hasLoadedLessons(on: month.from) && hasLoadedLessons(on: month.to) }

    var hasAllLessons: Bool { yearMonths.allSatisfy(hasLessons) }

    /// Le lezioni di tutto l'anno, un mese alla volta dal più recente; quelle già scaricate non si ripetono.
    func loadYearLessons() async {
        for month in yearMonths where !hasLessons(month) { await ensureLessons(from: month.from, to: month.to) }
    }
}

/// Una previsione con i dati da cui viene, per la sua pagina.
struct ForecastReport {
    struct SubjectForecast: Identifiable {
        let summary: SubjectSummary
        /// `nil` se i voti sono pochi.
        let forecast: Forecast?
        var id: Int { summary.subjectId }
    }

    let forecast: Forecast
    /// Il nome della materia; `nil` per la media generale.
    let subjectName: String?
    let periodName: String?
    /// Le prove in agenda che si sono contate.
    let tests: [AgendaEvent]
    /// I voti di una materia.
    let basis: ForecastBasis?
    /// Le materie della media generale.
    var subjects: [SubjectForecast] = []
}
