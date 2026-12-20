import SwiftUI

/// L'orario di un giorno, in sola lettura: lezioni (ore uguali di seguito in una riga sola), intervalli
/// e ore libere. Si cambia giorno con le frecce in basso.
struct TimetablePage: View {
    @Environment(AppModel.self) private var model
    /// `nil`: il giorno predefinito dell'orario.
    @State private var selectedDay: Date?
    @State private var forward = true

    var body: some View {
        let store = model.timetable
        let defaultDay = WatchTimetable.defaultDay(store)
        let day = selectedDay ?? defaultDay
        ScrollView {
            DayTimetable(day: day)
                .id(CVDate.dayKey(day))
                .transition(.sharedAxisX(forward: forward, distance: 24))
        }
        // Sui 40 mm il giorno sta nella barra: in grande spingeva la prima lezione sotto le frecce.
        .navigationTitle(WatchScreen.isSmall ? WatchDates.dayTitle(day) : "Orario")
        .watchPageBackground()
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    go(day.adding(days: -1), forward: false)
                } label: {
                    DayArrow(icon: "chevronLeft")
                }
                .tint(Theme.secondaryContainer)
                .accessibilityLabel("Giorno prima")
                if !day.isSameDay(as: defaultDay) {
                    Button {
                        go(defaultDay, forward: defaultDay > day)
                    } label: {
                        Text(WatchDates.dayTitle(defaultDay))
                            .font(.m3(13, weight: 600))
                            .foregroundStyle(Theme.onSecondaryContainer)
                            .lineLimit(1)
                    }
                    .tint(Theme.secondaryContainer)
                }
                Button {
                    go(day.adding(days: 1), forward: true)
                } label: {
                    DayArrow(icon: "chevronRight")
                }
                .tint(Theme.secondaryContainer)
                .accessibilityLabel("Giorno dopo")
            }
        }
    }

    private func go(_ day: Date, forward: Bool) {
        self.forward = forward
        Haptics.selection()
        withAnimation(Motion.spatial) {
            selectedDay = day.startOfDay
        }
    }
}

/// Freccia di un pulsante in basso. watchOS riempie i pulsanti della barra con la tinta: con il primario
/// dell'app la freccia, dello stesso colore, non si vedeva.
private struct DayArrow: View {
    let icon: String

    var body: some View {
        Icon(icon, size: 20)
            .foregroundStyle(Theme.onSecondaryContainer)
    }
}

/// Contenuto di un giorno dell'orario.
private struct DayTimetable: View {
    let day: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        let content = TimetableDayContent(day: day, model: model)
        let showsTests = model.preferences.timetableShowsTests
        let status = model.calendarStatus(on: day)
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                if !WatchScreen.isSmall {
                    Text(WatchDates.dayTitle(day))
                        .font(.watchTitle(22))
                        .foregroundStyle(Theme.ink)
                }
                Text(subtitle(content, holiday: status?.isHoliday == true))
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .frame(maxWidth: .infinity)

            if content.entries.isEmpty {
                WatchEmptyState(icon: status?.isHoliday == true ? "beach" : "timetable",
                                title: model.timetable.timetable.entries.isEmpty ? "Nessun orario" : "Nessuna lezione",
                                message: model.timetable.timetable.entries.isEmpty
                                    ? "Crea l'orario in BCW sull'iPhone o sul web: qui compare da solo." : nil,
                                shape: .sunny)
            } else {
                VStack(spacing: 6) {
                    ForEach(content.layout.listItems) { item in
                        switch item {
                        case let .cluster(cluster):
                            WatchListGroup {
                                ForEach(cluster.blocks) { placed in
                                    let entry = placed.block.entries[0]
                                    NavigationLink {
                                        WatchEntryDetail(entry: entry, day: day)
                                    } label: {
                                        WatchLessonRow(entry: entry, end: placed.block.end, day: day,
                                                       showsTest: showsTest(placed.block, content: content, showsTests: showsTests))
                                    }
                                    .buttonStyle(.watchRow)
                                }
                            }
                        case let .pause(entry):
                            NavigationLink {
                                WatchEntryDetail(entry: entry, day: day)
                            } label: {
                                WatchBreakRow(title: entry.displayTitle, start: entry.start, end: entry.end)
                            }
                            .buttonStyle(.watchRow)
                        case let .gap(start, end):
                            WatchBreakRow(title: "Libero", start: start, end: end, isFree: true)
                        }
                    }
                }
            }

            if showsTests, !content.unmatchedTests.isEmpty {
                WatchEyebrow("Verifiche senza lezione")
                    .padding(.top, 4)
                WatchListGroup {
                    ForEach(content.unmatchedTests) { test in
                        WatchRow { RegisterTestLabel(test: test) }
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private func subtitle(_ content: TimetableDayContent, holiday: Bool) -> String {
        if holiday { return "Vacanza" }
        guard let span = content.layout.span, content.lessonCount > 0 else { return WatchDates.dayMonth(day) }
        let count = content.lessonCount
        return "\(count) \(count == 1 ? "lezione" : "lezioni") · \(TimeOfDay.string(span.start))–\(TimeOfDay.string(span.end))"
    }

    /// Le verifiche segnate a mano si vedono sempre, quelle di Classeviva con "Mostra le verifiche".
    private func showsTest(_ block: TimetableLayout.Block, content: TimetableDayContent, showsTests: Bool) -> Bool {
        block.entries.contains { entry in
            guard let badges = content.badges[entry.id], badges.isTest else { return false }
            return showsTests || !badges.isRegisterTest
        }
    }
}

/// Riga di una lezione (o di più ore uguali di seguito): orario, colore, materia, aula.
struct WatchLessonRow: View {
    let entry: TimetableEntry
    /// Fine dell'ultima ora del gruppo.
    let end: Int
    let day: Date
    var showsTest = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let tint = Theme.timetableColor(entry, store: model.timetable)
        let now = Date()
        let minute = TimeOfDay.nowMinutes(of: now)
        let isNow = day.isSameDay(as: now) && entry.start <= minute && minute < end
        WatchRow {
            HStack(spacing: 8) {
                Capsule()
                    .fill(tint)
                    .frame(width: 4)
                VStack(alignment: .leading, spacing: 1) {
                    let time = Text("\(TimeOfDay.string(entry.start))–\(TimeOfDay.string(end))")
                        .font(.m3(11, weight: 600))
                        .foregroundStyle(isNow ? tint : Theme.secondaryInk)
                        .lineLimit(1)
                    if isNow {
                        // Accanto all'orario se ci sta (non con l'icona della verifica), altrimenti sopra.
                        let chip = WatchChip(text: "In corso", fill: tint, ink: .black)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 4) { time; chip }
                            VStack(alignment: .leading, spacing: 2) { chip; time }
                        }
                    } else {
                        time
                    }
                    WordText(entry.displayTitle, size: 15)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                    let details = [entry.room, entry.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !details.isEmpty {
                        Text(details)
                            .font(.m3(11))
                            .foregroundStyle(Theme.secondaryInk)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if showsTest {
                    ShapeIcon(icon: "test", shape: .cookie6Sided, fill: Theme.tertiaryContainer,
                              ink: Theme.onTertiaryContainer, size: 24)
                        .accessibilityLabel("Verifica")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Intervallo dell'orario o ora libera: una pillola sottile, come nella vista Lista.
struct WatchBreakRow: View {
    let title: String
    let start: Int
    let end: Int
    var isFree = false

    var body: some View {
        HStack(spacing: 6) {
            Icon(isFree ? "schedule" : "coffee", size: 14)
            Text(isFree ? "\(title) · \(TimeOfDay.duration(end - start))" : title)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("\(TimeOfDay.string(start))–\(TimeOfDay.string(end))")
                .monospacedDigit()
        }
        .font(.m3(12, weight: 550))
        .foregroundStyle(Theme.secondaryInk)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.surfaceContainer.opacity(0.6), in: .capsule)
    }
}

/// Verifica segnata da un docente su Classeviva.
struct RegisterTestLabel: View {
    let test: AgendaEvent

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Icon("test", size: 16)
                .foregroundStyle(Theme.tertiary)
            VStack(alignment: .leading, spacing: 2) {
                Text(test.title)
                    .font(.m3(13, weight: 600))
                    .foregroundStyle(Theme.ink)
                if !test.notes.isEmpty, test.notes != test.title {
                    Text(test.notes)
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                }
                if !test.authorName.isEmpty {
                    Text(test.authorName.nameCased)
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
        }
    }
}

/// Dettaglio di un evento dell'orario: dati, note e verifiche. Sull'orologio non si modifica nulla,
/// tranne le verifiche segnate a mano (come dal dettaglio dell'iPhone).
struct WatchEntryDetail: View {
    let entry: TimetableEntry
    let day: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        let store = model.timetable
        // L'evento aggiornato (le verifiche settimanali cambiano l'evento).
        let current = store.entry(id: entry.id) ?? entry
        let content = TimetableDayContent(day: day, model: model)
        let tint = current.isBreak ? WatchTimetable.breakColor : Theme.timetableColor(current, store: store)
        let info = store.occurrence(current.id, on: day)
        ScrollView {
            VStack(spacing: 8) {
                header(current, tint: tint)

                let notes = [info.note, current.note].filter { !$0.isEmpty }
                if !notes.isEmpty {
                    WatchEyebrow("Note")
                    WatchListGroup {
                        ForEach(notes, id: \.self) { note in
                            WatchRow {
                                Text(note)
                                    .font(.m3(13))
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                    }
                }

                if !current.isBreak {
                    let registerTests = content.registerTests[current.id] ?? []
                    WatchEyebrow("Verifiche")
                        .padding(.top, 2)
                    WatchListGroup {
                        ForEach(registerTests) { test in
                            WatchRow { RegisterTestLabel(test: test) }
                        }
                        WatchRow {
                            Toggle(isOn: Binding(get: { store.isManualTest(current, on: day) },
                                                 set: { store.setTest($0, for: current, scope: .day(day)); Haptics.selection() })) {
                                Text("Verifica \(dayPhrase)")
                                    .font(.m3(13, weight: 550))
                                    .foregroundStyle(Theme.ink)
                            }
                            .tint(Theme.primary)
                        }
                        WatchRow {
                            Toggle(isOn: Binding(get: { current.isWeeklyTest },
                                                 set: { store.setTest($0, for: current, scope: .everyWeek); Haptics.selection() })) {
                                Text("Verifica ogni \(Weekday.name(current.weekday).lowercased())")
                                    .font(.m3(13, weight: 550))
                                    .foregroundStyle(Theme.ink)
                            }
                            .tint(Theme.primary)
                        }
                    }
                    Text(registerTests.isEmpty
                         ? "Le verifiche segnate dai docenti su Classeviva compaiono da sole; qui puoi segnarne altre."
                         : "Le verifiche dei docenti arrivano da Classeviva.")
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                        .padding(.horizontal, 6)
                }

                let files = current.attachments.count + info.attachments.count
                if files > 0 {
                    WatchLabel("\(files) file in BCW sull'iPhone", icon: "paperclip")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(current.isBreak ? "Intervallo" : "Lezione")
        .watchBackground(tint.opacity(0.9))
    }

    private var dayPhrase: String {
        if day.isToday { return "oggi" }
        if day.isTomorrow { return "domani" }
        return "il \(day.it("dMMMM"))"
    }

    private func header(_ entry: TimetableEntry, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if entry.isBreak {
                    ShapeIcon(icon: "coffee", shape: .cookie6Sided, fill: tint, ink: .black, size: 30)
                } else {
                    ShapeBadge(text: entry.displayTitle.initialLetter, fill: tint, size: 30)
                }
                WordText(entry.displayTitle, size: 17, rounded: true)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
            }
            PairText(first: day.longDay, second: entry.timeRange)
                .font(.m3(12, weight: 550))
                .foregroundStyle(Theme.ink)
            if !entry.room.isEmpty {
                WatchLabel(entry.room, icon: "doorOpen")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            if !entry.teacher.isEmpty {
                WatchLabel(entry.teacher, icon: "person")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
        .watchCard(tint.opacity(0.22))
    }
}
