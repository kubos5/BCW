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
    /// iPhone in orizzontale: il giorno in grande più piccolo, come nella Dashboard (`DayDetail`).
    @Environment(\.phoneLandscape) private var phoneLandscape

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
                        .font(.m3(phoneLandscape ? 30 : 40, weight: 500, rounded: true))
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
            if placed.block.isGroup {
                // Più ore uguali di seguito: una card sola con gli orari a sinistra.
                EntryGroupCard(entries: placed.block.entries, content: content, corners: corners, actions: actions)
            } else {
                EntryBlockCard(block: placed.block, content: content, compact: false, corners: corners, actions: actions)
            }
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

/// Un evento, o più eventi uguali accostati tra eventi contemporanei (versione stretta): una card unica,
/// divisa in righe. Nella versione stretta la barretta della tinta prosegue da un'ora all'altra come una
/// barra a segmenti, con uno stacco di 4 punti a ogni cambio d'ora. I gruppi a tutta larghezza sono
/// `EntryGroupCard`.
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

/// Due o più eventi uguali di seguito nella Lista (disegno dell'utente, 4.1): una card sola, a sinistra
/// la colonna degli orari (inizio e fine in evidenza, i passaggi da un'ora all'altra piccoli, ognuno sul
/// suo confine), poi la linea della tinta per tutta l'altezza e a destra materia e dettagli. Ciò che
/// riguarda una sola ora (in corso, verifica, nota, file, aula diversa) sta a destra, a metà della sua
/// fascia. Un tocco apre il dettaglio dell'ora toccata; il menu contestuale solleva tutta la card e
/// sceglie l'ora nei sottomenu.
struct EntryGroupCard: View {
    @Environment(AppModel.self) private var model
    let entries: [TimetableEntry]
    let content: TimetableDayContent
    var corners = ListCellCorners(top: Theme.radii.li, bottom: Theme.radii.li)
    let actions: TimetableActions

    private var barWidth: CGFloat { content.isDraft ? 10 : 4 }

    /// Senza l'opzione "Mostra le verifiche" la lista non segna le verifiche (come `EntryBlockCard`).
    private func badges(for entry: TimetableEntry) -> EntryBadges {
        var badges = content.badges[entry.id] ?? EntryBadges()
        if !model.preferences.timetableShowsTests { badges.isTest = false }
        return badges
    }

    var body: some View {
        let tints = entries.map { Theme.timetableColor($0, store: model.timetable) }
        Group {
            if content.day.isToday && !content.isDraft {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    card(tints: tints, minute: TimeOfDay.nowMinutes(of: context.date))
                }
            } else {
                card(tints: tints, minute: nil)
            }
        }
        .modifier(GroupFill(tints: tints, isDraft: content.isDraft))
        .overlay {
            if content.isDraft {
                DraftSheen()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .clipShape(corners.shape)
        // L'anteprima del menu è tutta la card, con i suoi angoli.
        .contentShape(.contextMenuPreview, corners.shape)
        .contextMenu { EntryGroupContextMenu(entries: entries, isDraft: content.isDraft, actions: actions) }
    }

    /// `minute`: minuto attuale, se il giorno è oggi.
    private func card(tints: [Color], minute: Int?) -> some View {
        let count = entries.count
        let ongoing = entries.map { entry in minute.map { $0 >= entry.start && $0 < entry.end } ?? false }
        let allBadges = entries.map(badges(for:))
        let teacher = sharedTeacher, room = sharedRoom
        // Ordine fisso delle parti, che `EntryGroupLayout` riconosce dalla posizione: linea, titolo,
        // orari (ore + 1), parti delle singole ore, fasce da toccare (sopra a tutto).
        return EntryGroupLayout(hours: count, barWidth: barWidth) {
            GroupLine(tints: tints, isDraft: content.isDraft)
                .accessibilityHidden(true)
            titleBlock(teacher: teacher, room: room)
                .accessibilityHidden(true)
            ForEach(0...count, id: \.self) { index in
                let edge = index == 0 || index == count
                Text(TimeOfDay.string(index < count ? entries[index].start : entries[count - 1].end))
                    .font(edge ? .m3(15, weight: 650).monospacedDigit() : .m3(12).monospacedDigit())
                    .foregroundStyle(edge ? Theme.ink : Theme.onSurfaceVariant)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                hourDetails(entry, badges: allBadges[index], ongoing: ongoing[index], tint: tints[index],
                            showsTeacher: teacher == nil, showsRoom: room == nil)
                    .accessibilityHidden(true)
            }
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { actions.open(entry, content.day) }
                    .accessibilityElement()
                    .accessibilityLabel(accessibilityLabel(entry, badges: allBadges[index], ongoing: ongoing[index]))
                    .accessibilityAddTraits(.isButton)
                    // Il menu contestuale è sulla card: con VoiceOver le azioni dell'ora stanno qui.
                    .accessibilityActions {
                        if !content.isDraft {
                            Button("Modifica") { actions.edit(entry) }
                            Button("Duplica") { actions.duplicate(entry) }
                            Button("Colora la giornata…") { actions.colorDay(entry.weekday) }
                            Button("Elimina") { actions.delete(entry) }
                        }
                    }
            }
        }
    }

    /// Docente e aula, se sono gli stessi in tutte le ore (il gruppo dipende solo dal nome): stanno
    /// sotto la materia; altrimenti ogni ora ha i suoi nella sua fascia.
    private var sharedTeacher: String? {
        let teacher = entries[0].teacher
        return entries.allSatisfy { $0.teacher == teacher } ? teacher : nil
    }

    private var sharedRoom: String? {
        let room = entries[0].room
        return entries.allSatisfy { $0.room == room } ? room : nil
    }

    /// Materia e dettagli comuni a tutte le ore (docente, aula, durata: "2 ore", o "1 h 40 min" con
    /// ore da 50 minuti).
    private func titleBlock(teacher: String?, room: String?) -> some View {
        let first = entries[0]
        let common = [teacher ?? "", room ?? ""].filter { !$0.isEmpty }
        let length = TimeOfDay.duration(entries[entries.count - 1].end - first.start)
        return VStack(alignment: .leading, spacing: 2) {
            Text(first.displayTitle)
                .font(.m3(16, weight: 600))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Text((common + [length]).joined(separator: " · "))
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Ciò che riguarda una sola ora, allineato a destra (vuoto se non c'è nulla).
    private func hourDetails(_ entry: TimetableEntry, badges: EntryBadges, ongoing: Bool, tint: Color,
                             showsTeacher: Bool, showsRoom: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            if ongoing {
                Pill(text: "In corso", color: tint, filled: true, bold: true)
            }
            if badges.isTest {
                Pill(text: "Verifica", color: Theme.primary, bold: true)
            }
            // Docente o aula che cambiano da un'ora all'altra.
            let details = [showsTeacher ? entry.teacher : "", showsRoom ? entry.room : ""]
                .filter { !$0.isEmpty }
            if !details.isEmpty {
                Text(details.joined(separator: " · "))
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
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
    }

    private func accessibilityLabel(_ entry: TimetableEntry, badges: EntryBadges, ongoing: Bool) -> String {
        var parts = [entry.displayTitle, "dalle \(TimeOfDay.string(entry.start)) alle \(TimeOfDay.string(entry.end))"]
        parts += [entry.teacher, entry.room].filter { !$0.isEmpty }
        if ongoing { parts.append("In corso") }
        if badges.isTest { parts.append("Verifica") }
        if badges.hasNote { parts.append("Nota") }
        if badges.attachmentCount > 0 {
            parts.append(badges.attachmentCount == 1 ? "1 file" : "\(badges.attachmentCount) file")
        }
        return parts.joined(separator: ", ")
    }
}

/// Disposizione della card di un gruppo (`EntryGroupCard`). Le ore dividono l'altezza in fasce uguali
/// (almeno `minBand`, di più se il titolo o le parti di un'ora non ci stanno): l'inizio sta in cima
/// come nelle righe singole, la fine in fondo, i passaggi da un'ora all'altra centrati sul confine
/// tra due fasce; le parti di un'ora a metà tra il suo inizio e la sua fine (quelle della prima in alto a destra). Le colonne sono quelle
/// di `EntryRow` (orari larghi 46 punti, poi la barretta), così gruppi e righe singole stanno in fila.
private struct EntryGroupLayout: Layout {
    let hours: Int
    let barWidth: CGFloat

    static let padding: CGFloat = 12
    static let timeWidth: CGFloat = 46
    static let trailing: CGFloat = 14
    static let minBand: CGFloat = 52

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: frames(width: width, minHeight: 0, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = frames(width: bounds.width, minHeight: bounds.height, subviews: subviews)
        for (subview, frame) in zip(subviews, result.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, minHeight: CGFloat, subviews: Subviews) -> (height: CGFloat, frames: [CGRect]) {
        let n = hours
        guard n > 0, subviews.count == 3 * n + 3 else {
            return (0, Array(repeating: .zero, count: subviews.count))
        }
        let pad = Self.padding
        let barX = pad + Self.timeWidth + pad
        let contentX = barX + barWidth + pad
        let contentRight = width - Self.trailing
        let contentWidth = max(0, contentRight - contentX)
        let labels = subviews[2..<(n + 3)]
        let parts = subviews[(n + 3)..<(2 * n + 3)]

        // Le parti delle ore occupano al massimo poco meno di metà riga (un'aula lunga si tronca).
        let partProposal = ProposedViewSize(width: (contentWidth * 0.45).rounded(), height: nil)
        let partSizes = parts.map { $0.sizeThatFits(partProposal) }
        let labelSizes = labels.map { $0.sizeThatFits(.unspecified) }
        // Fasce uguali: abbastanza alte perché le parti di due ore vicine non si tocchino.
        var minBand = Self.minBand
        for size in partSizes where size.height > 0 { minBand = max(minBand, size.height + 26) }

        /// Altezza della card, fasce e centri degli orari per un titolo alto `titleHeight`: l'inizio in
        /// cima (allineato al titolo), la fine in fondo, gli altri sui confini tra due fasce.
        func geometry(titleHeight: CGFloat) -> (total: CGFloat, band: CGFloat, centers: [CGFloat]) {
            let total = max(CGFloat(n) * minBand, titleHeight + 2 * pad, minHeight)
            let band = total / CGFloat(n)
            let centers = labelSizes.enumerated().map { index, size -> CGFloat in
                switch index {
                case 0: pad + 1 + size.height / 2
                case n: total - pad - 1 - size.height / 2
                default: CGFloat(index) * band
                }
            }
            return (total, band, centers)
        }
        /// Le parti della prima ora stanno nell'angolo in alto a destra, come nelle righe singole (richiesta
        /// dell'utente: a metà fascia la "Verifica" della prima ora sembrava troppo in basso); le altre a
        /// metà della loro fascia.
        func partFrame(_ index: Int, centers: [CGFloat]) -> CGRect {
            let size = partSizes[index]
            let center = index == 0 ? pad + size.height / 2 : (centers[index] + centers[index + 1]) / 2
            return CGRect(x: contentRight - size.width, y: center - size.height / 2, width: size.width, height: size.height)
        }
        /// Larghezza delle parti accanto al titolo (alto `titleHeight`): solo quelle il titolo le evita.
        func besideTitle(titleHeight: CGFloat, centers: [CGFloat]) -> CGFloat {
            (0..<n).filter { partSizes[$0].height > 0 && partFrame($0, centers: centers).minY < pad + titleHeight + 4 }
                .map { partSizes[$0].width }
                .max() ?? 0
        }
        func measureTitle(width: CGFloat) -> CGFloat {
            subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }

        // Il titolo prende tutta la larghezza, tranne lo spazio delle parti che stanno alla sua altezza
        // (una verifica nella seconda ora non deve mandare a capo la materia). Stretto, il titolo può
        // diventare più alto e arrivare alle parti dell'ora dopo: un secondo giro le conta.
        var titleWidth = contentWidth
        var height = measureTitle(width: titleWidth)
        var geo = geometry(titleHeight: height)
        var beside: CGFloat = 0
        for _ in 0..<2 {
            let next = max(beside, besideTitle(titleHeight: height, centers: geo.centers))
            guard next > beside else { break }
            beside = next
            titleWidth = max(0, contentWidth - beside - 8)
            height = measureTitle(width: titleWidth)
            geo = geometry(titleHeight: height)
        }
        let (total, band, centers) = geo

        var frames: [CGRect] = []
        frames.append(CGRect(x: barX, y: pad, width: barWidth, height: max(0, total - 2 * pad)))
        frames.append(CGRect(x: contentX, y: pad, width: titleWidth, height: height))
        for (index, size) in labelSizes.enumerated() {
            frames.append(CGRect(x: pad + Self.timeWidth - size.width, y: centers[index] - size.height / 2,
                                 width: size.width, height: size.height))
        }
        for index in 0..<n {
            frames.append(partFrame(index, centers: centers))
        }
        for index in 0..<n {
            frames.append(CGRect(x: 0, y: CGFloat(index) * band, width: width, height: band))
        }
        return (total, frames)
    }
}

/// Linea della tinta di un gruppo, per tutta l'altezza (in anteprima un'onda). Se le ore hanno tinte
/// diverse (palette su una serie) ogni fascia ha la sua.
private struct GroupLine: View {
    let tints: [Color]
    let isDraft: Bool

    var body: some View {
        let amplitude: CGFloat = isDraft ? 2.5 : 0
        if tints.allSatisfy({ $0 == tints[0] }) {
            DraftWaveBar(amplitude: amplitude, color: tints[0])
        } else {
            GeometryReader { proxy in
                LinearGradient(stops: stops(height: proxy.size.height), startPoint: .top, endPoint: .bottom)
                    .mask(DraftWaveBar(amplitude: amplitude, color: .black))
            }
        }
    }

    /// Le fasce come in `EntryGroupLayout`: la linea comincia e finisce a `padding` dai bordi della card.
    private func stops(height: CGFloat) -> [Gradient.Stop] {
        guard height > 0 else { return [] }
        let pad = EntryGroupLayout.padding
        let band = (height + 2 * pad) / CGFloat(tints.count)
        var stops: [Gradient.Stop] = []
        for (index, tint) in tints.enumerated() {
            let start = min(max((CGFloat(index) * band - pad) / height, 0), 1)
            let end = min(max((CGFloat(index + 1) * band - pad) / height, 0), 1)
            stops.append(Gradient.Stop(color: tint, location: start))
            stops.append(Gradient.Stop(color: tint, location: end))
        }
        return stops
    }
}

/// Sfondo di un gruppo: come `EntryFill`; se le ore hanno tinte diverse (palette su una serie) ogni
/// fascia ha la sua, come le righe singole.
private struct GroupFill: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let tints: [Color]
    let isDraft: Bool

    func body(content: Content) -> some View {
        if tints.allSatisfy({ $0 == tints[0] }) {
            content.modifier(EntryFill(tint: tints[0], isDraft: isDraft))
        } else {
            content.background {
                // Fasce uguali, come in `EntryGroupLayout`.
                let count = CGFloat(tints.count)
                let stops = tints.enumerated().flatMap { index, tint in
                    let color = tint.mix(Theme.surfaceContainerLow, isDraft ? 0.28 : 0.18)
                    return [Gradient.Stop(color: color, location: CGFloat(index) / count),
                            Gradient.Stop(color: color, location: CGFloat(index + 1) / count)]
                }
                LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// Menu contestuale di un gruppo: le azioni su una sola ora scelgono l'ora in un sottomenu.
struct EntryGroupContextMenu: View {
    let entries: [TimetableEntry]
    let isDraft: Bool
    let actions: TimetableActions

    var body: some View {
        if !isDraft, let first = entries.first {
            Menu {
                ForEach(entries) { entry in
                    Button(entry.timeRange) { actions.edit(entry) }
                }
            } label: { Label("Modifica", icon: "edit") }
            Menu {
                ForEach(entries) { entry in
                    Button(entry.timeRange) { actions.duplicate(entry) }
                }
            } label: { Label("Duplica", icon: "duplicate") }
            Button { actions.colorDay(first.weekday) } label: { Label("Colora la giornata…", icon: "palette") }
            Divider()
            Menu {
                ForEach(entries) { entry in
                    Button(entry.timeRange, role: .destructive) { actions.delete(entry) }
                }
            } label: { Label("Elimina", icon: "trash") }
        }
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
                HStack(spacing: 10) {
                    Text(test.title)
                        .font(.m3(15, weight: 600))
                        .foregroundStyle(Theme.ink)
                    SmartMark(event: test)
                }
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
                SmartEventNote(event: test)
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

