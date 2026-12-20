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

    /// L'evento in corso a un certo istante: una lezione (ore uguali di seguito unite) o un intervallo
    /// dell'orario. `nil` prima e dopo le lezioni e nelle ore libere.
    static func currentEvent(at now: Date, model: AppModel) -> TimetableActivityPhase? {
        guard let plan = plan(for: now, model: model) else { return nil }
        return plan.phases.first { phase in
            guard phase.kind == .lesson || (phase.kind == .pause && phase.breakID != nil) else { return false }
            return phase.start <= now && now < phase.end
        }
    }

    static func color(_ tint: WidgetSnapshot.Tint) -> Color { Color(hex: tint.dark) }

    static let breakColor = Color(hex: TimetableTint.breakTint.dark)
}

/// Prima pagina: solo l'evento in corso, con il tempo che manca dentro l'anello di avanzamento, tutto in
/// una schermata senza scorrere (richiesta dell'utente, dicembre 2026). Senza eventi in corso lo dice e
/// basta: il resto della giornata sta nella pagina Orario.
struct NowPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Gli eventi cominciano e finiscono all'inizio di un minuto: basta ricalcolare ogni minuto.
        // Anello e tempo che manca si aggiornano da soli.
        TimelineView(schedule) { context in
            let offset = clockOffset
            Group {
                if let event = currentEvent(at: context.date.addingTimeInterval(offset)) {
                    // Senza il titolo, che sta su una riga sotto l'ora: l'anello comincia da lì.
                    CurrentEventView(event: event, clockOffset: offset)
                        .navigationTitle("")
                } else {
                    WatchEmptyState(icon: "timetable", title: "Nessun evento al momento", shape: .sunny)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .watchPageBackground()
                        .navigationTitle("Adesso")
                }
            }
        }
    }

    private func currentEvent(at now: Date) -> TimetableActivityPhase? {
        #if !APPSTORE
        // Menu di debug: un evento finto al posto di quello vero.
        if DebugOverrides.shared.scene != .automatic {
            return DebugOverrides.shared.sceneEvent(at: now)
        }
        #endif
        return WatchTimetable.currentEvent(at: now, model: model)
    }

    /// Menu di debug: differenza tra l'ora simulata e quella vera (0 con l'ora vera).
    private var clockOffset: TimeInterval {
        #if !APPSTORE
        return DebugOverrides.shared.clockOffset ?? 0
        #else
        return 0
        #endif
    }

    /// Ogni minuto; con l'ora simulata o un evento finto, che non cominciano a un minuto intero, ogni secondo.
    private var schedule: NowSchedule {
        #if !APPSTORE
        if clockOffset != 0 || DebugOverrides.shared.scene != .automatic { return NowSchedule(step: 1) }
        #endif
        return NowSchedule(step: 60)
    }
}

/// Aggiornamenti all'inizio di ogni passo (minuto o secondo).
private struct NowSchedule: TimelineSchedule {
    let step: TimeInterval

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let first = (startDate.timeIntervalSinceReferenceDate / step).rounded(.down) * step
        var index = 0.0
        return AnyIterator {
            defer { index += 1 }
            return Date(timeIntervalSinceReferenceDate: first + index * step)
        }
    }
}

/// L'evento in corso: anello con il tempo che manca, nome, orario, aula e docente.
private struct CurrentEventView: View {
    let event: TimetableActivityPhase
    /// Ora simulata meno ora vera (menu di debug): i testi del tempo del sistema seguono l'ora vera.
    let clockOffset: TimeInterval
    @Environment(AppModel.self) private var model

    private var isBreak: Bool { event.kind == .pause }
    private var tint: Color {
        isBreak ? WatchTimetable.breakColor : event.lesson.map { WatchTimetable.color($0.tint) } ?? Theme.primary
    }

    var body: some View {
        // L'anello più grande con cui ci sta tutto: la pagina non scorre, neanche sui 40 mm. Se non basta si
        // rinuncia al docente, poi alla forma con l'iniziale (nome più piccolo, fino a tre righe); per ultimo il
        // nome si stringe su due righe. Prima sui 40 mm "Lingua e cultura straniera (inglese)" veniva troncato.
        ViewThatFits(in: .vertical) {
            ForEach([128, 120, 112, 104, 96, 88], id: \.self) { layout(.full, ring: $0) }
            ForEach([104, 96, 88, 80], id: \.self) { layout(.noTeacher, ring: $0) }
            ForEach([104, 96, 88, 84, 80, 76], id: \.self) { layout(.compact, ring: $0) }
            ForEach([88, 84, 80, 76], id: \.self) { layout(.tight, ring: $0) }
        }
        .padding(.top, WatchScreen.isSmall ? 29 : 36)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Il contenuto è al centro, lontano dagli angoli: si può usare anche la zona in basso e, in alto,
        // quella del titolo (che qui non c'è) fin sotto l'ora.
        .ignoresSafeArea(edges: .vertical)
        .watchPageBackground(tint.opacity(0.9))
    }

    private enum Detail {
        case full, noTeacher, compact, tight

        var hasShape: Bool { self == .full || self == .noTeacher }
    }

    private func layout(_ detail: Detail, ring size: CGFloat) -> some View {
        eventLink {
            VStack(spacing: detail.hasShape ? 6 : 4) {
                RemainingTimeRing(start: event.start.addingTimeInterval(-clockOffset),
                                  end: event.end.addingTimeInterval(-clockOffset), tint: tint, size: size)
                details(detail)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
    }

    private func details(_ detail: Detail) -> some View {
        VStack(spacing: detail.hasShape ? 3 : 2) {
            if !detail.hasShape {
                WordText(title, size: 15, rounded: true)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(detail == .compact ? 3 : 2)
                    .minimumScaleFactor(detail == .compact ? 1 : 0.75)
                    .multilineTextAlignment(.center)
            } else {
                HStack(spacing: 6) {
                    if isBreak {
                        ShapeIcon(icon: "coffee", shape: .cookie6Sided, fill: tint, ink: .black, size: 24)
                    } else {
                        ShapeBadge(text: title.initialLetter, shape: .cookie9Sided, fill: tint, size: 24)
                    }
                    WordText(title, size: 17, rounded: true)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            timeAndRoom(marksTest: isTest && !detail.hasShape)
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
            if detail == .full, !isBreak, let teacher = event.lesson?.teacher, !teacher.isEmpty {
                Text(teacher)
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if isTest, detail.hasShape {
                WatchChip(text: "Verifica", icon: "test", fill: Theme.tertiaryContainer, ink: Theme.onTertiaryContainer)
                    .padding(.top, 1)
            }
        }
        // I testi in basso stanno vicino agli angoli dello schermo.
        .padding(.horizontal, WatchMetrics.inset)
    }

    /// Orario e aula su una riga o, se non ci stanno, su due. Senza posto per la pillola "Verifica" c'è la sua
    /// icona prima dell'orario.
    private func timeAndRoom(marksTest: Bool) -> some View {
        let time = "\(WatchDates.time(event.start))–\(WatchDates.time(event.end))"
        let room = isBreak ? "" : event.lesson?.room ?? ""
        func line(_ text: String) -> some View {
            HStack(spacing: 4) {
                if marksTest {
                    Icon("test", size: 12)
                        .foregroundStyle(Theme.tertiary)
                        .accessibilityLabel("Verifica")
                }
                Text(text).lineLimit(1)
            }
        }
        return ViewThatFits(in: .horizontal) {
            line(room.isEmpty ? time : "\(time) · \(room)")
            VStack(spacing: 0) {
                line(time)
                if !room.isEmpty { Text(room).lineLimit(1) }
            }
        }
    }

    private var isTest: Bool { !isBreak && event.lesson?.isTest == true }

    private var title: String {
        isBreak ? event.title ?? "Intervallo" : event.lesson?.title ?? "Lezione"
    }

    /// Tutta la pagina apre il dettaglio della lezione.
    @ViewBuilder
    private func eventLink(@ViewBuilder label: () -> some View) -> some View {
        if !isBreak, let id = event.lesson?.eventID.flatMap(UUID.init(uuidString:)), let entry = model.timetable.entry(id: id) {
            NavigationLink {
                WatchEntryDetail(entry: entry, day: BCWShared.calendar.startOfDay(for: event.start))
            } label: {
                label()
            }
            .buttonStyle(.watchRow)
        } else {
            label()
        }
    }
}

/// Anello di avanzamento con "Ancora" e il tempo che manca. Le misure dei testi dipendono da quella
/// dell'anello: nel cerchio interno una riga fuori dal centro ha meno posto, quindi l'etichetta, più in
/// alto, è corta e piccola (prima "Finisce tra" arrivava quasi a toccare l'anello).
private struct RemainingTimeRing: View {
    let start: Date
    let end: Date
    let tint: Color
    let size: CGFloat

    private var lineWidth: CGFloat { (size * 0.075).rounded() }
    /// Raggio dello spazio dentro l'anello (`RingShape`: margine di 3 punti e onda).
    private var innerRadius: CGFloat { size / 2 - lineWidth - 3 - min(3, size / 40) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let total = max(end.timeIntervalSince(start), 1)
            ZStack {
                WatchRing(progress: context.date.timeIntervalSince(start) / total, color: tint,
                          track: tint.opacity(0.25), lineWidth: lineWidth)
                VStack(spacing: -1) {
                    Text("ANCORA")
                        .font(.m3(max(8.5, size * 0.09), weight: 650))
                        .tracking(0.5)
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: innerRadius * 1.5)
                    Text(timerInterval: min(Date.now, end)...max(end, .now), countsDown: true)
                        .font(.numeral(size * 0.22))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: innerRadius * 1.66)
                }
                // L'etichetta pesa meno delle cifre: così il tempo resta al centro del cerchio.
                .offset(y: -size * 0.025)
            }
            .frame(width: size, height: size)
        }
        .accessibilityElement(children: .combine)
    }
}
