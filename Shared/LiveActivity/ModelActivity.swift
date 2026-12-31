import ActivityKit
import AppIntents
import Foundation

/// Attività in diretta del download di Gemma 4 (5.0, come la notifica di BCW per Android): a che punto è anche fuori da BCW,
/// con "Sospendi" e "Ferma". Comune all'app, che la avvia e la aggiorna (`GemmaActivity`), e all'estensione dei widget,
/// che la disegna (`ModelActivityViews.swift`).
nonisolated struct ModelActivityAttributes: ActivityAttributes {
    typealias ContentState = ModelActivityState
}

/// Contenuto dell'attività. Il download lo fa iOS, che non risveglia BCW a ogni passo: con BCW sospesa la barra e il tempo che
/// manca vanno avanti da soli alla velocità misurata prima (`estimate`), e BCW torna a dire com'è andata quando iOS la riapre
/// (finito o non riuscito).
nonisolated struct ModelActivityState: Codable, Hashable, Sendable {
    enum Phase: String, Codable, Sendable, CaseIterable {
        /// `waiting`: aspetta la rete, o il Wi-Fi. `checking`: scaricato tutto, si controlla che sia intero.
        case downloading, waiting, checking, paused, ready, failed
    }

    /// Quando sarebbe cominciato e quando finirà il download, alla velocità di adesso.
    struct Estimate: Codable, Hashable, Sendable {
        /// Fin dove arriva la barra alla fine della stima: piena la fa solo il download finito davvero.
        static let limit = 0.97

        var start: Date
        var end: Date

        /// `speed` in byte al secondo.
        init?(bytes: Int64, total: Int64, speed: Double, now: Date = Date()) {
            guard speed > 0, bytes < total else { return nil }
            start = now.addingTimeInterval(-Double(bytes) / speed)
            end = now.addingTimeInterval(Double(total - bytes) / speed)
        }

        /// L'intervallo della barra.
        var interval: ClosedRange<Date> { start...start.addingTimeInterval(max(1, end.timeIntervalSince(start) / Self.limit)) }
    }

    var phase: Phase
    var title: String
    var detail: String
    /// La parte già scaricata (da 0 a 1).
    var progress: Double
    var estimate: Estimate?
    var theme: TimetableActivityTheme
}

/// I pulsanti dell'attività: iOS li esegue nel processo di BCW, avviandola in secondo piano se serve. "Riprendi" e "Riprova"
/// invece aprono BCW (`DeepLink.model`): un download chiesto in secondo piano iOS lo rimanda a quando gli conviene.
enum ModelDownloadActions {
    enum Action { case pause, stop }

    /// Lo mette l'app (`SmartAssistant`).
    static var handler: ((Action) async -> Void)?

    static func perform(_ action: Action) async {
        for _ in 0..<30 where handler == nil { try? await Task.sleep(for: .milliseconds(100)) }
        await handler?(action)
    }
}

nonisolated struct PauseModelDownloadIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Sospendi il download di Gemma 4"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await ModelDownloadActions.perform(.pause)
        return .result()
    }
}

nonisolated struct StopModelDownloadIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ferma il download di Gemma 4"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await ModelDownloadActions.perform(.stop)
        return .result()
    }
}
