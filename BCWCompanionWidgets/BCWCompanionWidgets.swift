import SwiftUI
import WidgetKit

// Complicazioni di BCW Companion: lezione in corso con l'anello, prossima verifica, media e avanzamento
// dell'anno scolastico. Leggono l'istantanea che BCW Companion scrive nel suo App Group (`WidgetExporter`,
// lo stesso dei widget dell'iPhone) e usano lo stile dei widget (`WidgetPalette`, Google Sans Flex dal
// bundle dell'app dell'orologio).

@main
struct BCWCompanionWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CompanionNowWidget()
        CompanionNextTestWidget()
        CompanionAverageWidget()
        CompanionYearWidget()
    }
}

// MARK: - Linea temporale

nonisolated struct CompanionEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    var relevance: TimelineEntryRelevance?
}

nonisolated enum CompanionKind: String {
    case now, nextTest, average, year

    var identifier: String { "com.bcw-classeviva.companion.\(rawValue)" }
}

nonisolated struct CompanionProvider: TimelineProvider {
    let kind: CompanionKind

    func placeholder(in context: Context) -> CompanionEntry {
        CompanionEntry(date: .now, snapshot: CompanionSample.snapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompanionEntry) -> Void) {
        let stored = WidgetSnapshot.load()
        let snapshot = context.isPreview && (stored == nil || stored?.signedIn == false) ? CompanionSample.snapshot
            : (stored ?? .missing())
        completion(CompanionEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompanionEntry>) -> Void) {
        let now = Date()
        let calendar = BCWShared.calendar
        let snapshot: WidgetSnapshot
        switch WidgetSnapshot.read() {
        case .found(let found): snapshot = found
        case .missing: snapshot = .missing()
        case .unreadable:
            // Prima del primo sblocco: si riprova tra poco.
            completion(Timeline(entries: [CompanionEntry(date: now, snapshot: .missing())],
                                policy: .after(now.addingTimeInterval(5 * 60))))
            return
        }
        let today = calendar.startOfDay(for: now)
        let midnight = calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)
        var dates: Set<Date> = [now, midnight]
        if kind == .now {
            // Ogni inizio di fase di oggi e domani (come l'attività in diretta dell'iPhone).
            for offset in 0...1 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                      let plan = TimetableActivityPlan(snapshot: snapshot, day: day) else { continue }
                for phase in plan.phases where phase.start > now { dates.insert(phase.start) }
                dates.insert(plan.autoStart)
            }
            if let after = calendar.date(byAdding: .day, value: 2, to: today) { dates.insert(after) }
        }
        let entries = dates.filter { $0 >= now }.sorted().map { date in
            CompanionEntry(date: date, snapshot: snapshot, relevance: relevance(kind, snapshot: snapshot, at: date))
        }
        completion(Timeline(entries: entries, policy: kind == .now ? .atEnd : .after(midnight)))
    }

    /// Nella raccolta intelligente la lezione in corso conta di più durante le lezioni.
    private func relevance(_ kind: CompanionKind, snapshot: WidgetSnapshot, at date: Date) -> TimelineEntryRelevance? {
        guard kind == .now, let plan = TimetableActivityPlan(snapshot: snapshot, day: date),
              date >= plan.autoStart, date < plan.end else { return nil }
        let phase = plan.phases[plan.phaseIndex(at: date)]
        return TimelineEntryRelevance(score: phase.kind == .lesson ? 80 : 60,
                                      duration: max(phase.end.timeIntervalSince(date), 60))
    }
}

// MARK: - Widget

struct CompanionNowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CompanionKind.now.identifier, provider: CompanionProvider(kind: .now)) { entry in
            CompanionWidgetView(entry: entry, link: .timetable(nil)) { NowComplication(entry: entry) }
        }
        .configurationDisplayName("Lezione in corso")
        .description("La lezione di adesso con l'anello di avanzamento, o la prossima.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct CompanionNextTestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CompanionKind.nextTest.identifier, provider: CompanionProvider(kind: .nextTest)) { entry in
            CompanionWidgetView(entry: entry, link: .dashboard(nil)) { NextTestComplication(entry: entry) }
        }
        .configurationDisplayName("Prossima verifica")
        .description("Quando e di che materia è la prossima verifica.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct CompanionAverageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CompanionKind.average.identifier, provider: CompanionProvider(kind: .average)) { entry in
            CompanionWidgetView(entry: entry, link: .grades) { AverageComplication(entry: entry) }
        }
        .configurationDisplayName("Media")
        .description("La media generale e quella del periodo.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct CompanionYearWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CompanionKind.year.identifier, provider: CompanionProvider(kind: .year)) { entry in
            CompanionWidgetView(entry: entry) { YearComplication(entry: entry) }
        }
        .configurationDisplayName("Anno scolastico")
        .description("Quanta parte dell'anno scolastico è passata.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

// MARK: - Contenitore comune

/// Sfondo nella raccolta intelligente (la sfumatura dell'app) e stati senza dati: nessun accesso, BCW+
/// da sbloccare, dati non condivisi.
struct CompanionWidgetView<Content: View>: View {
    let entry: CompanionEntry
    /// La pagina da aprire al tocco (`onOpenURL` dell'app); senza dati si apre solo l'app.
    var link: DeepLink = .app
    @ViewBuilder var content: Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let snapshot = entry.snapshot
        let palette = WidgetPalette(theme: snapshot.theme, colorScheme: .dark, look: .fullColor)
        Group {
            if snapshot.isLocked {
                CompanionMessage(icon: "lock", title: "BCW+", message: "Sblocca BCW+ sull'iPhone")
            } else if !snapshot.signedIn {
                CompanionMessage(icon: "person", title: "BCW", message: snapshot.isStorageUnavailable
                                 ? "Complicazioni non disponibili" : "Apri BCW Companion per accedere")
            } else {
                content
            }
        }
        .widgetURL((snapshot.isLocked || !snapshot.signedIn ? DeepLink.app : link).url)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [.black, palette.role("primary-container").opacity(0.55)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Stato senza dati: un'icona nella forma (circolare) o un testo breve.
private struct CompanionMessage: View {
    let icon: String
    let title: String
    let message: String
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(message)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(WidgetFonts.font(size: 15, weight: 650, rond: 100)).widgetAccentable()
                Text(message).font(WidgetFonts.font(size: 13, weight: 450, rond: 30)).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            ZStack {
                AccessoryWidgetBackground()
                WidgetIcon(icon, size: 20).widgetAccentable()
            }
            .widgetLabel(message)
        }
    }
}

// MARK: - Lezione in corso

private struct NowComplication: View {
    let entry: CompanionEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(theme: entry.snapshot.theme, colorScheme: .dark, look: WidgetLook(renderingMode))
        let today = BCWShared.calendar.startOfDay(for: entry.date)
        if let plan = TimetableActivityPlan(snapshot: entry.snapshot, day: today), entry.date < plan.end {
            let phase = plan.phases[plan.phaseIndex(at: entry.date)]
            phaseView(phase, lessonCount: plan.lessons.count, palette: palette)
        } else {
            nextDay(palette: palette)
        }
    }

    private func title(_ phase: TimetableActivityPhase) -> String {
        phase.kind == .pause ? (phase.title ?? "Pausa") : (phase.lesson?.title ?? "Lezione")
    }

    private func tint(_ phase: TimetableActivityPhase, palette: WidgetPalette) -> Color {
        if phase.kind == .pause { return palette.tint(WidgetSnapshot.Tint(light: TimetableTint.breakTint.light, dark: TimetableTint.breakTint.dark)) }
        return phase.lesson.map { palette.tint($0.tint) } ?? palette.primary
    }

    @ViewBuilder
    private func phaseView(_ phase: TimetableActivityPhase, lessonCount: Int, palette: WidgetPalette) -> some View {
        let interval = phase.start...max(phase.countdownEnd, phase.start.addingTimeInterval(1))
        let color = tint(phase, palette: palette)
        let label = switch phase.kind {
        case .before: "Inizia tra"
        case .lesson: "Finisce tra"
        case .pause: "Riprende tra"
        case .finished: ""
        }
        switch family {
        case .accessoryInline:
            if phase.kind == .lesson {
                Text("\(title(phase)) · fino alle \(WidgetDates.time(phase.end))")
            } else {
                Text("\(WidgetDates.time(phase.countdownEnd)) \(phase.kind == .pause ? (phase.lesson?.title ?? title(phase)) : title(phase))")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(label.uppercased())
                        .font(palette.font(11, weight: 700))
                        .foregroundStyle(color)
                        .widgetAccentable()
                    Text(timerInterval: Date.now...max(phase.countdownEnd, .now), countsDown: true)
                        .font(palette.timer(12))
                        .foregroundStyle(color)
                        .widgetAccentable()
                }
                Text(title(phase))
                    .font(palette.font(16, weight: 650, rounded: true))
                    .lineLimit(1)
                Text(details(phase, lessonCount: lessonCount))
                    .font(palette.font(12))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                ProgressView(timerInterval: interval, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.linear)
                    .tint(color)
                    .widgetAccentable()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryCorner:
            Text(String(title(phase).prefix(3)).uppercased())
                .font(.companionCorner)
                .widgetCurvesContent()
                .widgetAccentable()
                .widgetLabel {
                    ProgressView(timerInterval: interval, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(color)
                }
        default:
            ProgressView(timerInterval: interval, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                Text(String(title(phase).prefix(1)).uppercased())
                    .font(palette.font(18, weight: 700, rounded: true))
            }
            .progressViewStyle(.circular)
            .tint(color)
            .widgetAccentable()
            .widgetLabel(phase.kind == .lesson ? "\(title(phase)) fino alle \(WidgetDates.time(phase.end))"
                         : "\(WidgetDates.time(phase.countdownEnd)) \(phase.lesson?.title ?? title(phase))")
        }
    }

    private func details(_ phase: TimetableActivityPhase, lessonCount: Int) -> String {
        switch phase.kind {
        case .pause:
            return phase.lesson.map { "Poi \($0.title)" } ?? "Fino alle \(WidgetDates.time(phase.end))"
        default:
            guard let lesson = phase.lesson else { return "" }
            var parts = ["\(WidgetDates.time(lesson.start))–\(WidgetDates.time(lesson.end))"]
            if !lesson.room.isEmpty { parts.append(lesson.room) }
            if phase.kind == .lesson { parts.append("\(phase.position) di \(lessonCount)") }
            return parts.joined(separator: " · ")
        }
    }

    /// Nessuna lezione oggi (o finite): la prossima giornata.
    @ViewBuilder
    private func nextDay(palette: WidgetPalette) -> some View {
        let snapshot = entry.snapshot
        let day = snapshot.defaultTimetableDay(at: entry.date)
        let lessons = snapshot.events(on: day).filter { !$0.isBreak }.sorted { $0.start < $1.start }
        let isToday = BCWShared.calendar.isDate(day, inSameDayAs: entry.date)
        let name = isToday ? "Lezioni finite" : WidgetDates.relativeName(day, now: entry.date)
        switch family {
        case .accessoryInline:
            if let first = lessons.first, !isToday {
                Text("\(name) · \(TimeOfDay.string(first.start)) \(first.title)")
            } else {
                Text(snapshot.hasTimetable ? "Lezioni finite" : "Nessun orario")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(name.uppercased())
                    .font(palette.font(11, weight: 700))
                    .foregroundStyle(palette.primary)
                    .widgetAccentable()
                if let first = lessons.first, !isToday {
                    Text(first.title)
                        .font(palette.font(16, weight: 650, rounded: true))
                        .lineLimit(1)
                    Text("Dalle \(TimeOfDay.string(first.start)) · \(lessons.count) \(lessons.count == 1 ? "ora" : "ore")")
                        .font(palette.font(12))
                        .foregroundStyle(palette.secondaryInk)
                } else {
                    Text(snapshot.hasTimetable ? "Niente nei prossimi giorni" : "Crea l'orario sull'iPhone")
                        .font(palette.font(14, weight: 550))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryCorner:
            WidgetIcon("timetable", size: 20)
                .widgetAccentable()
                // Testi brevi: sull'arco del 40 mm entrano circa 12 caratteri
                .widgetLabel(lessons.first.map { "\(TimeOfDay.string($0.start)) \($0.title)" } ?? "0 lezioni")
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    WidgetIcon(isToday || lessons.isEmpty ? "beach" : "timetable", size: 16)
                        .widgetAccentable()
                    if let first = lessons.first, !isToday {
                        Text(TimeOfDay.string(first.start))
                            .font(palette.numeral(12, weight: 650))
                    }
                }
            }
            .widgetLabel(lessons.first.map { isToday ? "Lezioni finite" : "\(name) \($0.title)" } ?? "Nessuna lezione")
        }
    }
}

// MARK: - Prossima verifica

private extension Font {
    /// Testo curvo degli angoli, con il carattere di sistema: con `widgetCurvesContent()` e Google Sans Flex
    /// l'archivio delle 19 voci di "Lezione in corso" pesava 27,6 MB (0,2 così): watchOS lo rifiuta
    /// ("too large timeline archive") e nell'angolo resta il segnaposto.
    static let companionCorner = Font.system(size: 20, weight: .bold, design: .rounded)
}

private struct NextTestComplication: View {
    let entry: CompanionEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(theme: entry.snapshot.theme, colorScheme: .dark, look: WidgetLook(renderingMode))
        let today = BCWShared.calendar.startOfDay(for: entry.date)
        let test = entry.snapshot.agenda.first { $0.kind == .test && $0.begin >= today }
        if let test {
            let day = BCWShared.calendar.startOfDay(for: test.begin)
            // Con il numero: l'agenda copre 14 giorni e "Martedì" potrebbe essere quello della settimana dopo
            let when = WidgetDates.relativeShort(day, now: entry.date)
            switch family {
            case .accessoryInline:
                Text("Verifica \(when.lowercased()) · \(test.title)")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("VERIFICA · \(when.uppercased())")
                        .font(palette.font(11, weight: 700))
                        .foregroundStyle(palette.role("tertiary"))
                        .widgetAccentable()
                        .lineLimit(1)
                    Text(test.title)
                        .font(palette.font(16, weight: 650, rounded: true))
                        .lineLimit(1)
                    Text(test.text.isEmpty ? (test.isFullDay ? WidgetDates.dayMonth(day) : WidgetDates.time(test.begin)) : test.text)
                        .font(palette.font(12))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryCorner:
                WidgetIcon("test", size: 20)
                    .widgetAccentable()
                    .widgetLabel("\(when) · \(test.title)")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: -1) {
                        Text("\(BCWShared.calendar.component(.day, from: day))")
                            .font(palette.numeral(18, weight: 700, rounded: true))
                            .widgetAccentable()
                        Text(WidgetDates.monthShort(day).uppercased())
                            .font(palette.font(10, weight: 700))
                    }
                }
                .widgetLabel(test.title)
            }
        } else {
            switch family {
            case .accessoryInline:
                Text("Nessuna verifica")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("VERIFICHE")
                        .font(palette.font(11, weight: 700))
                        .foregroundStyle(palette.role("tertiary"))
                        .widgetAccentable()
                    Text("Nessuna in programma")
                        .font(palette.font(15, weight: 600, rounded: true))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    WidgetIcon("checkCircle", size: 20).widgetAccentable()
                }
                // Sull'arco degli angoli del 40 mm "Nessuna verifica" veniva tagliata
                .widgetLabel(family == .accessoryCorner ? "0 verifiche" : "Nessuna verifica")
            }
        }
    }
}

// MARK: - Media

private struct AverageComplication: View {
    let entry: CompanionEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(theme: entry.snapshot.theme, colorScheme: .dark, look: WidgetLook(renderingMode))
        let grades = entry.snapshot.grades
        let average = grades?.average
        let text = WidgetGradeFormat.average(average)
        let tone = palette.tone(average)
        switch family {
        case .accessoryInline:
            Text("Media \(text)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("MEDIA GENERALE")
                    .font(palette.font(11, weight: 700))
                    .foregroundStyle(palette.secondaryInk)
                Text(text)
                    .font(palette.numeral(24, weight: 700, rounded: true))
                    .foregroundStyle(tone)
                    .widgetAccentable()
                if let current = grades?.current {
                    Text("\(current.name) \(WidgetGradeFormat.average(current.average))")
                        .font(palette.font(12))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryCorner:
            Text(WidgetGradeFormat.average(average, digits: 1))
                .font(.companionCorner)
                .foregroundStyle(tone)
                .widgetCurvesContent()
                .widgetAccentable()
                .widgetLabel {
                    Gauge(value: min(max(average ?? 0, 0), 10), in: 0...10) { Text("Media") }
                        .tint(tone)
                }
        default:
            Gauge(value: min(max(average ?? 0, 0), 10), in: 0...10) {
                Text("Media")
            } currentValueLabel: {
                Text(WidgetGradeFormat.average(average, digits: 1))
                    .font(palette.numeral(16, weight: 700, rounded: true))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tone)
            .widgetAccentable()
            .widgetLabel(grades?.current.map { "\($0.name) \(WidgetGradeFormat.average($0.average))" } ?? "Media generale")
        }
    }
}

// MARK: - Anno scolastico

private struct YearComplication: View {
    let entry: CompanionEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(theme: entry.snapshot.theme, colorScheme: .dark, look: WidgetLook(renderingMode))
        if let year = entry.snapshot.schoolYear, !year.days.isEmpty {
            let progress = year.progress(on: entry.date)
            let share = Double(progress.done) / Double(max(progress.total, 1))
            let percent = "\(Int((share * 100).rounded()))%"
            switch family {
            case .accessoryInline:
                Text("Anno scolastico \(percent)")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("ANNO SCOLASTICO")
                        .font(palette.font(11, weight: 700))
                        .foregroundStyle(palette.secondaryInk)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(percent)
                            .font(palette.numeral(22, weight: 700, rounded: true))
                            .foregroundStyle(palette.primary)
                            .widgetAccentable()
                        Text("\(progress.total - progress.done) giorni al termine")
                            .font(palette.font(12))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }
                    Gauge(value: share) { EmptyView() }
                        .gaugeStyle(.accessoryLinearCapacity)
                        .tint(palette.primary)
                        .widgetAccentable()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryCorner:
                Text(percent)
                    .font(.companionCorner)
                    .widgetCurvesContent()
                    .widgetAccentable()
                    .widgetLabel {
                        Gauge(value: share) { Text("Anno") }
                            .tint(palette.primary)
                    }
            default:
                Gauge(value: share) {
                    Text("Anno")
                } currentValueLabel: {
                    Text(percent)
                        .font(palette.numeral(13, weight: 700, rounded: true))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(palette.primary)
                .widgetAccentable()
                .widgetLabel("\(progress.total - progress.done) giorni al termine")
            }
        } else {
            switch family {
            case .accessoryInline:
                Text("Calendario non disponibile")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("ANNO SCOLASTICO")
                        .font(palette.font(11, weight: 700))
                        .foregroundStyle(palette.secondaryInk)
                    Text("Calendario non ancora pubblicato")
                        .font(palette.font(13, weight: 550))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    WidgetIcon("calendarMonth", size: 20).widgetAccentable()
                }
            }
        }
    }
}

// MARK: - Esempio

/// Dati d'esempio per l'anteprima nella galleria delle complicazioni.
nonisolated enum CompanionSample {
    static var snapshot: WidgetSnapshot {
        let calendar = BCWShared.calendar
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let minute = BCWShared.minutes(of: now)
        let start = max(8 * 60, minute - 20)
        func tint(_ index: Int) -> WidgetSnapshot.Tint {
            let pair = TimetableTint.subject(index: index)
            return WidgetSnapshot.Tint(light: pair.light, dark: pair.dark)
        }
        var snapshot = WidgetSnapshot()
        snapshot.signedIn = true
        snapshot.hasTimetable = true
        snapshot.days = [WidgetSnapshot.Day(key: BCWShared.dayKey(today), events: [
            WidgetSnapshot.Event(id: "a", title: "Matematica", room: "Aula 12", start: start, end: start + 60, tint: tint(5)),
            WidgetSnapshot.Event(id: "b", title: "Italiano", room: "Aula 12", start: start + 60, end: start + 120, tint: tint(0)),
        ])]
        if let test = calendar.date(byAdding: .day, value: 2, to: today) {
            snapshot.agenda = [WidgetSnapshot.AgendaItem(id: 1, kind: .test, begin: test, end: test, isFullDay: true,
                                                         title: "Fisica", text: "Moto rettilineo", tint: tint(9))]
        }
        snapshot.grades = WidgetSnapshot.Grades(average: 7.42,
                                                current: .init(position: 2, name: "Pentamestre", average: 7.6))
        snapshot.schoolYear = WidgetSnapshot.SchoolYear(days: (0..<200).compactMap { offset in
            calendar.date(byAdding: .day, value: offset - 120, to: today).map(BCWShared.dayKey)
        })
        return snapshot
    }
}
