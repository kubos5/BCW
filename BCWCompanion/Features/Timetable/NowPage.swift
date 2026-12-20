import SwiftUI

/// Orario su BCW Companion: gli stessi dati dell'app per iPhone (`TimetableStore`), in sola lettura
/// (si possono solo segnare le verifiche).
enum WatchTimetable {
    /// Il giorno predefinito dell'orario: oggi finché c'è un evento non finito, poi il primo giorno con
    /// eventi (`TimetableDefaultDay`, la stessa regola dell'Orario, dei widget e del web).
    static func defaultDay(_ store: TimetableStore, now: Date = .now) -> Date {
        TimetableDefaultDay.day(now: now, nowMinute: TimeOfDay.nowMinutes(of: now)) { day in
            spans(store, day)
        }
    }

    static func spans(_ store: TimetableStore, _ day: Date) -> [TimetableDefaultDay.Span] {
        store.entries(weekday: day.timetableWeekday, includingDraft: false)
            .filter { !$0.isBreak }
            .map { TimetableDefaultDay.Span(start: $0.start, end: $0.end) }
    }

    /// Le fasi di una giornata, come nell'attività in diretta dell'iPhone (ore uguali di seguito unite,
    /// intervalli, attese tra le lezioni). `nil` senza lezioni.
    static func plan(for day: Date, model: AppModel) -> TimetableActivityPlan? {
        let content = TimetableDayContent(day: day, model: model)
        let start = BCWShared.calendar.startOfDay(for: day)
        let items = content.entries.map { entry in
            TimetableActivityPlan.Item(
                id: entry.id.uuidString, title: entry.displayTitle, room: entry.room, teacher: entry.teacher,
                start: BCWShared.date(start, minute: entry.start), end: BCWShared.date(start, minute: entry.end),
                tint: WidgetExporter.tint(TimetableTint.pair(entry, store: model.timetable)),
                isTest: content.badges[entry.id]?.isTest ?? false, isBreak: entry.isBreak)
        }
        return TimetableActivityPlan(day: start, items: items)
    }

    static func color(_ tint: WidgetSnapshot.Tint) -> Color { Color(hex: tint.dark) }

    static let breakColor = Color(hex: TimetableTint.breakTint.dark)
}

/// Prima pagina: la lezione in corso con l'anello di avanzamento (come la card "Adesso" e l'attività in
/// diretta), la pausa o la prossima lezione; a lezioni finite la prossima giornata.
struct NowPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Le fasi cominciano sempre all'inizio di un minuto: basta ricalcolarle ogni minuto. Anello e
        // tempo che manca si aggiornano da soli.
        TimelineView(.everyMinute) { context in
            let now = context.date
            let today = BCWShared.calendar.startOfDay(for: now)
            let plan = WatchTimetable.plan(for: today, model: model)
            Group {
                if let plan, now < plan.end {
                    let phase = plan.phases[plan.phaseIndex(at: now)]
                    PhaseView(phase: phase, lessonCount: plan.lessons.count, day: today)
                } else {
                    NextDayView(now: now)
                }
            }
        }
        .navigationTitle("Adesso")
    }
}

/// Lezione, pausa o attesa della prima lezione.
private struct PhaseView: View {
    let phase: TimetableActivityPhase
    let lessonCount: Int
    let day: Date
    @Environment(AppModel.self) private var model

    private var tint: Color {
        switch phase.kind {
        case .pause: WatchTimetable.breakColor
        default: phase.lesson.map { WatchTimetable.color($0.tint) } ?? Theme.primary
        }
    }

    private var label: String {
        switch phase.kind {
        case .before: "Inizia tra"
        // Sui 40 mm l'anello è più stretto: l'etichetta corta sta su una riga.
        case .lesson: WatchScreen.isSmall ? "Fine tra" : "Finisce tra"
        case .pause: WatchScreen.isSmall ? "Fine tra" : "Riprende tra"
        case .finished: ""
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ring
                header
                // Nelle pause la lezione in evidenza è quella che viene dopo.
                if let next = phase.kind == .pause ? phase.lesson : phase.next {
                    NextLessonCard(lesson: next, label: phase.kind == .pause ? "Dopo" : "Poi")
                }
            }
            .padding(.horizontal, 2)
        }
        .watchPageBackground(tint.opacity(0.9))
    }

    private var ring: some View {
        let start = phase.start
        let end = phase.countdownEnd
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let total = max(end.timeIntervalSince(start), 1)
            let progress = context.date.timeIntervalSince(start) / total
            ZStack {
                WatchRing(progress: progress, color: tint, track: tint.opacity(0.25), lineWidth: 8)
                VStack(spacing: 0) {
                    Text(label.uppercased())
                        .font(.m3(10, weight: 650))
                        .tracking(0.5)
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                    Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                        .font(.numeral(22))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
                .padding(.horizontal, WatchScreen.isSmall ? 11 : 14)
            }
            // Sui 40 mm, con l'anello intero, l'orario della lezione finiva sotto il bordo.
            .frame(width: WatchScreen.isSmall ? 88 : 108, height: WatchScreen.isSmall ? 88 : 108)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var header: some View {
        switch phase.kind {
        case .pause:
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    ShapeIcon(icon: "coffee", shape: .cookie6Sided, fill: tint, ink: .black, size: 24)
                    WordText(phase.title ?? "Pausa", size: 17, rounded: true)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                }
                Text("Fino alle \(WatchDates.time(phase.end))")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
        default:
            if let lesson = phase.lesson {
                lessonLink(lesson) {
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            ShapeBadge(text: lesson.title.initialLetter, shape: .cookie9Sided, fill: tint, size: 24)
                            WordText(lesson.title, size: 17, rounded: true)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                        }
                        PairText(first: "\(WatchDates.time(lesson.start))–\(WatchDates.time(lesson.end))",
                                 second: [lesson.room, lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · "),
                                 alignment: .center)
                            .font(.m3(12))
                            .foregroundStyle(Theme.secondaryInk)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        HStack(spacing: 4) {
                            if lesson.isTest {
                                WatchChip(text: "Verifica", icon: "test", fill: Theme.tertiaryContainer, ink: Theme.onTertiaryContainer)
                            }
                            WatchChip(text: phase.kind == .before ? "Prima lezione" : "\(phase.position) di \(lessonCount)")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func lessonLink(_ lesson: TimetableActivityLesson, @ViewBuilder label: () -> some View) -> some View {
        if let id = lesson.eventID.flatMap(UUID.init(uuidString:)), let entry = model.timetable.entry(id: id) {
            NavigationLink {
                WatchEntryDetail(entry: entry, day: day)
            } label: {
                label()
            }
            .buttonStyle(.watchRow)
        } else {
            label()
        }
    }
}

/// La lezione dopo quella in evidenza, in una pillola.
private struct NextLessonCard: View {
    let lesson: TimetableActivityLesson
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(WatchTimetable.color(lesson.tint))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(label) · \(WatchDates.time(lesson.start))")
                    .font(.m3(11, weight: 600))
                    .foregroundStyle(Theme.secondaryInk)
                Text(lesson.title)
                    .font(.m3(14, weight: 600))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                if !lesson.room.isEmpty {
                    Text(lesson.room)
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if lesson.isTest {
                Icon("test", size: 16).foregroundStyle(Theme.tertiary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .watchCard(padding: 10)
    }
}

/// Nessuna lezione in corso oggi: la prossima giornata con lezioni.
private struct NextDayView: View {
    let now: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        let store = model.timetable
        let day = WatchTimetable.defaultDay(store, now: now)
        let entries = store.entries(on: day).filter { !$0.isBreak }.sorted(by: TimetableStore.order)
        let blocks = TimetableLayout(entries: entries, splitAtBreaks: true).clusters.flatMap(\.blocks).map(\.block)
        ScrollView {
            VStack(spacing: 8) {
                if store.timetable.entries.isEmpty {
                    WatchEmptyState(icon: "timetable", title: "Nessun orario",
                                    message: "Crea l'orario in BCW sull'iPhone o sul web: qui compare da solo.")
                } else if entries.isEmpty || BCWShared.calendar.isDate(day, inSameDayAs: now) {
                    WatchEmptyState(icon: "beach", title: "Lezioni finite",
                                    message: "Nei prossimi 7 giorni non ci sono altre lezioni.", shape: .sunny)
                } else {
                    VStack(spacing: 2) {
                        Text(WatchDates.dayTitle(day, now: now))
                            .font(.watchTitle(22))
                            .foregroundStyle(Theme.ink)
                        Text(summary(entries, count: blocks.count))
                            .font(.m3(12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    .frame(maxWidth: .infinity)
                    WatchListGroup {
                        ForEach(Array(blocks.prefix(6))) { block in
                            let entry = block.entries[0]
                            NavigationLink {
                                WatchEntryDetail(entry: entry, day: day)
                            } label: {
                                WatchLessonRow(entry: entry, end: block.end, day: day)
                            }
                            .buttonStyle(.watchRow)
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .watchPageBackground()
    }

    private func summary(_ entries: [TimetableEntry], count: Int) -> String {
        guard let first = entries.first, let last = entries.max(by: { $0.end < $1.end }) else { return "" }
        return "\(count) \(count == 1 ? "lezione" : "lezioni") · \(TimeOfDay.string(first.start))–\(TimeOfDay.string(last.end))"
    }
}
