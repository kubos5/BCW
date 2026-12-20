import SwiftUI

/// L'orario di un giorno, in sola lettura: solo le lezioni (ore uguali di seguito in una riga sola), con un
/// piccolo stacco dove c'è un intervallo. Si cambia giorno con le frecce in basso o toccando il nome del giorno,
/// che apre il calendario (`WatchDayPicker`).
struct TimetablePage: View {
    @Environment(AppModel.self) private var model
    /// `nil`: il giorno predefinito dell'orario.
    @State private var selectedDay: Date?
    @State private var forward = true
    @State private var pickingDay = false

    var body: some View {
        let store = model.timetable
        let defaultDay = WatchTimetable.defaultDay(store)
        let day = selectedDay ?? defaultDay
        ScrollView {
            DayTimetable(day: day) { pickingDay = true }
                .id(CVDate.dayKey(day))
                .transition(.sharedAxisX(forward: forward, distance: 24))
        }
        // Sui 40 mm il nome del giorno è un pulsante accanto all'ora (il titolo della barra non si può toccare) e la
        // barra non ha titolo: così non c'è la sua riga e la prima lezione si vede tutta. Con il titolo e il nome
        // sotto, la lezione finiva dietro le frecce.
        .navigationTitle(WatchScreen.isSmall ? "" : "Orario")
        .watchPageBackground()
        .sheet(isPresented: $pickingDay) {
            NavigationStack {
                WatchDayPicker(selection: day) { picked in
                    guard !picked.isSameDay(as: day) else { return }
                    go(picked, forward: picked > day)
                }
            }
        }
        .toolbar {
            if WatchScreen.isSmall {
                ToolbarItem(placement: .topBarLeading) {
                    Button { pickingDay = true } label: {
                        HStack(spacing: 4) {
                            Text(WatchDates.shortDayTitle(day))
                                .font(.m3(14, weight: 600))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Icon("calendarMonth", size: 14)
                        }
                        .foregroundStyle(Theme.onSecondaryContainer)
                    }
                    .tint(Theme.secondaryContainer)
                    .accessibilityLabel("\(WatchDates.dayTitle(day)), scegli il giorno")
                }
            }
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
    /// Apre il calendario (tocco sul nome del giorno).
    let pickDay: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let content = TimetableDayContent(day: day, model: model)
        let showsTests = model.preferences.timetableShowsTests
        let status = model.calendarStatus(on: day)
        // Gli intervalli separano anche le ore uguali di seguito, come nella vista Lista dell'iPhone.
        let layout = TimetableLayout(entries: content.entries, splitAtBreaks: true)
        let groups = Self.groups(layout)
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                // Sui 40 mm il nome sta nella barra in alto (vedi `TimetablePage`).
                if !WatchScreen.isSmall {
                    Button(action: pickDay) {
                        HStack(spacing: 5) {
                            Text(WatchDates.dayTitle(day))
                                .font(.watchTitle(22))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Icon("calendarMonth", size: 17)
                                .foregroundStyle(Theme.primary)
                        }
                        .padding(.horizontal, 8)
                        .frame(minHeight: 30)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.watchRow)
                    .accessibilityLabel("\(WatchDates.dayTitle(day)), scegli il giorno")
                }
                Text(subtitle(layout, count: content.lessonCount, holiday: status?.isHoliday == true))
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .frame(maxWidth: .infinity)

            if groups.isEmpty {
                WatchEmptyState(icon: status?.isHoliday == true ? "beach" : "timetable",
                                title: model.timetable.timetable.entries.isEmpty ? "Nessun orario" : "Nessuna lezione",
                                message: model.timetable.timetable.entries.isEmpty
                                    ? "Crea l'orario in BCW sull'iPhone o sul web: qui compare da solo." : nil,
                                shape: .sunny)
            } else {
                VStack(spacing: Self.breakGap) {
                    ForEach(Array(groups.enumerated()), id: \.element.first?.id) { index, group in
                        WatchListGroup(top: index == 0 ? nil : Theme.radii.m,
                                       bottom: index == groups.count - 1 ? nil : Theme.radii.m) {
                            ForEach(group) { block in
                                let entry = block.entries[0]
                                NavigationLink {
                                    WatchEntryDetail(entry: entry, day: day)
                                } label: {
                                    WatchLessonRow(entry: entry, end: block.end, day: day,
                                                   showsTest: showsTest(block, content: content, showsTests: showsTests))
                                }
                                .buttonStyle(.watchRow)
                            }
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

    /// Stacco tra le lezioni dove c'è un intervallo (2 punti tra le altre), come nel widget Orario dell'iPhone.
    private static let breakGap: CGFloat = 7

    /// Le lezioni in gruppi, come nel widget Orario dell'iPhone: un intervallo, o più di 5 minuti liberi, chiude
    /// il gruppo. Gli intervalli non hanno una riga (richiesta dell'utente, dicembre 2026).
    private static func groups(_ layout: TimetableLayout) -> [[TimetableLayout.Block]] {
        var groups: [[TimetableLayout.Block]] = []
        var end: Int?
        for cluster in layout.clusters {
            let blocks = cluster.blocks.map(\.block)
            let separated = end.map { end in
                cluster.start > end + 5 || layout.breaks.contains { $0.start <= cluster.start && $0.end >= end - 5 }
            } ?? true
            if separated { groups.append(blocks) } else { groups[groups.count - 1] += blocks }
            end = max(end ?? cluster.end, cluster.end)
        }
        return groups
    }

    private func subtitle(_ layout: TimetableLayout, count: Int, holiday: Bool) -> String {
        if holiday { return "Vacanza" }
        guard count > 0, let start = layout.clusters.map(\.start).min(), let end = layout.clusters.map(\.end).max() else {
            return WatchDates.dayMonth(day)
        }
        return "\(count) \(count == 1 ? "lezione" : "lezioni") · \(TimeOfDay.string(start))–\(TimeOfDay.string(end))"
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
                        .lineLimit(4)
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
        let tint = Theme.timetableColor(current, store: store)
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
                WatchFootnote(registerTests.isEmpty
                              ? "Le verifiche segnate dai docenti su Classeviva compaiono da sole; qui puoi segnarne altre."
                              : "Le verifiche dei docenti arrivano da Classeviva.")

                let files = current.attachments.count + info.attachments.count
                if files > 0 {
                    WatchLabel("\(files) file in BCW sull'iPhone", icon: "paperclip")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, WatchMetrics.inset)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Lezione")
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
                ShapeBadge(text: entry.displayTitle.initialLetter, fill: tint, size: 30)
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
