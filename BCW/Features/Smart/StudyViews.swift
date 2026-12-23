import SwiftUI

/// Quanti argomenti si vedono prima di "Mostra tutti".
private let few = 6

/// "Cosa studiare" per una verifica (4.2): gli argomenti fatti dopo l'ultima verifica della materia, i compiti, il
/// materiale dei docenti e qualche ricerca pronta di video, esercizi e appunti.
struct StudyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let eventId: Int

    @State private var lessons: [Lesson]?
    @State private var error: String?
    @State private var showsAll = false
    @State private var search = StudySearch.video
    @State private var opener = DidacticOpener()
    /// iPad largo e iPhone in orizzontale: la verifica e le ricerche a sinistra, il resto a destra.
    @State private var isSplit = false

    private var test: AgendaEvent? { model.agenda.first { $0.id == eventId } }

    /// Si rilegge con un'altra verifica, un altro account o dopo un aggiornamento.
    private struct LoadKey: Equatable {
        let event: Int
        let session: UUID
        let updated: Date?
    }

    var body: some View {
        let test = test
        let guide = test.flatMap { test in lessons.map { model.studyGuide(for: test, lessons: $0) } }
        ZStack {
            if let test {
                if isSplit {
                    SplitPage(sideWidth: 360, mainMaxWidth: 760, refresh: { await model.refreshAll() }) {
                        VStack(alignment: .leading, spacing: 24) {
                            hero(test)
                            if let guide { searches(guide) }
                        }
                    } main: {
                        VStack(alignment: .leading, spacing: 24) { details(of: test, guide) }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            hero(test)
                            details(of: test, guide)
                            if let guide { searches(guide) }
                        }
                        .pagePadding()
                        .padding(.bottom, 32)
                    }
                    .tracksPageScroll()
                    .refreshable { await model.refreshAll() }
                }
            } else {
                EmptyState("Verifica non trovata", icon: "test", description: "Forse il docente l'ha tolta dal registro.")
                    .frame(maxHeight: .infinity)
            }
        }
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .themedBackground()
        .pageChrome("Cosa studiare", style: .inline)
        .opensDidactics(with: opener)
        .task(id: LoadKey(event: eventId, session: model.sessionID, updated: model.lastUpdated)) { await load() }
    }

    private func load() async {
        guard let test else { return }
        do {
            lessons = try await model.studyLessons(for: test)
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            lessons = lessons ?? []
            self.error = error.localizedDescription
        }
        if model.didactics.isEmpty { _ = await model.loadDidactics() }
    }

    // MARK: La verifica

    private func hero(_ test: AgendaEvent) -> some View {
        let tint = Theme.subjectColor(test.subjectId)
        let days = test.localDay - .today
        let left = model.studyPlan.sessions.count { $0.test.id == test.id && !$0.isDone }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Shaped(shape: .cookie9Sided, fill: tint.opacity(0.2), size: 52) {
                    Icon("test", size: 26)
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(SubjectNames.short(test.title))
                        .font(.m3(24, weight: 500, rounded: true))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(test.day.longDay)
                        .font(.m3(14))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            if !test.notes.isEmpty {
                Text(test.notes)
                    .font(.m3(15))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: 8) {
                StatusChip(text: days < 0 ? "Già fatta" : days == 0 ? "Oggi" : days == 1 ? "Domani" : "Tra \(days) giorni",
                           icon: "calendarClock", container: Theme.tertiaryContainer, foreground: Theme.onTertiaryContainer)
                if !test.isActiveTest {
                    StatusChip(text: "Non si fa più quel giorno", icon: "calendarMinus",
                               container: Theme.poorContainer, foreground: Theme.onPoorContainer)
                }
                if left > 0 {
                    StatusChip(text: left == 1 ? "1 sessione da fare" : "\(left) sessioni da fare", icon: "target")
                }
            }
        }
        .card(padding: 20, radius: Theme.radii.xl)
    }

    // MARK: Argomenti, compiti, voti e materiale

    @ViewBuilder
    private func details(of test: AgendaEvent, _ guide: StudyGuide?) -> some View {
        if let error { StatusBanner(message: "Non riesco a leggere le lezioni: \(error)") }
        if let problem = opener.error { StatusBanner(message: problem, icon: "alertTriangle") }
        if let guide {
            topics(guide, isComing: test.localDay > .today)
            if !guide.homework.isEmpty {
                ListGroup("Compiti da ripassare") {
                    ForEach(guide.homework.prefix(8)) { event in
                        SegmentCell { AgendaEventRow(event: event, showsDate: true).equatable() }
                    }
                }
            }
            if !guide.grades.isEmpty {
                ListGroup("Voti su argomenti simili") {
                    ForEach(guide.grades) { grade in
                        ListRow(grade.notes ?? grade.skillDescription ?? grade.kind,
                                subtitle: "\(grade.kind) · \(grade.date.shortDayWithYear)") {
                            GradeBadge(grade: grade, size: 44)
                        } trailing: {
                            EmptyView()
                        }
                    }
                }
            }
            if !guide.materials.isEmpty { materials(guide.materials) }
        } else {
            LoadingCard(text: "Leggo le lezioni…")
        }
    }

    private func topics(_ guide: StudyGuide, isComing: Bool) -> some View {
        // Quelli di cui parla il testo della verifica per primi: sono quasi certamente da sapere.
        let sorted = guide.lessons.filter(\.isMentioned) + guide.lessons.filter { !$0.isMentioned }
        let since = guide.previousTest.map { "Dopo l'ultima verifica, del \($0.dayMonth)." }.map(SmartText.elided)
            ?? SmartText.elided("Dal \(guide.from.dayMonth): prima non risulta un'altra verifica.")
        return ListGroup("Argomenti a lezione",
                         footer: sorted.isEmpty ? nil : since + (isComing ? " L'elenco si aggiorna con le prossime lezioni." : "")) {
            if sorted.isEmpty {
                ListRow("Nessun argomento sul registro", subtitle: since) { FormIcon("bookText") } trailing: { EmptyView() }
            }
            ForEach(showsAll ? sorted : Array(sorted.prefix(few))) { item in
                SegmentCell {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.lesson.topic)
                            .font(.m3(15))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Text(item.lesson.date.relativeShortDayName)
                                .font(.m3(13))
                                .foregroundStyle(Theme.secondaryInk)
                            if item.isMentioned {
                                Pill(text: "Nel testo della verifica", color: Theme.tertiary, small: true)
                            }
                        }
                    }
                }
            }
            if sorted.count > few {
                ButtonRow(showsAll ? "Mostra meno" : "Mostra tutti (\(sorted.count))", icon: showsAll ? "chevronUp" : "chevronDown") {
                    withAnimation(Motion.spatial) { showsAll.toggle() }
                }
            }
        }
    }

    /// I file condivisi dai docenti della materia: si aprono come in Materiale didattico.
    private func materials(_ materials: [StudyMaterial]) -> some View {
        ListGroup("Materiale dei docenti") {
            ForEach(materials) { material in
                Button { opener.open(material.content, model: model) } label: {
                    ListRow(material.content.name,
                            subtitle: [material.folder, material.content.sharedAt?.shortDay].compactMap(\.self).joined(separator: " · ")) {
                        FormIcon(material.content.icon)
                    } trailing: {
                        if opener.opening == material.id {
                            InlineProgress()
                        } else if material.isMentioned {
                            Pill(text: "In tema", color: Theme.tertiary, small: true)
                        }
                    }
                }
                .buttonStyle(.listRow)
            }
        }
    }

    // MARK: Ricerche pronte

    @ViewBuilder
    private func searches(_ guide: StudyGuide) -> some View {
        if !guide.searches.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ListHeader("Cerca altro materiale")
                ConnectedButtonGroup(selection: $search, values: StudySearch.allCases, height: 40) { kind, _ in
                    HStack(spacing: 6) {
                        Icon(kind.icon, size: 18)
                        Text(kind.title)
                            .font(.m3(14, weight: 600))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 6)
                }
                .padding(.bottom, 8)
                ListGroup(footer: "Si apre una ricerca su \(search == .video ? "YouTube" : "Google") con le parole prese dal registro. BCW non conosce i risultati: controlla che siano affidabili.") {
                    ForEach(guide.searches, id: \.self) { words in
                        Button {
                            if let url = search.url(for: words) { openURL(url) }
                        } label: {
                            ListRow(words) { FormIcon(search.icon, color: Theme.primary) } trailing: {
                                Icon("externalLink", size: 20)
                                    .foregroundStyle(Theme.onSurfaceVariant)
                            }
                        }
                        .buttonStyle(.listRow)
                        .accessibilityHint("Apre una ricerca nel browser")
                    }
                }
            }
        }
    }
}

// MARK: - Piano di studio

/// Il piano di studio (Tu › Didattica): le sessioni giorno per giorno, le settimane pesanti e i giorni liberi.
struct StudyPlanView: View {
    @Environment(AppModel.self) private var model
    /// iPad largo e iPhone in orizzontale: verifiche in arrivo e giorni liberi a sinistra, le sessioni a destra.
    @State private var isSplit = false

    var body: some View {
        let plan = model.studyPlan
        ZStack {
            if isSplit && !plan.tests.isEmpty {
                SplitPage(sideWidth: 360, mainMaxWidth: 760, refresh: { await model.refreshAll() }) {
                    VStack(alignment: .leading, spacing: 24) {
                        PlanTests(tests: plan.tests)
                        daysOff
                    }
                } main: {
                    VStack(alignment: .leading, spacing: 24) { days(plan) }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if plan.tests.isEmpty {
                            EmptyState("Nessuna verifica in arrivo", icon: "target",
                                       description: "Quando un docente ne segna una, BCW distribuisce lo studio nei giorni prima.")
                        } else {
                            days(plan)
                            PlanTests(tests: plan.tests)
                            daysOff
                        }
                    }
                    .pagePadding()
                    .padding(.bottom, 32)
                }
                .tracksPageScroll()
                .refreshable { await model.refreshAll() }
            }
        }
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .animation(Motion.spatial, value: plan.sessions)
        .themedBackground()
        .pageChrome("Piano di studio", style: .inline)
    }

    @ViewBuilder
    private func days(_ plan: StudyPlan) -> some View {
        ForEach(plan.heavy) { HeavyPeriodCard(period: $0) }
        if plan.isEmpty {
            EmptyState("Per ora niente da studiare", icon: "checkSeal",
                       description: "Il piano comincia circa una settimana prima di ogni verifica.")
        }
        ForEach(plan.days, id: \.self) { day in
            LeadingColumnLayout(spacing: 12) {
                DateBadge(day: day.date)
                VStack(alignment: .leading, spacing: 10) {
                    Text(day.date.relativeDayName)
                        .font(.m3(16, weight: 600))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    ListGroup {
                        ForEach(plan.sessions(on: day)) { StudySessionRow(session: $0) }
                    }
                }
            }
        }
    }

    private var daysOff: some View {
        let chosen = model.preferences.studyDaysOff
        return VStack(alignment: .leading, spacing: 0) {
            ListHeader("Giorni liberi")
            FlowLayout(spacing: 8) {
                ForEach(1...7, id: \.self) { weekday in
                    FilterChip(title: Weekday.shortName(weekday), isSelected: chosen.contains(weekday)) {
                        withAnimation(Motion.spatial) { model.preferences.toggleStudyDayOff(weekday) }
                    }
                }
            }
            ListFooter("Nei giorni scelti non si studia, se c'è un altro giorno. Ciò che non hai fatto si sposta da solo.")
        }
    }
}

/// Le verifiche in arrivo, ognuna con la sua pagina "Cosa studiare".
private struct PlanTests: View {
    @Environment(\.pageRouter) private var router
    let tests: [AgendaEvent]

    var body: some View {
        ListGroup("Verifiche in arrivo") {
            ForEach(tests) { test in
                Button { router?.open(.study(event: test.id)) } label: {
                    NavigationRow(SubjectNames.short(test.title), subtitle: test.day.relativeDayName, icon: "test",
                                  tint: Theme.subjectColor(test.subjectId))
                }
                .buttonStyle(.listRow)
            }
        }
    }
}

/// "Questa settimana hai 3 verifiche" o "2 verifiche nello stesso giorno".
private struct HeavyPeriodCard: View {
    let period: HeavyPeriod

    private var text: (title: String, details: String) {
        let count = period.tests.count
        if period.isOneDay {
            let names = DaySummary.joined(period.tests.map { SubjectNames.inSentence($0.title) })
            return ("\(count) verifiche nello stesso giorno", "\(period.from.date.relativeDayName): \(names).")
        }
        let days = period.tests.map { "\(SubjectNames.inSentence($0.title)) \($0.localDay.weekdayName)" }
        let when = switch period.from - LocalDay.today.startOfWeek {
        case 0: "Questa settimana"
        case 7: "La prossima settimana"
        default: SmartText.elided("La settimana del \(period.from.dayMonth)")
        }
        return ("\(when) hai \(count) verifiche", "\(DaySummary.joined(days).capitalizedFirst).")
    }

    var body: some View {
        let text = text
        HStack(spacing: 14) {
            Icon("alertTriangle")
            VStack(alignment: .leading, spacing: 2) {
                Text(text.title)
                    .font(.m3(16, weight: 600))
                Text(text.details)
                    .font(.m3(14))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Theme.onTertiaryContainer)
        .padding(16)
        .background(Theme.tertiaryContainer, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Una sessione di studio: il cerchio la segna come fatta, la riga apre "Cosa studiare".
struct StudySessionRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.pageRouter) private var router
    let session: StudySession

    var body: some View {
        let tint = Theme.subjectColor(session.test.subjectId)
        // Le sessioni dei prossimi giorni si spuntano quando arrivano: il piano può ancora cambiare.
        let canCheck = session.day <= .today
        Button { router?.open(.study(event: session.test.id)) } label: {
            HStack(spacing: 14) {
                Icon("schedule", size: 22)
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    // Al suo posto, sopra la riga, c'è la casella.
                    .opacity(canCheck ? 0 : 1)
                VStack(alignment: .leading, spacing: 0) {
                    Text(SubjectNames.short(session.test.title))
                        .font(.m3(16, weight: 550))
                        .foregroundStyle(session.isDone ? Theme.secondaryInk : Theme.ink)
                    Text(session.total > 1 ? "\(session.step.title) · \(session.number) di \(session.total)" : session.step.title)
                        .font(.m3(13))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Verifica")
                        .font(.m3(12))
                    Text(session.test.day.relativeShortDayName)
                        .font(.m3(13, weight: 600))
                }
                .foregroundStyle(Theme.secondaryInk)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.listRow)
        .overlay(alignment: .leading) {
            if canCheck { checkbox(tint).padding(.leading, 16) }
        }
        .sensoryFeedback(.success, trigger: session.isDone) { _, done in done }
    }

    private func checkbox(_ tint: Color) -> some View {
        Button {
            withAnimation(Motion.spatial) { model.preferences.toggleStudySession(session.test.id, on: session.day) }
        } label: {
            Icon(session.isDone ? "checkCircleFill" : "circle")
                .foregroundStyle(session.isDone ? Theme.good : tint)
        }
        .buttonStyle(CheckButtonStyle())
        .accessibilityLabel(session.isDone ? "Sessione fatta" : "Sessione da fare")
    }
}
