import SwiftUI

/// Vista Giorno: le ore della giornata in verticale, come in Calendario. Una colonna per il
/// giorno scelto.
/// Nella modalità di modifica (`isEditing`) gli eventi si spostano trascinandoli (dopo averli tenuti
/// premuti) e si allungano dal bordo inferiore, seguendo l'allineamento dell'orario;
/// un doppio tocco su uno spazio vuoto crea un evento a quell'ora. Fuori dalla modifica un tocco
/// apre il dettaglio dell'evento.
struct TimetableTimeline: View {
    @Environment(AppModel.self) private var model
    /// iPhone in orizzontale: intestazione dei giorni su una riga ("Lun 7"), lo schermo è basso.
    @Environment(\.phoneLandscape) private var phoneLandscape
    let days: [Date]
    let selectedDay: Date
    var onSelectDay: (Date) -> Void = { _ in }
    let actions: TimetableActions
    var isEditing = false
    /// Cambio di giorno (asse condiviso) e scorrimento laterale; chi lo passa mostra da sé le
    /// verifiche senza lezione.
    var swipe: DaySwipe? = nil
    var hourHeight: CGFloat = 60

    static let gutter: CGFloat = 54
    private static let verticalPadding: CGFloat = 12

    var body: some View {
        let contents = days.map { TimetableDayContent(day: $0, model: model) }
        VStack(spacing: 0) {
            if days.count > 1 {
                header
                M3Divider()
            }
            if swipe == nil,
               let unmatched = contents.first(where: { $0.day.isSameDay(as: selectedDay) })?.unmatchedTests,
               !unmatched.isEmpty {
                unmatchedBanner(unmatched)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    if let swipe {
                        DayPage(swipe: swipe, day: selectedDay) { day in
                            grid([TimetableDayContent(day: day, model: model)], isEditing: isEditing)
                        }
                        .background { DaySwipeGesture(swipe: swipe) }
                    } else {
                        grid(contents, isEditing: isEditing)
                    }
                }
                .scrollIndicators(.hidden)
                // Sul telefono scorre sotto la settimana (sfondo della parte ferma); la settimana
                // dell'iPad sta in una card, sotto la sua intestazione.
                .tracksPageScroll(swipe != nil)
                .task {
                    // Dopo la prima impaginazione (margine in alto compreso).
                    try? await Task.sleep(for: .milliseconds(80))
                    proxy.scrollTo(HourGrid.anchor(initialHour(contents)), anchor: .top)
                }
                .onChange(of: selectedDay) { _, _ in
                    // Su iPhone, cambiando giorno, si va alla prima lezione del nuovo giorno.
                    if days.count == 1 {
                        withAnimation(Motion.spatialSlow) { proxy.scrollTo(HourGrid.anchor(initialHour(contents)), anchor: .top) }
                    }
                }
            }
        }
    }

    /// Le ore con le colonne dei giorni.
    private func grid(_ contents: [TimetableDayContent], isEditing: Bool) -> some View {
        let days = contents.map(\.day)
        return ZStack(alignment: .topLeading) {
            HourGrid(hourHeight: hourHeight, showsNow: days.contains(where: \.isToday))
            HStack(spacing: 0) {
                ForEach(Array(contents.enumerated()), id: \.element.day) { index, content in
                    TimelineDayColumn(content: content, dayIndex: index, days: days,
                                      isSelected: content.day.isSameDay(as: selectedDay),
                                      hourHeight: hourHeight, isEditing: isEditing, actions: actions)
                        .equatable()
                    if index < contents.count - 1 {
                        Rectangle().fill(Theme.separator.opacity(0.6)).frame(width: 0.5)
                    }
                }
            }
            .padding(.leading, Self.gutter)
            .padding(.trailing, 6)
        }
        .frame(height: 24 * hourHeight)
        .padding(.vertical, Self.verticalPadding)
        // Spazio per il pulsante d'azione flottante e la barra degli strumenti della modifica.
        .padding(.bottom, 100)
    }

    /// Ora da portare in cima: mezz'ora prima della prima lezione. `scrollTo` allinea al bordo
    /// dello scorrimento, sotto l'intestazione che galleggia sopra (`topInset`): si sale di altrettante ore.
    private func initialHour(_ contents: [TimetableDayContent]) -> Int {
        let starts = contents.compactMap { $0.layout.span?.start }
        let hour = starts.min().map { max(0, ($0 - 30) / 60) } ?? 7
        return hour
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: Self.gutter)
            ForEach(days, id: \.self) { day in
                let selected = day.isSameDay(as: selectedDay)
                Button { onSelectDay(day) } label: {
                    if phoneLandscape {
                        compactHeaderLabel(day, selected: selected)
                    } else {
                        VStack(spacing: 2) {
                            Text(day.it("EEE").capitalizedFirst)
                                .font(.m3(13))
                                .foregroundStyle(selected ? Theme.primary : Theme.secondaryInk)
                            Text(day.it("d"))
                                .font(.numeral(15))
                                .foregroundStyle(selected ? Theme.onPrimary : (day.isToday ? Theme.primary : Theme.ink))
                                .frame(width: 30, height: 30)
                                .background { if selected { Circle().fill(Theme.primary) } }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .contentShape(.rect)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.longDay)
            }
            Color.clear.frame(width: 6)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Giorno dell'intestazione su una riga, scelto in una pillola piena (iPhone in orizzontale).
    private func compactHeaderLabel(_ day: Date, selected: Bool) -> some View {
        HStack(spacing: 4) {
            Text(day.it("EEE").capitalizedFirst)
                .font(.m3(13, weight: selected ? 600 : 400))
            Text(day.it("d"))
                .font(.numeral(14))
        }
        .foregroundStyle(selected ? Theme.onPrimary : (day.isToday ? Theme.primary : Theme.ink))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background { if selected { Capsule(style: .continuous).fill(Theme.primary) } }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    private func unmatchedBanner(_ tests: [AgendaEvent]) -> some View {
        HStack(spacing: 12) {
            Icon("alertTriangle", size: 20)
            Text(tests.count == 1 ? "1 verifica senza lezione in orario: \(tests[0].title)"
                 : "\(tests.count) verifiche senza lezione in orario")
                .font(.m3(14))
        }
        .foregroundStyle(Theme.onFairContainer)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fairContainer)
    }
}

/// Righe delle ore con le etichette a sinistra (e l'ora attuale in rosso).
private struct HourGrid: View {
    let hourHeight: CGFloat
    let showsNow: Bool

    static func anchor(_ hour: Int) -> String { "ora-\(hour)" }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 6) {
                        Text(TimeOfDay.string(hour * 60))
                            .font(.m3(11).monospacedDigit())
                            .foregroundStyle(Theme.secondaryInk)
                            .frame(width: TimetableTimeline.gutter - 10, alignment: .trailing)
                            .offset(y: -8)
                        VStack(spacing: 0) {
                            Rectangle().fill(Theme.outlineVariant).frame(height: 1)
                            Spacer(minLength: 0)
                            // Mezz'ora, più leggera.
                            Rectangle().fill(Theme.outlineVariant.opacity(0.45)).frame(height: 1)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: hourHeight, alignment: .top)
                    .id(Self.anchor(hour))
                }
            }
            if showsNow {
                TimelineView(.everyMinute) { context in
                    let minutes = TimeOfDay.nowMinutes(of: context.date)
                    Text(TimeOfDay.string(minutes))
                        .font(.m3(11, weight: 700).monospacedDigit())
                        .foregroundStyle(Theme.onPoor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Theme.poor, in: .rect(cornerRadius: 8, style: .continuous))
                        .frame(width: TimetableTimeline.gutter - 4, alignment: .trailing)
                        .offset(y: CGFloat(minutes) / 60 * hourHeight - 8)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Colonna di un giorno: lezioni affiancate se contemporanee, gruppi uniti, intervalli sopra.
private struct TimelineDayColumn: View {
    @Environment(AppModel.self) private var model
    let content: TimetableDayContent
    let dayIndex: Int
    let days: [Date]
    let isSelected: Bool
    let hourHeight: CGFloat
    let isEditing: Bool
    let actions: TimetableActions

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                // Sfondo: doppio tocco per creare un evento a quell'ora.
                Rectangle()
                    .fill(days.count > 1 && isSelected ? Theme.primary.opacity(0.05) : Color.clear)
                    .contentShape(.rect)
                    .onTapGesture(count: 2, coordinateSpace: .local) { location in
                        guard isEditing, !content.isDraft else { return }
                        let minute = TimeOfDay.snapped(Int(location.y / hourHeight * 60) - 15, step: 30)
                        actions.create(content.day.timetableWeekday, min(max(0, minute), 23 * 60 + 30))
                    }

                ForEach(content.layout.clusters) { cluster in
                    let columnWidth = width / CGFloat(cluster.columns)
                    ForEach(cluster.blocks) { placed in
                        let entries = placed.block.entries
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            TimelineSegment(entry: entry, badges: content.badges[entry.id] ?? EntryBadges(),
                                            roundsTop: index == 0, roundsBottom: index == entries.count - 1,
                                            x: columnWidth * CGFloat(placed.column) + 2, width: columnWidth - 4,
                                            dayWidth: width, dayIndex: dayIndex, days: days,
                                            hourHeight: hourHeight, day: content.day, isDraft: content.isDraft,
                                            isEditing: isEditing, actions: actions)
                        }
                    }
                }

                // Gli intervalli stanno sopra le lezioni, su tutta la larghezza.
                ForEach(content.layout.breaks) { entry in
                    TimelineSegment(entry: entry, badges: EntryBadges(), roundsTop: true, roundsBottom: true,
                                    x: 8, width: width - 12, dayWidth: width, dayIndex: dayIndex, days: days,
                                    hourHeight: hourHeight, day: content.day, isDraft: content.isDraft,
                                    isEditing: isEditing, actions: actions)
                        .zIndex(2)
                }

                if content.day.isToday {
                    TimelineView(.everyMinute) { context in
                        let y = CGFloat(TimeOfDay.nowMinutes(of: context.date)) / 60 * hourHeight
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Theme.poor).frame(height: 2)
                            Circle().fill(Theme.poor).frame(width: 8, height: 8).offset(x: -4)
                        }
                        .offset(y: y - 0.75)
                        .allowsHitTesting(false)
                    }
                    .zIndex(3)
                }
            }
        }
        .overlay {
            if content.entries.isEmpty && days.count == 1 {
                VStack(spacing: 4) {
                    Text("Nessuna lezione il \(Weekday.name(content.day.timetableWeekday).lowercased())")
                        .font(.m3(14, weight: 600))
                        .foregroundStyle(Theme.ink)
                    Text(isEditing
                         ? "Tocca due volte un'ora per aggiungere un evento"
                         : "Aggiungi eventi con + o da Modifica orario.")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .multilineTextAlignment(.center)
                .padding(14)
                .background(Theme.surfaceContainerHigh.opacity(0.95), in: .rect(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 8 * hourHeight)
                .allowsHitTesting(false)
            }
        }
    }
}

/// Come `TimetableDayList`: le azioni non si confrontano.
extension TimelineDayColumn: Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.content == rhs.content && lhs.dayIndex == rhs.dayIndex && lhs.days == rhs.days
            && lhs.isSelected == rhs.isSelected && lhs.hourHeight == rhs.hourHeight && lhs.isEditing == rhs.isEditing
    }
}

/// Un evento nella linea del tempo: un tocco apre il dettaglio (in modifica l'editor). In modifica
/// si sposta trascinandolo e si allunga dal bordo inferiore; gli orari seguono l'allineamento
/// dell'orario (mezz'ora o 5 minuti), gli intervalli si spostano sempre liberamente.
private struct TimelineSegment: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let entry: TimetableEntry
    let badges: EntryBadges
    let roundsTop: Bool
    let roundsBottom: Bool
    let x: CGFloat
    let width: CGFloat
    /// Larghezza di una colonna-giorno.
    let dayWidth: CGFloat
    let dayIndex: Int
    let days: [Date]
    let hourHeight: CGFloat
    let day: Date
    let isDraft: Bool
    let isEditing: Bool
    let actions: TimetableActions

    @State private var move: CGSize = .zero
    @State private var resize: CGFloat = 0
    @State private var isLifted = false

    /// Angoli dei blocchi: ampi all'esterno, piccoli tra le ore di un gruppo (come le liste segmentate).
    /// In anteprima sono pillole morbide (anche tra le ore), che applicando si assestano con una molla.
    private var radius: CGFloat { entry.isBreak ? 10 : (isDraft ? Theme.radii.xl : Theme.radii.m) }
    private var innerRadius: CGFloat { isDraft && !entry.isBreak ? Theme.radii.l : Theme.radii.xs }

    private var step: Int { entry.isBreak ? 5 : model.timetable.alignment.dragStep }
    private var isAutomatic: Bool { !entry.isBreak && model.timetable.alignment == .automatic }

    /// Orari e giorno mentre si trascina (già allineati).
    private var preview: (start: Int, end: Int, dayShift: Int) {
        var start = entry.start
        var end = entry.end
        let moveMinutes = Double(move.height) / Double(hourHeight) * 60
        if abs(moveMinutes) >= Double(step) / 2 {
            start = TimeOfDay.snapped(entry.start + Int(moveMinutes.rounded()), step: step)
            start = min(max(0, start), 24 * 60 - entry.duration)
            end = start + entry.duration
        }
        let resizeMinutes = Double(resize) / Double(hourHeight) * 60
        if abs(resizeMinutes) >= Double(step) / 2 {
            var duration = entry.duration + Int(resizeMinutes.rounded())
            duration = isAutomatic ? (duration < 45 ? 30 : 60) : max(5, TimeOfDay.snapped(duration, step: 5))
            end = min(24 * 60, start + duration)
        }
        var shift = 0
        if days.count > 1, dayWidth > 0 {
            shift = Int((move.width / dayWidth).rounded())
            shift = min(max(shift, -dayIndex), days.count - 1 - dayIndex)
        }
        return (start, end, shift)
    }

    var body: some View {
        let preview = preview
        let tint = Theme.timetableColor(entry, store: model.timetable)
        // 2 punti di spazio sotto ogni blocco, anche tra le ore di un gruppo.
        let height = max(entry.isBreak ? 10 : 16, CGFloat(preview.end - preview.start) / 60 * hourHeight - 2)
        let dragging = move != .zero || resize != 0 || isLifted

        segment(tint: tint, start: preview.start, end: preview.end, height: height)
            .frame(width: width, height: height, alignment: .topLeading)
            .overlay(alignment: .bottom) {
                if canEdit { resizeHandle }
            }
            .scaleEffect(isLifted ? 1.02 : 1)
            .shadow(color: Theme.shadow.opacity(dragging ? 0.22 : (entry.isBreak ? 0.12 : 0)), radius: dragging ? 8 : 2, y: dragging ? 4 : 1)
            .overlay(alignment: .topLeading) {
                if dragging {
                    Text("\(TimeOfDay.string(preview.start))–\(TimeOfDay.string(preview.end))"
                         + (preview.dayShift != 0 ? " · \(days[dayIndex + preview.dayShift].it("EEE"))" : ""))
                        .font(.m3(11, weight: 700).monospacedDigit())
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background {
                            Capsule()
                                .fill(Theme.primary)
                                .shadow(color: Theme.shadow.opacity(0.2), radius: 4, y: 2)
                        }
                        .fixedSize()
                        .offset(x: 4, y: -24)
                }
            }
            // Tocchi e gesti vanno prima di `offset`: dopo, varrebbero per la posizione di partenza
            // (in cima alla colonna) e non per quella in cui l'evento è disegnato.
            .contentShape(.rect)
            .onTapGesture {
                if canEdit { actions.edit(entry) } else { actions.open(entry, day) }
            }
            .gesture(moveGesture)
            .offset(x: x + CGFloat(preview.dayShift) * dayWidth,
                    y: CGFloat(preview.start) / 60 * hourHeight)
            .zIndex(dragging ? 10 : 0)
            .transition(isDraft ? .draftBlock(index: entry.start / 60 % 12) : .opacity)
            .sensoryFeedback(.selection, trigger: preview.start)
            .sensoryFeedback(.impact(weight: .medium), trigger: isLifted) { _, lifted in lifted }
            .animation(Motion.spatialFast, value: preview.start)
            .animation(Motion.spatialFast, value: preview.end)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(entry.displayTitle), \(entry.timeRange)")
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func segment(tint: Color, start: Int, end: Int, height: CGFloat) -> some View {
        let top = roundsTop ? radius : innerRadius
        let bottom = roundsBottom ? radius : innerRadius
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top,
                                           style: .continuous)
        ZStack(alignment: .topLeading) {
            if entry.isBreak {
                // Come `.tt-seg.break` della versione web: righe diagonali sulla tinta.
                shape.fill(tint.mix(Theme.surfaceContainerLowest, isDraft ? 0.16 : 0.32))
                DiagonalStripes(spacing: 10).stroke(tint.opacity(0.25), lineWidth: 3).clipShape(shape)
            } else {
                // Blocco pieno nella tinta, come gli eventi di un calendario Material.
                shape.fill(tint.mix(Theme.surface, isDraft ? 0.3 : 0.36))
                if isDraft {
                    // L'onda di luce che scende lungo la giornata e l'onda sul bordo.
                    DraftSheen()
                        .clipShape(shape)
                        .transition(.opacity)
                    DraftWaveBar(amplitude: 2.5, color: tint)
                        .frame(width: 10)
                        .padding(.vertical, 8)
                        .padding(.leading, 5)
                        .frame(maxHeight: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
            }
            // Nei blocchi troppo bassi per una riga (un intervallo di 10 minuti nella settimana
            // dell'iPad) niente testo: la forma prendeva l'altezza della scritta e copriva il blocco dopo.
            if height >= 15 {
                HStack(alignment: .top, spacing: 0) {
                    label(start: start, end: end, height: height, tint: tint)
                        .padding(.leading, entry.isBreak ? 8 : (isDraft ? 18 : 10))
                        .padding(.trailing, 4)
                        .padding(.top, height >= 26 ? 4 : 1)
                    Spacer(minLength: 0)
                }
                .clipShape(shape)
            }
        }
        .frame(height: height, alignment: .topLeading)
        .overlay {
            if entry.isBreak {
                shape.strokeBorder(tint.opacity(0.6), lineWidth: 0.75)
            }
        }
    }

    @ViewBuilder
    private func label(start: Int, end: Int, height: CGFloat, tint: Color) -> some View {
        let time = "\(TimeOfDay.string(start))–\(TimeOfDay.string(end))"
        if height >= 34 {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(entry.displayTitle)
                        .font(.m3(12, weight: 650))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(height >= 70 ? 2 : 1)
                    Spacer(minLength: 0)
                    icons
                }
                Text([time, entry.room].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.m3(11).monospacedDigit())
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                if badges.isTest && height >= 52 {
                    Text("Verifica")
                        .font(.m3(11, weight: 750))
                        .foregroundStyle(Theme.primary)
                }
            }
        } else {
            // Eventi brevi: una riga sola; se non c'è posto per l'orario resta il nome.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(entry.displayTitle)
                        .font(.m3(12, weight: 650))
                        .foregroundStyle(Theme.ink)
                    Text(time)
                        .font(.m3(11).monospacedDigit())
                        .foregroundStyle(Theme.secondaryInk)
                    Spacer(minLength: 0)
                    icons
                }
                .fixedSize()
                Text(entry.displayTitle)
                    .font(.m3(12, weight: 650))
                    .foregroundStyle(Theme.ink)
            }
            .lineLimit(1)
        }
    }

    private var icons: some View {
        HStack(spacing: 3) {
            if badges.isTest {
                Icon("test", size: 14)
                    .foregroundStyle(Theme.primary)
            }
            // Nelle colonne strette (eventi affiancati) il nome ha la precedenza.
            if width >= 100 {
                if badges.hasNote { Icon("note", size: 14) }
                if badges.attachmentCount > 0 { Icon("paperclip", size: 14) }
            }
        }
        .foregroundStyle(Theme.secondaryInk)
    }

    private var canEdit: Bool { isEditing && !isDraft }

    /// Bordo inferiore: trascinandolo cambia la durata. In modifica ha una maniglia visibile.
    private var resizeHandle: some View {
        Color.clear
            .frame(height: 12)
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Theme.onSurface.opacity(0.35))
                    .frame(width: 22, height: 3)
                    .padding(.bottom, 3)
            }
            .contentShape(.rect)
            .gesture(resizeGesture)
    }

    // MARK: Gesti

    /// Su iPhone si tiene premuto e poi si trascina. Un riconoscitore di UIKit: quelli di SwiftUI,
    /// dentro lo scorrimento della giornata, perdevano contro lo scorrimento stesso.
    private var moveGesture: LongPressDragRecognizer {
        // In modifica basta una pressione breve: uno scorrimento rapido fa comunque scorrere la giornata.
        LongPressDragRecognizer(minimumDuration: 0.2, isEnabled: canEdit) {
            isLifted = true
        } onChanged: { translation in
            move = translation
        } onEnded: {
            // Premuto senza spostarlo: è un tocco un po' lungo, apre l'evento.
            let moved = abs(move.height) >= 4 || abs(move.width) >= 4
            commit()
            if !moved { actions.edit(entry) }
        }
    }

    private var resizeGesture: LongPressDragRecognizer {
        LongPressDragRecognizer(minimumDuration: 0.1, isEnabled: canEdit) {
            isLifted = true
        } onChanged: { translation in
            resize = translation.height
        } onEnded: {
            commit()
        }
    }

    private func commit() {
        let result = preview
        let weekday = days[dayIndex + result.dayShift].timetableWeekday
        withAnimation(Motion.spatial) {
            move = .zero
            resize = 0
            isLifted = false
            model.timetable.move(entry.id, weekday: weekday, start: result.start, end: result.end)
        }
    }
}

import UIKit


/// Tieni premuto e trascina: riporta lo spostamento del dito da quando la pressione è stata
/// riconosciuta. Mentre è attivo lo scorrimento della pagina resta fermo.
struct LongPressDragRecognizer: UIGestureRecognizerRepresentable {
    var minimumDuration: TimeInterval
    var isEnabled = true
    var onBegan: () -> Void
    var onChanged: (CGSize) -> Void
    var onEnded: () -> Void

    final class Coordinator {
        var start: CGPoint = .zero
        var isActive = false
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = minimumDuration
        recognizer.allowableMovement = 12
        recognizer.isEnabled = isEnabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let location = context.converter.location(in: .global)
        switch recognizer.state {
        case .began:
            context.coordinator.start = location
            context.coordinator.isActive = true
            onBegan()
        case .changed:
            let start = context.coordinator.start
            onChanged(CGSize(width: location.x - start.x, height: location.y - start.y))
        case .ended, .cancelled, .failed:
            guard context.coordinator.isActive else { return }
            context.coordinator.isActive = false
            onEnded()
        default:
            break
        }
    }
}
