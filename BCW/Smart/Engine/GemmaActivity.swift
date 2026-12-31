import ActivityKit
import UIKit
import UserNotifications

/// Il download di Gemma fuori da BCW: un'attività in diretta (`ModelActivityAttributes`) che parte con il download e, quando
/// finisce o non riesce, un avviso. Come la notifica di BCW per Android.
///
/// iOS scarica con BCW sospesa e non la risveglia a ogni passo: gli aggiornamenti veri arrivano finché BCW gira, poi la barra
/// va avanti con l'ultima velocità misurata (`ModelActivityState.Estimate`) finché iOS non riapre BCW a download finito.
final class GemmaActivity {
    private typealias ModelActivity = Activity<ModelActivityAttributes>
    private static let notificationID = "bcw.gemma"
    /// Tempo minimo tra due aggiornamenti della stessa fase.
    private static let interval: TimeInterval = 4

    private var state: GemmaModel.State = .missing
    /// I byte arrivati negli ultimi secondi, per la velocità.
    private var samples: [(date: Date, bytes: Int64)] = []
    private var shown: (state: ModelActivityState, date: Date)?
    /// L'utente ha avviato il download da BCW e l'attività non c'è ancora. Tolta dalla schermata di blocco non torna.
    private var isRequested = false
    private var last: Task<Void, Never>?
    /// Tiene sveglia BCW appena uscita (`keepMeasuring`).
    private var measuring: Task<Void, Never>?
    #if DEBUG
    /// Lo stato è finto (`startSample`): anche finito resta, mentre all'avvio BCW diventa attiva.
    private var isSample = false
    #endif

    init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keepMeasuring() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameActive() }
        }
    }

    // MARK: Che cosa succede

    /// L'utente avvia o riprende il download, con BCW aperta: solo da lì iOS lascia avviare un'attività.
    func start() {
        isRequested = true
        samples = []
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }

    /// `outside`: sospeso dall'attività, dove resta il pulsante per riprendere. Sospeso da BCW si vede già lì.
    func follow(_ state: GemmaModel.State, outside: Bool = false) {
        self.state = state
        measure()
        switch state {
        case .missing: close()
        case .paused: if outside || shown?.state.phase == .paused || running?.content.state.phase == .paused { show() } else { close() }
        case .downloading, .waiting, .checking: show()
        case .ready, .failed: finish()
        }
    }

    /// All'avvio di BCW: ciò che è rimasto di un download finito o fermato mentre era chiusa.
    func tidy(_ state: GemmaModel.State) {
        self.state = state
        if case .paused = state, running?.content.state.phase == .paused { return }
        if running != nil { close() }
    }

    /// Aspetta che gli aggiornamenti in corso siano arrivati a iOS, che poi può sospendere BCW.
    func settle() async { await last?.value }

    private func refresh() {
        switch state {
        case .downloading, .waiting, .checking: show(force: true)
        default: break
        }
    }

    /// Uscendo da BCW nei primi secondi la velocità misurata è ancora quella della partenza, molto più bassa, e da sospesa non
    /// si corregge più ("ancora circa 30 minuti" per un download di pochi): BCW misura ancora un po', poi dà l'ultima stima.
    private func keepMeasuring() {
        refresh()
        guard case .downloading = state else { return }
        let background = BackgroundActivity(name: "Velocità del download di Gemma")
        measuring?.cancel()
        measuring = Task {
            defer { background.end() }
            for _ in 0..<4 {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard case .downloading = state else { return }
                refresh()
            }
            await settle()
        }
    }

    private func becameActive() {
        measuring?.cancel()
        if isRequested { return show(force: true) }
        #if DEBUG
        if isSample { return }
        #endif
        guard shown?.state.phase == .ready || shown?.state.phase == .failed else { return }
        close()
    }

    // MARK: Aggiornamenti

    private var running: ModelActivity? {
        ModelActivity.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    /// Uno alla volta e in ordine.
    private func enqueue(_ work: @escaping () async -> Void) {
        let previous = last
        let background = BackgroundActivity(name: "Download di Gemma")
        last = Task {
            await previous?.value
            await work()
            background.end()
        }
    }

    private func show(force: Bool = false) {
        guard isRequested || running != nil, force || isWorthShowing else { return }
        let content = content()
        shown = (content.state, .now)
        enqueue { [self] in
            let requested = isRequested
            isRequested = false
            if let running { return await running.update(content) }
            guard requested else { return }
            do {
                _ = try ModelActivity.request(attributes: ModelActivityAttributes(), content: content, pushType: nil)
            } catch {
                // BCW si sta ancora aprendo ("Riprendi" dall'attività, con BCW chiusa): si riprova appena è attiva.
                if case ActivityAuthorizationError.visibility = error { isRequested = true }
                log("non richiesta: \(error)")
            }
        }
        log("\(content.state.phase.rawValue) \(Int(content.state.progress * 100))%\(content.state.estimate.map { ", fine \($0.end)" } ?? "")")
    }

    /// La fase è cambiata, o la stima si è spostata abbastanza da vedersi.
    private var isWorthShowing: Bool {
        guard let last = shown, last.state.phase == phase, phase == .downloading else { return true }
        guard -last.date.timeIntervalSinceNow >= Self.interval else { return false }
        guard let estimate, let before = last.state.estimate else {
            return (estimate == nil) != (last.state.estimate == nil) || abs(progress - last.state.progress) > 0.02
        }
        return abs(estimate.end.timeIntervalSince(before.end)) > max(5, estimate.end.timeIntervalSinceNow * 0.1)
    }

    private func close() {
        isRequested = false
        shown = nil
        enqueue { for activity in ModelActivity.activities { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    private func finish() {
        // In BCW si vede già.
        guard UIApplication.shared.applicationState != .active else { return close() }
        isRequested = false
        let content = content()
        shown = (content.state, .now)
        log(content.state.phase.rawValue)
        enqueue { [self] in
            let (title, detail) = (content.state.title, content.state.detail)
            guard let running else { return await notify(title: title, detail: detail) }
            await running.update(content, alertConfiguration: AlertConfiguration(title: LocalizedStringResource(stringLiteral: title),
                                                                                body: LocalizedStringResource(stringLiteral: detail), sound: .default))
            // Chiudendola subito la Dynamic Island non farebbe in tempo a mostrarla; nella schermata di blocco poi resta.
            try? await Task.sleep(for: .seconds(4))
            guard shown?.state == content.state else { return }
            await running.end(content, dismissalPolicy: .default)
        }
    }

    /// Senza l'attività (tolta dall'utente, o spenta nelle Impostazioni di iOS) una notifica, se BCW ha già il permesso.
    private func notify(title: String, detail: String) async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = detail
        content.sound = .default
        content.userInfo = [NotificationPresenter.linkKey: DeepLink.model(resumes: false).url.absoluteString]
        try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil))
    }

    // MARK: Velocità

    private func measure() {
        guard case .downloading(let progress) = state else { return samples = [] }
        let now = Date.now
        let bytes = Int64(progress * Double(GemmaFiles.bytes))
        if let last = samples.last {
            if bytes < last.bytes { samples = [] } else if now.timeIntervalSince(last.date) < 0.5 { return }
        }
        samples.append((now, bytes))
        samples.removeAll { now.timeIntervalSince($0.date) > 15 }
    }

    private var estimate: ModelActivityState.Estimate? {
        guard case .downloading = state, let first = samples.first, let last = samples.last else { return nil }
        let time = last.date.timeIntervalSince(first.date)
        guard time >= 2 else { return nil }
        return ModelActivityState.Estimate(bytes: last.bytes, total: GemmaFiles.bytes, speed: Double(last.bytes - first.bytes) / time)
    }

    // MARK: Contenuto

    private var phase: ModelActivityState.Phase {
        switch state {
        case .downloading: .downloading
        case .waiting, .missing: .waiting
        case .checking: .checking
        case .paused: .paused
        case .ready: .ready
        case .failed: .failed
        }
    }

    private var progress: Double {
        switch state {
        case .downloading(let progress), .waiting(let progress, _), .paused(let progress): progress
        case .checking, .ready: 1
        case .missing, .failed: 0
        }
    }

    private func content() -> ActivityContent<ModelActivityState> {
        let estimate = estimate
        let (title, detail) = Self.text(state)
        return ActivityContent(state: ModelActivityState(phase: phase, title: title, detail: detail, progress: progress, estimate: estimate,
                                                         theme: TimetableActivityTheme(WidgetExporter.themeSnapshot())),
                               staleDate: estimate?.end)
    }

    private static func text(_ state: GemmaModel.State) -> (title: String, detail: String) {
        let total = ModelSize.text(GemmaFiles.bytes)
        func amount(_ progress: Double) -> String { "\(ModelSize.text(Int64(progress * Double(GemmaFiles.bytes)))) di \(total)" }
        return switch state {
        case .missing: ("Gemma 4", total)
        case .downloading: ("Scarico Gemma 4", "\(total), puoi uscire da BCW")
        case let .waiting(progress, needsWifi):
            (needsWifi ? "Gemma 4 aspetta il Wi-Fi" : "Download in attesa", "\(amount(progress)), riparte appena può")
        case .checking: ("Controllo Gemma 4", "Ci vuole meno di un minuto")
        case .paused(let progress): ("Download sospeso", "\(amount(progress)), riprendi quando vuoi")
        case .ready: ("Gemma 4 è pronto", "Funziona anche senza connessione")
        case .failed(let message): ("Gemma 4 non si è scaricato", message)
        }
    }

    private func log(_ message: @autoclosure () -> String) {
        #if DEBUG
        print("BCW-GEMMA attività: \(message())")
        #endif
    }
}

#if DEBUG || !APPSTORE
extension GemmaActivity {
    /// Uno stato finto con la sua stima, per la galleria dei widget e per `-BCWGemmaActivity YES`.
    private func pretend(_ state: GemmaModel.State) {
        self.state = state
        guard case .downloading(let progress) = state else { return }
        let bytes = Int64(progress * Double(GemmaFiles.bytes))
        samples = [(.now.addingTimeInterval(-10), bytes - 30_000_000), (.now, bytes)]
    }

    static func sample(_ state: GemmaModel.State) -> ModelActivityState {
        let activity = GemmaActivity()
        activity.pretend(state)
        return activity.content().state
    }

    #if DEBUG
    /// Avvia l'attività vera con lo stato finto di `-BCWGemma`: i pulsanti agiscono sul download vero, che non c'è.
    func startSample(_ state: GemmaModel.State) {
        pretend(state)
        isSample = true
        isRequested = true
        show(force: true)
    }
    #endif
}
#endif
