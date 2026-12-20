import SwiftUI

/// Compiti, verifiche ed eventi dei prossimi giorni, come "Nei prossimi giorni" della Dashboard. Le
/// spunte dei compiti fatti passano all'iPhone e all'account BCW (`Preferences.completedHomework`).
struct AgendaPage: View {
    @Environment(AppModel.self) private var model
    /// Compiti spuntati mentre la pagina è aperta: restano in vista anche con "Nascondi i compiti fatti",
    /// così una spunta per sbaglio si toglie subito.
    @State private var keptVisible: Set<Int> = []

    /// Giorni mostrati, da oggi.
    private static let days = 14

    var body: some View {
        let preferences = model.preferences
        let today = Date().startOfDay
        let groups: [AgendaDay] = (0..<Self.days).compactMap { offset in
            let day = today.adding(days: offset)
            let events = model.events(on: day)
                .filter { event in
                    guard event.kind == .homework, preferences.hideCompletedHomework else { return true }
                    return !preferences.isCompleted(event) || keptVisible.contains(event.id)
                }
                .sorted { Self.order($0, $1) }
            return events.isEmpty ? nil : AgendaDay(day: day, events: events)
        }
        ScrollView {
            VStack(spacing: 6) {
                if groups.isEmpty {
                    if model.isRefreshing && model.lastUpdated == nil {
                        ProgressView().tint(Theme.primary).padding(.top, 30)
                    } else {
                        WatchEmptyState(icon: "checklist", title: "Niente in programma",
                                        message: "Nelle prossime due settimane non ci sono compiti né verifiche.",
                                        shape: .clover4Leaf)
                    }
                }
                ForEach(groups) { group in
                    WatchEyebrow(WatchDates.dayTitle(group.day, now: today), color: group.day == today ? Theme.primary : Theme.secondaryInk)
                        .padding(.top, group.day == groups.first?.day ? 0 : 6)
                    WatchListGroup {
                        ForEach(group.events) { event in
                            AgendaRow(event: event) {
                                keptVisible.insert(event.id)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Compiti")
        .watchPageBackground()
        .onDisappear { keptVisible = [] }
    }

    /// Verifiche, poi compiti, poi eventi; a parità, in ordine di ora.
    private static func order(_ a: AgendaEvent, _ b: AgendaEvent) -> Bool {
        func rank(_ kind: AgendaEvent.Kind) -> Int {
            switch kind {
            case .test: 0
            case .homework: 1
            case .event: 2
            }
        }
        return (rank(a.kind), a.begin) < (rank(b.kind), b.begin)
    }
}

private struct AgendaDay: Identifiable {
    let day: Date
    let events: [AgendaEvent]
    var id: Date { day }
}

/// Un compito (con la spunta), una verifica o un evento.
private struct AgendaRow: View {
    let event: AgendaEvent
    let toggled: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let done = event.kind == .homework && model.preferences.isCompleted(event)
        HStack(alignment: .top, spacing: 2) {
            if event.kind == .homework {
                Button {
                    toggled()
                    withAnimation(Motion.spatialFast) { model.preferences.toggleCompleted(event) }
                    if !done { Haptics.success() } else { Haptics.tap() }
                } label: {
                    Icon(done ? "checkCircleFill" : "circle", size: 24)
                        .foregroundStyle(done ? Theme.primary : Theme.secondaryInk)
                        // Larga quanto la forma degli altri eventi: i testi cominciano tutti alla stessa distanza.
                        .frame(width: 36, height: 40)
                        .contentShape(.rect)
                }
                .buttonStyle(.watchRow)
                .accessibilityLabel(done ? "Segna da fare" : "Segna come fatto")
                .padding(.leading, 2)
            }
            NavigationLink {
                AgendaEventDetail(event: event)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    if event.kind != .homework {
                        ShapeIcon(icon: event.kind == .test ? "test" : "calendar",
                                  shape: event.kind == .test ? .cookie6Sided : .circle,
                                  fill: event.kind == .test ? Theme.tertiaryContainer : Theme.secondaryContainer,
                                  ink: event.kind == .test ? Theme.onTertiaryContainer : Theme.onSecondaryContainer,
                                  size: 23)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.subjectName ?? event.title.nameCased)
                            .font(.m3(12, weight: 650))
                            .foregroundStyle(event.kind == .test ? Theme.tertiary : Theme.secondaryInk)
                            .lineLimit(4)
                        if !event.notes.isEmpty {
                            Text(event.notes)
                                .font(.m3(13))
                                .foregroundStyle(Theme.ink)
                                .strikethrough(done, color: Theme.secondaryInk)
                                .lineLimit(3)
                        }
                        if !event.isFullDay {
                            Text(event.timeDescription)
                                .font(.m3(11))
                                .foregroundStyle(Theme.secondaryInk)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, event.kind == .homework ? 0 : 9)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .contentShape(.rect)
            }
            .buttonStyle(.watchRow)
        }
        .opacity(done ? 0.6 : 1)
    }
}

/// Testo completo di un compito, di una verifica o di un evento.
struct AgendaEventDetail: View {
    let event: AgendaEvent
    @Environment(AppModel.self) private var model

    var body: some View {
        let done = event.kind == .homework && model.preferences.isCompleted(event)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(kindTitle)
                        .font(.m3(11, weight: 650))
                        .foregroundStyle(event.kind == .test ? Theme.tertiary : Theme.primary)
                    WordText(event.subjectName ?? event.title.nameCased, size: 17, rounded: true)
                        .foregroundStyle(Theme.ink)
                    PairText(first: event.day.longDay, second: event.timeDescription)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .padding(.horizontal, WatchMetrics.inset)
                if !event.notes.isEmpty {
                    Text(event.notes)
                        .font(.m3(14))
                        .foregroundStyle(Theme.ink)
                        .watchCard()
                }
                if !event.authorName.isEmpty {
                    WatchLabel(event.authorName.nameCased, icon: "person", size: 13)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .padding(.horizontal, WatchMetrics.inset)
                }
                if event.attachments > 0 {
                    WatchLabel("\(event.attachments) allegati su Classeviva", icon: "paperclip", size: 13)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .padding(.horizontal, WatchMetrics.inset)
                }
                if event.kind == .homework {
                    Button {
                        withAnimation(Motion.spatialFast) { model.preferences.toggleCompleted(event) }
                        if !done { Haptics.success() } else { Haptics.tap() }
                    } label: {
                        Text(done ? "Segna da fare" : "Segna come fatto")
                    }
                    .buttonStyle(done ? WatchFilledButtonStyle.watchTonal : WatchFilledButtonStyle.watchFilled)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(kindTitle)
        .watchBackground()
    }

    private var kindTitle: String {
        switch event.kind {
        case .homework: "Compito"
        case .test: "Verifica"
        case .event: "Evento"
        }
    }
}
