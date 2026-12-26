import Foundation
import FoundationModels
import Observation

/// Il modello di Apple Intelligence, che gli iPhone e gli iPad recenti hanno già. Il testo non esce dal dispositivo:
/// quello che lavora sui server di Apple (Private Cloud Compute) BCW non lo usa (scelta dell'utente).
@Observable
final class AppleModel: TextGenerator {
    enum State {
        /// Il dispositivo non ha Apple Intelligence.
        case unsupported
        /// Ce l'ha, ma è spenta nelle Impostazioni di iOS.
        case turnedOff
        /// iOS la sta ancora scaricando.
        case preparing
        case ready
    }

    let isRemote = false
    @ObservationIgnored private let onReady: () -> Void

    init(onReady: @escaping () -> Void) {
        self.onReady = onReady
        follow()
    }

    /// Lo dice iOS, e può cambiare da un momento all'altro.
    var state: State {
        #if DEBUG
        if let forced = Self.forcedState { return forced }
        #endif
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: return model.supportsLocale(Locale(identifier: "it_IT")) ? .ready : .unsupported
        case .unavailable(.appleIntelligenceNotEnabled): return .turnedOff
        case .unavailable(.modelNotReady): return .preparing
        default: return .unsupported
        }
    }

    var isSupported: Bool { state != .unsupported }

    #if DEBUG
    /// Per le prove: `-BCWAppleModel unsupported|turnedOff|preparing|ready`.
    private static let forcedState: State? = switch UserDefaults.standard.string(forKey: "BCWAppleModel") {
    case "unsupported": .unsupported
    case "turnedOff": .turnedOff
    case "preparing": .preparing
    case "ready": .ready
    default: nil
    }
    #endif

    /// Quando iOS ha finito di prepararlo, si può cominciare.
    private func follow() {
        let before = state
        withObservationTracking { _ = state } onChange: { [weak self] in
            // Qui il valore non è ancora cambiato: si rilegge al giro dopo.
            Task { @MainActor [weak self] in
                guard let self else { return }
                if before != .ready, self.state == .ready { self.onReady() }
                self.follow()
            }
        }
    }

    // MARK: Usare

    /// Apple cambia il modello con gli aggiornamenti di iOS: le risposte di quello di prima non valgono più.
    let id: String = {
        if #available(iOS 27, *) { return "apple-\(SystemLanguageModel.default.variant.displayName)" }
        if #available(iOS 26.4, *) { return "apple-2.1" }
        return "apple-2"
    }()

    /// Nei testi di scuola ci sono guerre, malattie e violenza: con le protezioni di serie il modello li rifiuta. Queste
    /// sono quelle di Apple per chi deve leggere o riscrivere testi di altri.
    private let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)

    func generate(_ prompt: String, maximumTokens: Int) async throws -> String {
        switch state {
        case .ready: break
        case .preparing: throw EngineError("Apple Intelligence non è ancora pronta: iOS la sta preparando.")
        case .turnedOff: throw EngineError("Apple Intelligence è spenta nelle Impostazioni di iOS.")
        case .unsupported: throw EngineError("Questo dispositivo non ha Apple Intelligence.")
        }
        let tuning = SmartDebug.tuning
        let options = if tuning[.topK] == 1 || tuning[.temperature] == 0 {
            GenerationOptions(samplingMode: .greedy, maximumResponseTokens: maximumTokens)
        } else {
            GenerationOptions(samplingMode: .random(top: tuning[.topK]), temperature: Double(tuning[.temperature]) / 10, maximumResponseTokens: maximumTokens)
        }
        do {
            // Una sessione per domanda: con una sola le domande di prima riempirebbero il contesto.
            return try await LanguageModelSession(model: model).respond(to: prompt, options: options).content
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw Self.engineError(error)
        }
    }

    private static func engineError(_ error: Error) -> EngineError {
        let refused = EngineError("Il modello di Apple non vuole rispondere su questi testi.", isAboutText: true)
        let tooLong = EngineError("La domanda è troppo lunga per il modello di Apple.", isAboutText: true)
        let busy = EngineError("Il modello di Apple è occupato: BCW riproverà più tardi.")
        let other = EngineError("Il modello di Apple non ha risposto.")
        if #available(iOS 27, *), let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal: return refused
            case .contextSizeExceeded: return tooLong
            case .rateLimited: return busy
            default: return other
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: return refused
            case .exceededContextWindowSize: return tooLong
            case .rateLimited, .concurrentRequests: return busy
            default: return other
            }
        }
        return other
    }
}
