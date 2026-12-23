import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Il servizio scelto dall'utente: indirizzo, modello e chiave. La chiave sta solo nel Portachiavi.
nonisolated struct CloudSettings: Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var address = ""
    var model = ""
    var key = ""

    /// L'indirizzo delle API fino a `/v1`, qualunque parte ne abbia incollato l'utente; solo https, perché c'è la chiave.
    var base: URL? { Self.base(address) }
    var isComplete: Bool { base != nil && !model.trimmed.isEmpty && !key.trimmed.isEmpty }
    var host: String { base?.host() ?? address }
    var trimmed: CloudSettings { CloudSettings(address: address.trimmed, model: model.trimmed, key: key.trimmed) }

    // La chiave non finisce mai in un messaggio.
    var description: String { "CloudSettings(\(address), \(model))" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: ["address": address, "model": model]) }

    static func base(_ address: String) -> URL? {
        var text = address.trimmed
        func dropSlashes() { while text.hasSuffix("/") { text.removeLast() } }
        dropSlashes()
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        for suffix in ["/chat/completions", "/models"] where text.hasSuffix(suffix) { text.removeLast(suffix.count) }
        dropSlashes()
        guard let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil, parts.query == nil,
              parts.fragment == nil, parts.host?.contains(".") == true else { return nil }
        return parts.url
    }
}

private nonisolated extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Un servizio con le API compatibili con quelle di OpenAI (`/chat/completions`), con la chiave dell'utente. BCW parla
/// direttamente con quel servizio: nessun testo e nessuna chiave passa da un server di BCW.
final class CloudModel: TextGenerator {
    private let settings: CloudSettings
    var id: String { "cloud-\(settings.host)-\(settings.model)" }
    let isRemote = true

    init(_ settings: CloudSettings) { self.settings = settings }

    func generate(_ prompt: String, maximumTokens: Int) async throws -> String {
        var answer = try await send(prompt, maximumTokens: maximumTokens)
        // I modelli che ragionano rifiutano temperatura e limite: si riprova senza.
        if answer.status == 400 { answer = try await send(prompt, maximumTokens: nil) }
        guard answer.status == 200 else { throw EngineError(Self.message(answer.status, host: settings.host)) }
        guard let text = Self.read(answer.body) else { throw EngineError("\(settings.host) ha risposto in un modo che BCW non capisce: controlla l'indirizzo.") }
        return text
    }

    private func send(_ prompt: String, maximumTokens: Int?) async throws -> (status: Int, body: Data) {
        guard let base = settings.base else { throw EngineError("L'indirizzo del servizio non è valido.") }
        let key = settings.key.trimmingCharacters(in: .whitespacesAndNewlines)
        // Una chiave con caratteri che non possono stare in un'intestazione.
        guard !key.isEmpty, key.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }) else { throw EngineError("La chiave non è valida.") }
        var request = URLRequest(url: base.appending(path: "chat/completions"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.body(model: settings.model.trimmingCharacters(in: .whitespacesAndNewlines), prompt: prompt, maximumTokens: maximumTokens)
        do {
            let (data, response) = try await Self.session.data(for: request, delegate: NoRedirects())
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw EngineError("\(settings.host) non risponde: controlla la connessione e l'indirizzo.")
        }
    }

    /// Senza cache né cookie: domande e risposte non restano sul disco.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 45
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration)
    }()

    /// Niente reindirizzamenti: la chiave va solo all'indirizzo scritto dall'utente.
    private nonisolated final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    /// `maximumTokens` vuoto: solo modello e domanda.
    static func body(model: String, prompt: String, maximumTokens: Int?) -> Data {
        struct Message: Encodable { let role = "user"; let content: String }
        struct Body: Encodable { let model: String; let messages: [Message]; var temperature: Double?; var top_p: Double?; var max_tokens: Int? }
        var body = Body(model: model, messages: [Message(content: prompt)])
        if let maximumTokens {
            let tuning = SmartDebug.tuning
            body.temperature = Double(tuning[.temperature]) / 10
            if tuning[.topP] != SmartValue.topP.defaultValue { body.top_p = Double(tuning[.topP]) / 10 }
            body.max_tokens = maximumTokens
        }
        return (try? JSONEncoder().encode(body)) ?? Data()
    }

    static func read(_ body: Data) -> String? {
        struct Answer: Decodable {
            struct Choice: Decodable { let message: Message }
            struct Message: Decodable { let content: String }
            let choices: [Choice]
        }
        return (try? JSONDecoder().decode(Answer.self, from: body))?.choices.first?.message.content
    }

    static func message(_ status: Int, host: String) -> String {
        switch status {
        case 401, 403: "\(host) non accetta la chiave."
        case 404: "\(host) non conosce questo modello, o l'indirizzo non è quello delle API."
        case 402: "\(host) chiede di ricaricare il credito."
        case 429: "Hai raggiunto il limite di richieste di \(host): riprova più tardi."
        case 300...399: "L'indirizzo rimanda altrove: scrivi quello delle API."
        case 500...599: "\(host) ha un problema: riprova più tardi."
        default: "\(host) ha risposto con un errore (\(status))."
        }
    }
}
