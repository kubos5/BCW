#if !APPSTORE
import SwiftUI

/// Impostazioni › Debug, parte di BCW Companion (richiesta dell'utente, dicembre 2026): stato e prova del
/// collegamento con l'Apple Watch, il dialogo dell'accesso con l'iPhone e le prove dell'orologio, comandate da
/// qui con `CompanionLink` (le stesse del menu di debug di BCW Companion). Solo sull'iPhone: l'iPad non si
/// abbina a un Apple Watch.
struct CompanionDebugSection: View {
    @Environment(OverlayHost.self) private var host: OverlayHost?
    @State private var notificationKind: NewsKind? = .grades

    private var link: CompanionLink { CompanionLink.shared }
    private var isInstalled: Bool { link.isWatchAppInstalled }

    var body: some View {
        ListGroup("BCW Companion", footer: "La risposta arriva solo con BCW Companion aperta sull'Apple Watch. Sincronizzando partono adesso impostazioni, colori del tema e orari.") {
            ValueRow("Apple Watch", value: watchStatus, icon: "watch")
            ValueRow("Ultimo contatto", value: link.lastReceived.map { $0.formatted(date: .abbreviated, time: .standard) } ?? "Mai",
                     icon: "schedule")
            ButtonRow("Prova il collegamento", icon: "link", subtitle: pingText) { link.debugPing() }
                .disabled(!isInstalled)
            ButtonRow("Sincronizza ora", icon: "refresh") {
                link.debugSyncNow()
                host?.showToast("Dati inviati all'Apple Watch", icon: "watch")
            }
            .disabled(!isInstalled)
            ButtonRow("Dialogo \"Accedere su Apple Watch?\"", icon: "userPlus",
                      subtitle: "Come se l'orologio avesse chiesto gli account") {
                link.debugShowAccountRequest()
            }
            // Per vedere la card di Impostazioni › Companion in ogni stato, anche senza un Apple Watch.
            SelectRow("Stato in Impostazioni › Companion", icon: "tune", selection: Bindable(DebugOverrides.shared).companion,
                      options: [(value: CompanionStatus?.none, title: "Quello vero", icon: nil)]
                          + CompanionStatus.allCases.map { (value: Optional($0), title: $0.title, icon: nil) })
        }
        .task(id: link.isReachable) { link.debugRequestStatus() }

        ListGroup("Prove su Apple Watch", footer: footer) {
            ToggleRow("Menu di debug sull'orologio", subtitle: "In fondo alle Impostazioni di BCW Companion", icon: "tune",
                      isOn: Binding(get: { state.menuVisible ?? false }, set: { on in change { $0.menuVisible = on } }))
                .opacity(rowOpacity)
            SelectRow("Adesso mostra", icon: "timer", selection: binding(\.scene),
                      options: DebugOverrides.NowScene.allCases.map { ($0.rawValue, $0.title, nil) })
                .opacity(rowOpacity)
            SelectRow("Build", icon: "workspacePremium", selection: binding(\.plus),
                      options: DebugOverrides.PlusState.allCases.map { ($0.rawValue, $0.title, nil) })
                .opacity(rowOpacity)
            SelectRow("Rete", icon: "wifiOff", selection: binding(\.network),
                      options: DebugOverrides.Network.allCases.map { ($0.rawValue, $0.title, nil) })
                .opacity(rowOpacity)
            ToggleRow("Ora simulata", subtitle: state.clockMinute.map { "L'orologio fa come se fossero le \(TimeOfDay.string($0))" }
                      ?? "Ora vera nell'orario", icon: "schedule",
                      isOn: Binding(get: { state.clockMinute != nil },
                                    set: { on in change { $0.clockMinute = on ? TimeOfDay.minutes(of: .now) : nil } }))
                .opacity(rowOpacity)
            if let minute = state.clockMinute {
                ListRow("Ora") {
                    FormIcon("clock")
                } trailing: {
                    TimeField(minutes: Binding(get: { minute }, set: { value in change { $0.clockMinute = value } }))
                }
            }
            ToggleRow("Lezione in corso nelle complicazioni", subtitle: "La prima lezione di oggi è iniziata da 20 minuti",
                      icon: "widgets", isOn: binding(\.widgetNowLesson))
                .opacity(rowOpacity)
            ButtonRow("Togli tutte le prove dell'orologio", icon: "x") {
                let menu = state.menuVisible
                link.debugApply(CompanionDebugState(menuVisible: menu))
            }
        }
        .disabled(!isInstalled)

        ListGroup("Comandi all'Apple Watch", footer: "La diagnostica non contiene nomi, credenziali né dati di Classeviva.") {
            ButtonRow("Aggiorna i dati", icon: "refresh") { command(.refresh, "Aggiornamento chiesto all'orologio") }
            ButtonRow("Ricarica le complicazioni", icon: "widgets") { command(.reloadWidgets, "Complicazioni in ricarica") }
            ButtonRow("Apri la demo", icon: "school") { command(.startDemo, "Demo aperta sull'orologio") }
            SelectRow("Notifica di prova", icon: "bell", selection: $notificationKind,
                      options: NewsKind.allCases.map { (value: Optional($0), title: $0.title, icon: Optional($0.icon)) }
                          + [(value: nil, title: "Promemoria", icon: "bell")])
                .opacity(rowOpacity)
            ButtonRow("Invia tra 5 secondi", icon: "send") {
                link.debugCommand(.testNotification, news: notificationKind)
                host?.showToast("Notifica chiesta all'orologio", icon: "bellActive")
            }
            if let report = link.watchReport {
                ListRow("Diagnostica", subtitle: report) {
                    FormIcon("info")
                } trailing: {
                    EmptyView()
                }
                ButtonRow("Copia la diagnostica dell'orologio", icon: "copy") {
                    Platform.copy(report)
                    host?.showToast("Diagnostica copiata", icon: "copy")
                }
            } else {
                ButtonRow("Chiedi la diagnostica", icon: "info") { command(.requestStatus, "Diagnostica chiesta all'orologio") }
            }
        }
        .disabled(!isInstalled)
    }

    // MARK: Stato

    /// Senza BCW Companion le voci sono spente. I pulsanti sbiadiscono da sé: sbiadire tutto il gruppo li
    /// rendeva illeggibili.
    private var rowOpacity: Double { isInstalled ? 1 : 0.5 }

    private var watchStatus: String {
        if !link.isActivated { return "Collegamento non attivo" }
        if !link.isPaired { return "Non abbinato" }
        if !isInstalled { return "BCW Companion non installata" }
        return link.isReachable ? "Raggiungibile" : "Non raggiungibile"
    }

    private var pingText: String? {
        switch link.ping {
        case .none: nil
        case .waiting: "In attesa della risposta…"
        case .answered(let milliseconds): "Risposta in \(milliseconds) ms"
        case .failed: "Nessuna risposta: apri BCW Companion e riprova"
        }
    }

    private var footer: String {
        if !isInstalled { return "Serve BCW Companion installata su un Apple Watch abbinato." }
        if link.watchDebug == nil { return "Le prove attive si leggono aprendo BCW Companion sull'orologio." }
        return link.isReachable ? "Le stesse del menu di debug dell'orologio: cambiano subito."
            : "Le modifiche arrivano alla prossima apertura di BCW Companion."
    }

    // MARK: Prove dell'orologio

    private var state: CompanionDebugState { link.watchDebug ?? CompanionDebugState() }

    private func change(_ edit: (inout CompanionDebugState) -> Void) {
        var state = state
        edit(&state)
        withAnimation(Motion.spatial) { link.debugApply(state) }
    }

    private func binding<Value>(_ path: WritableKeyPath<CompanionDebugState, Value>) -> Binding<Value> {
        Binding(get: { state[keyPath: path] }, set: { value in change { $0[keyPath: path] = value } })
    }

    private func command(_ action: CompanionDebugMessage.Action, _ message: String) {
        link.debugCommand(action)
        host?.showToast(message, icon: "watch")
    }
}
#endif
