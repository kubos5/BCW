import SwiftUI

/// Azioni sugli eventi, comuni alle tre viste dell'orario.
struct TimetableActions {
    var open: (TimetableEntry, Date) -> Void = { _, _ in }
    var edit: (TimetableEntry) -> Void = { _ in }
    var duplicate: (TimetableEntry) -> Void = { _ in }
    var delete: (TimetableEntry) -> Void = { _ in }
    var colorDay: (Int) -> Void = { _ in }
    /// Nuovo evento: giorno della settimana e minuto d'inizio.
    var create: (Int, Int?) -> Void = { _, _ in }
    var generate: () -> Void = {}
}

/// Elenco degli eventi di un giorno (viste Lista e Calendario): gli eventi uguali accostati sono
/// uniti in un gruppo, quelli contemporanei affiancati, gli intervalli in una riga a parte.
struct TimetableDayList: View {
    @Environment(AppModel.self) private var model
    let content: TimetableDayContent
    let actions: TimetableActions
    /// Nome del giorno predefinito ("Oggi", "Domani"…) sul pulsante accanto al giorno in grande, se
    /// il giorno mostrato è un altro (senza Liquid Glass, o sull'iPad largo); `nil` senza pulsante.
    var jumpTitle: String?
    var jump: () -> Void = {}
    @Environment(\.windowClass) private var windowClass

    /// Righe dell'elenco: le lezioni di seguito (senza pause tra loro) formano una lista segmentata.
    private enum Row: Identifiable {
        case run([TimetableLayout.Cluster])
        case pause(TimetableEntry)
        case gap(start: Int, end: Int)

        var id: String {
            switch self {
            case let .run(clusters): "r-\(clusters[0].id)"
            case let .pause(entry): "b-\(entry.id)"
            case let .gap(start, end): "g-\(start)-\(end)"
            }
        }
    }

    private var rows: [Row] {
        // Qui gli intervalli sono righe tra gli eventi: dividono i gruppi che attraversano.
        var rows: [Row] = []
        for item in TimetableLayout(entries: content.entries, splitAtBreaks: true).listItems {
            switch item {
            case let .cluster(cluster):
                if case let .run(clusters)? = rows.last, let last = clusters.last, cluster.start <= last.end {
                    rows[rows.count - 1] = .run(clusters + [cluster])
                } else {
                    rows.append(.run([cluster]))
                }
            case let .pause(entry): rows.append(.pause(entry))
            case let .gap(start, end): rows.append(.gap(start: start, end: end))
            }
        }
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if content.day.isToday && !content.isDraft && model.preferences.timetableShowsNowCard {
                TimetableNowCard(content: content, actions: actions)
                    .padding(.bottom, 6)
            }
            if showsTests && !content.unmatchedTests.isEmpty && !content.isDraft {
                unmatchedTests
            }
            if content.entries.isEmpty {
                emptyState
            } else {
                ForEach(rows) { row in
                    Group {
                        switch row {
                        case let .run(clusters): runView(clusters)
                        case let .pause(entry): BreakRow(entry: entry, day: content.day, isDraft: content.isDraft, actions: actions)
                        case let .gap(start, end): gapRow(start: start, end: end)
                        }
                    }
                    .transition(content.isDraft ? .draftBlock(index: 0) : .opacity)
                }
            }
        }
    }

    /// Lezioni di seguito: angoli ampi solo in cima e in fondo, 2 punti tra l'una e l'altra.
    private func runView(_ clusters: [TimetableLayout.Cluster]) -> some View {
        // In anteprima le righe sono pillole staccate, che applicando si uniscono in una lista.
        let draft = content.isDraft
        return VStack(spacing: draft ? 6 : 2) {
            ForEach(Array(clusters.enumerated()), id: \.element.id) { index, cluster in
                clusterView(cluster, corners: ListCellCorners(
                    top: draft || index == 0 ? Theme.radii.xl : Theme.radii.xs,
                    bottom: draft || index == clusters.count - 1 ? Theme.radii.xl : Theme.radii.xs))
                    .transition(draft ? .draftBlock(index: index) : .opacity)
            }
        }
    }

    /// Il giorno in grande, come nella Dashboard, con i chip di lezioni, orario e verifiche.
    private var header: some View {
        let day = content.day
        let relative = day.isToday || day.isTomorrow || day.isYesterday
        return VStack(alignment: .leading, spacing: 12) {
            // Come il giorno in grande della Dashboard.
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(relative ? day.relativeDayName : day.it("EEEE").capitalizedFirst)
                        .font(.m3(40, weight: 500, rounded: true))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(relative ? day.longDay : day.it("dMMMMyyyy"))
                        .font(.m3(16, weight: 500))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let jumpTitle, !ThemeStore.shared.liquidGlass || windowClass == .regular {
                    Button(action: jump) {
                        Label { Text(jumpTitle) } icon: { Icon("today") }
                    }
                    .buttonStyle(.m3(.tonal, size: .s))
                    .accessibilityLabel("Vai a \(jumpTitle.lowercased())")
                }
            }
            let chips = statusChips
            if !chips.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(chips, id: \.text) { $0 }
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var statusChips: [StatusChip] {
        var chips: [StatusChip] = []
        let lessons = content.entries.filter { !$0.isBreak }.count
        if lessons > 0 {
            chips.append(StatusChip(text: lessons == 1 ? "1 lezione" : "\(lessons) lezioni", icon: "bookText"))
        }
        if let span = content.layout.span {
            chips.append(StatusChip(text: "\(TimeOfDay.string(span.start))–\(TimeOfDay.string(span.end))", icon: "schedule",
                                    container: Theme.surfaceContainerHigh, foreground: Theme.onSurfaceVariant))
        }
        let tests = content.badges.values.filter(\.isTest).count + content.unmatchedTests.count
        if showsTests && tests > 0 {
            chips.append(StatusChip(text: tests == 1 ? "1 verifica" : "\(tests) verifiche", icon: "test",
                                    container: Theme.tertiaryContainer, foreground: Theme.onTertiaryContainer))
        }
        if model.calendarStatus(on: content.day)?.isHoliday == true {
            chips.append(StatusChip(text: "Vacanza", icon: "beach", container: Theme.goodContainer,
                                    foreground: Theme.onGoodContainer))
        }
        return chips
    }

    @ViewBuilder
    private func clusterView(_ cluster: TimetableLayout.Cluster, corners: ListCellCorners) -> some View {
        if cluster.columns == 1, let placed = cluster.blocks.first {
            EntryBlockCard(block: placed.block, content: content, compact: false, corners: corners, actions: actions)
        } else {
            // Eventi contemporanei: uno accanto all'altro.
            HStack(alignment: .top, spacing: 2) {
                ForEach(0..<cluster.columns, id: \.self) { column in
                    VStack(spacing: 2) {
                        ForEach(cluster.blocks.filter { $0.column == column }) { placed in
                            EntryBlockCard(block: placed.block, content: content, compact: true, corners: corners,
                                           actions: actions)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
    }

    /// Le verifiche nella lista si vedono solo se attivate (Impostazioni o menu dell'orario).
    private var showsTests: Bool { model.preferences.timetableShowsTests }

    private func gapRow(start: Int, end: Int) -> some View {
        HStack(spacing: 10) {
            Rectangle().fill(Theme.outlineVariant).frame(height: 1)
            Text("Libero · \(TimeOfDay.duration(end - start))")
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize()
            Rectangle().fill(Theme.outlineVariant).frame(height: 1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    private var emptyState: some View {
        let weekday = content.day.timetableWeekday
        return EmptyState("Nessuna lezione il \(Weekday.name(weekday).lowercased())",
                          icon: content.day.isWeekend ? "sun" : "calendarPlus",
                          description: model.timetable.timetable.isEmpty
                          ? "Aggiungi le materie a mano o crea una bozza dell'orario dalle lezioni registrate."
                          : "Aggiungi un evento per questo giorno della settimana.") {
            if !content.isDraft {
                Button { actions.create(weekday, nil) } label: { Label { Text("Aggiungi") } icon: { Icon("plus") } }
                    .buttonStyle(.m3(.tonal))
                if model.timetable.timetable.isEmpty {
                    Button { actions.generate() } label: { Label { Text("Genera") } icon: { Icon("wand") } }
                        .buttonStyle(.m3(.filled))
                }
            }
        }
        .card(padding: 0)
    }

    private var unmatchedTests: some View {
        ListGroup("Verifiche senza lezione in orario", background: Theme.fairContainer.opacity(0.45)) {
            ForEach(content.unmatchedTests) { test in
                SegmentCell(padding: 14) { RegisterTestRow(test: test, isHidden: false, unmatched: true) }
            }
        }
    }
}

/// Per `.equatable()`: le azioni sono chiusure che cambiano a ogni aggiornamento dell'orario ma
/// fanno sempre la stessa cosa. Confrontandole, ogni cambiamento della pagina (es. il giorno
/// accanto scorrendo di lato) ricalcolava tutte le righe di tutti i giorni mostrati.
extension TimetableDayList: Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.content == rhs.content && lhs.jumpTitle == rhs.jumpTitle
    }
}

/// Uno o più eventi uguali accostati: una card unica, divisa in righe. Le ore di un gruppo non hanno
/// un separatore (prima una linea tratteggiata): la barretta della tinta prosegue da un'ora all'altra
/// come una barra a segmenti, con uno stacco di 4 punti a ogni cambio d'ora (come i gruppi collegati
/// di Material 3 Expressive), e ogni ora ha il suo orario a sinistra.
struct EntryBlockCard: View {
    @Environment(AppModel.self) private var model
    let block: TimetableLayout.Block
    let content: TimetableDayContent
    /// Versione stretta per gli eventi affiancati.
    let compact: Bool
    /// Angoli nella lista segmentata delle lezioni di seguito.
    var corners = ListCellCorners(top: Theme.radii.li, bottom: Theme.radii.li)
    let actions: TimetableActions

    /// Senza l'opzione "Mostra le verifiche" la lista non segna le verifiche (si vedono comunque
    /// nel dettaglio dell'evento e nella vista Giorno).
    private func badges(for entry: TimetableEntry) -> EntryBadges {
        var badges = content.badges[entry.id] ?? EntryBadges()
        if !model.preferences.timetableShowsTests { badges.isTest = false }
        return badges
    }

    var body: some View {
        let entries = block.entries
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                let tint = Theme.timetableColor(entry, store: model.timetable)
                // La forma vera dell'ora nella card (angoli della card solo in cima alla prima e in fondo
                // all'ultima): con questa l'anteprima del menu contestuale tiene gli angoli giusti per
                // tutta l'animazione. Prima era un rettangolo, che iOS mostrava a spigoli vivi per un
                // istante e poi arrotondava a modo suo.
                let shape = UnevenRoundedRectangle(topLeadingRadius: index == 0 ? corners.top : 0,
                                                   bottomLeadingRadius: index == entries.count - 1 ? corners.bottom : 0,
                                                   bottomTrailingRadius: index == entries.count - 1 ? corners.bottom : 0,
                                                   topTrailingRadius: index == 0 ? corners.top : 0, style: .continuous)
                EntryRow(entry: entry, badges: badges(for: entry), compact: compact,
                         showsTitle: index == 0 || !compact, tint: tint, isDraft: content.isDraft,
                         isToday: content.day.isToday, joinsAbove: index > 0, joinsBelow: index < entries.count - 1)
                    .modifier(EntryFill(tint: tint, isDraft: content.isDraft))
                    .clipShape(shape)
                    .contentShape(.interaction, .rect)
                    .contentShape(.contextMenuPreview, shape)
                    .onTapGesture { actions.open(entry, content.day) }
                    .contextMenu { EntryContextMenu(entry: entry, isDraft: content.isDraft, actions: actions) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
            }
        }
        .overlay {
            if content.isDraft {
                DraftSheen()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .clipShape(corners.shape)
    }
}

/// Riga di un evento nella lista.
struct EntryRow: View {
    let entry: TimetableEntry
    let badges: EntryBadges
    let compact: Bool
    var showsTitle = true
    let tint: Color
    var isDraft = false
    /// L'evento è di oggi: mentre è in corso mostra "In corso".
    var isToday = false
    /// Nel gruppo c'è un'ora sopra / sotto: la barretta arriva fino al bordo della riga (meno metà
    /// dello stacco), così le barrette delle ore formano una barra a segmenti.
    var joinsAbove = false
    var joinsBelow = false

    /// Metà dello stacco tra i segmenti della barretta in un gruppo.
    private static let joint: CGFloat = 2

    private var barWidth: CGFloat { isDraft ? 10 : 4 }
    private var verticalPadding: CGFloat { compact ? 10 : 12 }
    /// Distanza della barretta dal bordo sinistro: margine e, se c'è, la colonna degli orari.
    private var barLeading: CGFloat { compact ? 10 : 12 + 46 + 12 }

    var body: some View {
        if isToday && !isDraft {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let minute = TimeOfDay.nowMinutes(of: context.date)
                row(ongoing: minute >= entry.start && minute < entry.end ? minute : nil)
            }
        } else {
            row(ongoing: nil)
        }
    }

    /// `ongoing`: minuto attuale, se l'evento è in corso.
    private func row(ongoing: Int?) -> some View {
        HStack(alignment: .top, spacing: compact ? 8 : 12) {
            if !compact {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(TimeOfDay.string(entry.start))
                        .font(.m3(15, weight: 650).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                    Text(TimeOfDay.string(entry.end))
                        .font(.m3(12).monospacedDigit())
                        .foregroundStyle(Theme.secondaryInk)
                }
                .padding(.top, 1)
                .frame(width: 46, alignment: .trailing)
            }
            // Il posto della barretta, disegnata sotto (`background`) per poter arrivare al bordo.
            Color.clear
                .frame(width: barWidth, height: 1)
            VStack(alignment: .leading, spacing: 2) {
                if compact {
                    Text(entry.timeRange)
                        .font(.m3(12).monospacedDigit())
                        .foregroundStyle(Theme.secondaryInk)
                }
                HStack(alignment: .top, spacing: 8) {
                    Text(entry.displayTitle)
                        .font(.m3(compact ? 14 : 16, weight: 600))
                        .foregroundStyle(Theme.ink.opacity(showsTitle ? 1 : 0.55))
                        .lineLimit(compact ? 3 : 2)
                        .minimumScaleFactor(compact ? 0.75 : 1)
                    Spacer(minLength: 0)
                    if ongoing != nil && !compact {
                        Pill(text: "In corso", color: tint, filled: true, bold: true)
                    }
                    if badges.isTest && !compact {
                        Pill(text: "Verifica", color: Theme.primary, bold: true)
                    }
                }
                if badges.isTest && compact {
                    Pill(text: "Verifica", color: Theme.primary, bold: true, small: true)
                }
                let details = [entry.teacher, entry.room].filter { !$0.isEmpty }
                if !details.isEmpty || (!compact && entry.duration != 60) {
                    Text((details + (compact || entry.duration == 60 ? [] : [TimeOfDay.duration(entry.duration)]))
                        .joined(separator: " · "))
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(compact ? 2 : 1)
                }
                if badges.hasNote || badges.attachmentCount > 0 {
                    HStack(spacing: 10) {
                        if badges.hasNote {
                            HStack(spacing: 3) { Icon("note", size: 14); Text("Nota") }
                        }
                        if badges.attachmentCount > 0 {
                            HStack(spacing: 3) { Icon("paperclip", size: 14); Text("\(badges.attachmentCount)") }
                        }
                    }
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, verticalPadding)
        .padding(.leading, compact ? 10 : 12)
        .padding(.trailing, compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            // In anteprima un'onda, che applicando si raddrizza.
            DraftWaveBar(amplitude: isDraft ? 2.5 : 0, color: tint)
                .frame(width: barWidth)
                .padding(.top, joinsAbove ? Self.joint : verticalPadding)
                .padding(.bottom, joinsBelow ? Self.joint : verticalPadding)
                .padding(.leading, barLeading)
        }
    }
}

/// Intervallo nella lista: una riga sottile con le righe diagonali.
struct BreakRow: View {
    @Environment(AppModel.self) private var model
    let entry: TimetableEntry
    let day: Date
    let isDraft: Bool
    let actions: TimetableActions

    /// Intervallo nella lista: fa parte dello sfondo, come le ore libere, ma con l'orario e una
    /// linea ondulata più evidente ai lati.
    var body: some View {
        let tint = Theme.timetableColor(entry, store: model.timetable)
        HStack(spacing: 10) {
            wave
            HStack(spacing: 6) {
                Icon("coffeeFill", size: 18)
                    .foregroundStyle(tint)
                Text("\(entry.displayTitle) · \(entry.timeRange)")
                    .monospacedDigit()
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            .font(.m3(12, weight: 600))
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .frame(height: 30)
            .background(tint.mix(Theme.surfaceContainerHigh, 0.2), in: .capsule)
            .fixedSize()
            wave
        }
        .opacity(isDraft ? 0.6 : 1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .contentShape(.interaction, .rect)
        .contentShape(.contextMenuPreview, .capsule)
        .onTapGesture { actions.open(entry, day) }
        .contextMenu { EntryContextMenu(entry: entry, isDraft: isDraft, actions: actions) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var wave: some View {
        WavyLine()
            .stroke(Theme.secondaryInk.opacity(0.55), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
            .frame(height: 6)
            .frame(maxWidth: .infinity)
    }
}

// La linea ondulata degli intervalli (`WavyLine`) è in `Shared/WavyLine.swift`: la usano anche i widget.

struct EntryContextMenu: View {
    let entry: TimetableEntry
    let isDraft: Bool
    let actions: TimetableActions

    var body: some View {
        if !isDraft {
            Button { actions.edit(entry) } label: { Label("Modifica", icon: "edit") }
            Button { actions.duplicate(entry) } label: { Label("Duplica", icon: "duplicate") }
            Button { actions.colorDay(entry.weekday) } label: { Label("Colora la giornata…", icon: "palette") }
            Divider()
            Button(role: .destructive) { actions.delete(entry) } label: { Label("Elimina", icon: "trash") }
        }
    }
}

/// Verifica di Classeviva collegata (o non collegata, `unmatched`) all'orario.
struct RegisterTestRow: View {
    @Environment(AppModel.self) private var model
    let test: AgendaEvent
    let isHidden: Bool
    var unmatched = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Icon("test")
                .foregroundStyle(isHidden ? Theme.secondaryInk : Theme.primary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(test.title)
                    .font(.m3(15, weight: 600))
                    .foregroundStyle(Theme.ink)
                Text(test.notes.isEmpty ? "Verifica" : test.notes)
                    .font(.m3(14))
                    .foregroundStyle(isHidden ? Theme.secondaryInk : Theme.ink)
                    .strikethrough(isHidden, color: Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if !test.authorName.isEmpty {
                    Text("Segnata da \(test.authorName) su Classeviva")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
                if isHidden, let reason = model.timetable.hiddenReason(for: test, unmatched: unmatched) {
                    Text(reason.description)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            Spacer(minLength: 4)
            Button(isHidden ? "Mostra" : "Nascondi") {
                withAnimation(Motion.spatial) { model.timetable.setTestHidden(!isHidden, test: test, unmatched: unmatched) }
            }
            .buttonStyle(.m3(.text, size: .xs))
            .help(isHidden ? "Mostra di nuovo la verifica nell'orario"
                  : "Nasconde la verifica dall'orario (resta su Classeviva)")
        }
    }
}

