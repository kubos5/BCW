import Foundation
import OSLog

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
}

struct HTTPResult {
    let data: Data
    let status: Int
    let contentType: String?
    let fileName: String?
    /// La credenziale per rinnovare un accesso con SPID o CIE (`Z-Spid-Rauth`), nelle risposte che la danno.
    var identityRefresh: String?

    var isJSON: Bool { contentType?.contains("json") ?? false }
}

/// Livello di trasporto: permette di sostituire il server reale con quello demo.
protocol Transport: AnyObject {
    func send(_ method: HTTPMethod, path: String, body: Data?, token: String?) async throws -> HTTPResult
}

enum APIError: LocalizedError {
    case wrongCredentials(String)
    case needsProfileChoice([LoginChoice])
    case notAuthenticated
    /// L'accesso con SPID o CIE non si rinnova più (dura circa 30 giorni): va rifatto.
    case identityExpired
    case server(Int, String)
    case unavailable(String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .wrongCredentials(let message): message
        case .needsProfileChoice: "Scegli il profilo a cui accedere."
        case .notAuthenticated: "Sessione scaduta. Accedi di nuovo."
        case .identityExpired: "L'accesso con SPID o CIE è scaduto. Accedi di nuovo."
        case .server(let code, let message): message.isEmpty ? "Errore del server (\(code))." : message
        case .unavailable(let message): message
        case .decoding: "Risposta inattesa da Classeviva."
        }
    }
}

final class URLSessionTransport: Transport {
    let baseURL: URL
    private let session: URLSession

    /// Header usati dall'app ufficiale Classeviva: senza questi l'API rifiuta le richieste.
    static let defaultHeaders = [
        "User-Agent": "CVVS/std/4.2.3 Android/12",
        "Z-Dev-Apikey": "Tg1NWEwNGIgIC0K",
        "Accept": "application/json",
    ]

    init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    func send(_ method: HTTPMethod, path: String, body: Data?, token: String?) async throws -> HTTPResult {
        #if !APPSTORE
        try await DebugOverrides.shared.simulateNetwork()
        #endif
        guard let url = URL(string: baseURL.absoluteString + path) else { throw APIError.decoding }
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        for (key, value) in Self.defaultHeaders { request.setValue(value, forHTTPHeaderField: key) }
        if let token { request.setValue(token, forHTTPHeaderField: "Z-Auth-Token") }
        if method == .post {
            // Classeviva rifiuta il JSON vuoto `{}` con "101:CvvRestApi/invalid payload",
            // mentre accetta un corpo vuoto. Una POST senza Content-Length viene invece
            // bloccata dal CDN, quindi il corpo va sempre impostato (anche vuoto).
            let payload = Self.isEmptyJSONObject(body) ? Data() : (body ?? Data())
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("\(payload.count)", forHTTPHeaderField: "Content-Length")
            request.httpBody = payload
        }
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        return HTTPResult(
            data: data,
            status: http?.statusCode ?? 0,
            contentType: http?.value(forHTTPHeaderField: "Content-Type"),
            fileName: Self.fileName(from: http?.value(forHTTPHeaderField: "Content-Disposition")),
            identityRefresh: http?.value(forHTTPHeaderField: "Z-Spid-Rauth")
        )
    }

    private static func isEmptyJSONObject(_ body: Data?) -> Bool {
        guard let body, !body.isEmpty else { return true }
        let compact = String(decoding: body, as: UTF8.self).filter { !$0.isWhitespace }
        return compact == "{}"
    }

    private static func fileName(from disposition: String?) -> String? {
        guard let disposition else { return nil }
        for part in disposition.split(separator: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("filename*=") {
                let value = trimmed.dropFirst("filename*=".count)
                if let range = value.range(of: "''") {
                    return String(value[range.upperBound...]).removingPercentEncoding
                }
            }
            if trimmed.lowercased().hasPrefix("filename=") {
                return String(trimmed.dropFirst("filename=".count)).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }
}

/// Client per le API REST non ufficiali di Classeviva (`web.spaggiari.eu/rest/v1`),
/// le stesse usate dall'app mobile ufficiale.
final class ClassevivaClient {
    static let officialBaseURL = URL(string: "https://web.spaggiari.eu/rest/v1")!

    /// Base URL per l'archivio di un anno scolastico passato (es. `web24` per il 2024/25).
    static func archiveBaseURL(startYear: Int) -> URL {
        URL(string: String(format: "https://web%02d.spaggiari.eu/rest/v1", startYear % 100))!
    }

    let transport: Transport
    let cache: DiskCache
    var credentials: Credentials?

    private(set) var token: String?
    private(set) var tokenExpiry: Date?
    private(set) var ident: String?
    /// L'accesso con SPID o CIE è stato rinnovato: le credenziali nuove vanno salvate subito, le vecchie
    /// possono non valere più.
    var onIdentityRenewed: ((DigitalIdentity) -> Void)?
    private var loginTask: Task<LoginResponse, Error>?

    init(transport: Transport, cacheNamespace: String, credentials: Credentials?) {
        self.transport = transport
        self.cache = DiskCache(namespace: cacheNamespace)
        self.credentials = credentials
        self.ident = credentials?.ident
        self.token = credentials?.identity?.token
        self.tokenExpiry = credentials?.identity?.expires
    }

    /// ID numerico dello studente: "S1234567X" → "1234567".
    var studentId: String? {
        guard let ident else { return nil }
        let digits = ident.filter(\.isNumber)
        return digits.isEmpty ? nil : digits
    }

    // MARK: Autenticazione

    @discardableResult
    func login() async throws -> LoginResponse {
        if let loginTask { return try await loginTask.value }
        let task = Task { try await performLogin() }
        loginTask = task
        defer { loginTask = nil }
        return try await task.value
    }

    private func performLogin() async throws -> LoginResponse {
        guard let credentials else { throw APIError.notAuthenticated }
        if let identity = credentials.identity { return try await renewIdentity(credentials, identity) }
        var body: [String: Any] = ["uid": credentials.username, "pass": credentials.password]
        body["ident"] = credentials.ident ?? NSNull()
        let data = try JSONSerialization.data(withJSONObject: body)
        let result = try await transport.send(.post, path: "/auth/login", body: data, token: nil)

        guard (200..<300).contains(result.status) else {
            let message = Self.errorMessage(from: result.data)
            if result.status == 422 || result.status == 401 || result.status == 400 {
                throw APIError.wrongCredentials(message ?? "Nome utente o password non validi.")
            }
            throw APIError.server(result.status, message ?? "")
        }

        guard let response = try? JSONDecoder().decode(LoginResponse.self, from: result.data) else {
            throw APIError.decoding
        }
        if response.token == nil, !response.choices.isEmpty {
            throw APIError.needsProfileChoice(response.choices)
        }
        guard let token = response.token else { throw APIError.decoding }
        self.token = token
        self.tokenExpiry = response.expire ?? Date().addingTimeInterval(60 * 60)
        self.ident = response.ident ?? credentials.ident
        return response
    }

    /// Primo accesso con SPID o CIE: scambia il token della pagina finale di Classeviva (`pa`, che dura circa
    /// un minuto) con quello dell'API e con la credenziale per rinnovarlo. Le credenziali da salvare sono poi
    /// in `credentials`.
    @discardableResult
    func login(identityToken pa: String) async throws -> LoginResponse {
        let result = try await sendIdentity("/auth/spidlogin", pa: pa, refresh: nil)
        guard (200..<300).contains(result.status) else {
            if Self.isRefusal(result) { throw APIError.unavailable("Classeviva non ha accettato l'accesso con SPID o CIE. Riprova.") }
            throw APIError.server(result.status, Self.errorMessage(from: result.data) ?? "")
        }
        guard let response = try? JSONDecoder().decode(LoginResponse.self, from: result.data),
              let ident = response.ident, !ident.isEmpty else { throw APIError.decoding }
        try adoptIdentity(response, for: Credentials(username: ident, password: "", ident: ident),
                          pa: pa, refresh: result.identityRefresh)
        return response
    }

    /// Rinnova il token di un accesso con SPID o CIE. Il token vecchio non va inviato: Classeviva lo
    /// rifiuterebbe. Gira dentro `loginTask`, che non si ferma se chi l'ha chiesto se ne va: il rinnovo cambia
    /// la credenziale, quindi una volta partito va finito e salvato.
    private func renewIdentity(_ credentials: Credentials, _ identity: DigitalIdentity) async throws -> LoginResponse {
        guard let refresh = identity.refresh else { throw APIError.identityExpired }
        #if os(iOS)
        // Anche andando in secondo piano a metà.
        let activity = BackgroundActivity(name: "BCW-identity")
        defer { activity.end() }
        #endif
        let result = try await sendIdentity("/auth/spidrf", pa: identity.pa, refresh: refresh)
        guard (200..<300).contains(result.status) else {
            if String(decoding: result.data, as: UTF8.self).contains("PATokenNotYetExpired") {
                // Nel primo minuto dopo l'accesso il rinnovo viene rifiutato, ma il token di prima vale ancora.
                guard let token = identity.token, let expires = identity.expires, expires > .now else {
                    throw APIError.unavailable("Accesso appena fatto: riprova tra un minuto.")
                }
                self.token = token
                tokenExpiry = expires
                return LoginResponse(ident: credentials.ident, token: token, expire: expires)
            }
            guard Self.isRefusal(result) else {
                throw APIError.server(result.status, Self.errorMessage(from: result.data) ?? "")
            }
            // Un rinnovo partito prima da un'altra sessione dello stesso account è arrivato nel frattempo.
            if let current = self.credentials, let fresh = current.identity, fresh.refresh != refresh {
                return try await renewIdentity(current, fresh)
            }
            throw APIError.identityExpired
        }
        guard let response = try? JSONDecoder().decode(LoginResponse.self, from: result.data) else { throw APIError.decoding }
        // Un rinnovo non può cambiare profilo.
        if let old = credentials.ident, let new = response.ident, old.caseInsensitiveCompare(new) != .orderedSame {
            throw APIError.identityExpired
        }
        try adoptIdentity(response, for: credentials, pa: identity.pa, refresh: result.identityRefresh ?? refresh)
        return response
    }

    private func adoptIdentity(_ response: LoginResponse, for credentials: Credentials, pa: String, refresh: String?) throws {
        guard let token = response.token else { throw APIError.decoding }
        let identity = DigitalIdentity(pa: pa, refresh: refresh.flatMap { $0.isEmpty ? nil : $0 }, token: token,
                                       expires: response.expire ?? Date().addingTimeInterval(60 * 60))
        // Dopo `signOut` le credenziali restano vuote, ma il rinnovo va salvato lo stesso: quello vecchio non
        // vale più.
        if self.credentials != nil || credentials.identity == nil {
            var renewed = credentials
            renewed.identity = identity
            self.credentials = renewed
            self.token = token
            tokenExpiry = identity.expires
            ident = credentials.ident
        }
        onIdentityRenewed?(identity)
    }

    /// `rf` c'è sempre, vuoto al primo accesso, come nell'app ufficiale.
    private func sendIdentity(_ path: String, pa: String, refresh: String?) async throws -> HTTPResult {
        let body: [String: Any] = ["pa": pa, "rf": refresh ?? NSNull()]
        let data = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        return try await transport.send(.post, path: path, body: data, token: nil)
    }

    /// Classeviva ha detto di no (in JSON): non un guasto né una pagina di errore della rete davanti al server,
    /// che non vogliono dire che l'accesso è scaduto.
    private static func isRefusal(_ result: HTTPResult) -> Bool {
        [400, 401, 403, 422].contains(result.status)
            && (try? JSONSerialization.jsonObject(with: result.data)) is [String: Any]
    }

    /// Riusa la sessione di un altro client (es. quello usato per verificare le credenziali).
    func adoptSession(from other: ClassevivaClient) {
        token = other.token
        tokenExpiry = other.tokenExpiry
        ident = other.ident
    }

    /// Un token valido, rinnovato se serve.
    func ensureToken() async throws {
        if let token, !token.isEmpty, let tokenExpiry, tokenExpiry.timeIntervalSinceNow > 120 { return }
        try await login()
    }

    /// Profilo e token validi (rinnovato se serve): provano a BCW-api l'accesso a questo profilo.
    func currentSession() async throws -> (ident: String, token: String) {
        try await ensureToken()
        guard let ident, let token else { throw APIError.notAuthenticated }
        return (ident, token)
    }

    static func errorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let message = json["message"] as? String, !message.isEmpty { return message }
        if let error = json["error"] as? String, !error.isEmpty { return readable(error) }
        return nil
    }

    /// Traduce i codici d'errore più comuni di Classeviva (es. "101:CvvRestApi/invalid payload").
    private static func readable(_ error: String) -> String {
        let lower = error.lowercased()
        if lower.contains("must first be read") { return "Apri prima la comunicazione, poi riprova a scaricare l'allegato." }
        if lower.contains("invalid payload") { return "Classeviva ha rifiutato la richiesta (\(error))." }
        if lower.contains("authentication failed") { return "Nome utente o password non validi." }
        if lower.contains("not found") { return "Elemento non trovato su Classeviva." }
        return error
    }

    // MARK: Richieste

    /// Esegue una richiesta autenticata su un percorso relativo allo studente,
    /// es. `grades` → `/students/1234567/grades`. Rinnova il token se scaduto.
    func raw(_ method: HTTPMethod, _ studentPath: String, body: Data? = nil) async throws -> HTTPResult {
        try await ensureToken()
        guard let studentId else { throw APIError.notAuthenticated }
        let path = "/students/\(studentId)/\(studentPath)"
        let used = token
        var result = try await transport.send(method, path: path, body: body, token: used)
        if result.status == 401 || result.status == 403 {
            // Più richieste insieme con lo stesso token scaduto: lo rinnova una sola, le altre usano quello
            // nuovo (con SPID o CIE ogni rinnovo cambia la credenziale).
            if token == used { token = nil }
            try await ensureToken()
            result = try await transport.send(method, path: path, body: body, token: token)
        }
        guard (200..<300).contains(result.status) else {
            if result.status == 401 { throw APIError.notAuthenticated }
            throw APIError.server(result.status, Self.errorMessage(from: result.data) ?? "")
        }
        return result
    }

    /// Scarica e decodifica una risposta JSON. In caso di errore di rete
    /// restituisce l'ultima copia salvata (modalità offline).
    func fetch<T: Decodable>(_ type: T.Type, _ studentPath: String, method: HTTPMethod = .get,
                             body: Data? = nil, useCache: Bool = true) async throws -> (value: T, fromCache: Bool) {
        do {
            let result = try await raw(method, studentPath, body: body)
            let value = try JSONDecoder().decode(T.self, from: result.data)
            if useCache { cache.store(result.data, for: studentPath) }
            return (value, false)
        } catch let error as URLError where useCache {
            if let data = cache.load(studentPath), let value = try? JSONDecoder().decode(T.self, from: data) {
                return (value, true)
            }
            throw error
        } catch is DecodingError {
            throw APIError.decoding
        }
    }

    /// Prova più endpoint equivalenti in ordine (Classeviva ne versiona alcuni,
    /// es. `grades` / `grades2324`) e usa il primo che risponde.
    /// Con `accept` si può scartare una risposta valida ma inutile (es. vuota) e provare
    /// l'endpoint successivo; se nessuna viene accettata si usa la prima ottenuta.
    func fetchFirst<T: Decodable>(_ type: T.Type, _ paths: [String],
                                  accept: (T) -> Bool = { _ in true }) async throws -> (value: T, fromCache: Bool) {
        var lastError: Error = APIError.decoding
        var fallback: (value: T, fromCache: Bool)?
        for path in paths {
            do {
                let result = try await fetch(type, path)
                if accept(result.value) { return result }
                if fallback == nil { fallback = result }
            } catch APIError.server(let code, let message) where code == 404 || code == 400 || code == 405 {
                lastError = APIError.server(code, message)
            } catch APIError.decoding {
                lastError = APIError.decoding
            }
        }
        if let fallback { return fallback }
        throw lastError
    }

    // MARK: Compiti del modulo Compiti

    /// Dove si leggono i compiti del modulo Compiti (issue 16): l'API dell'app (con due percorsi: `homeworks`
    /// è quello dell'app ufficiale), il sito con il token dell'app o il sito con la sua sessione
    /// (`ClassevivaWebSession`, che vuole la password: non con SPID o CIE). L'API dell'app ha gli stessi
    /// percorsi di quella del sito, ma non è detto che dia anche questo: si prova in quest'ordine e si
    /// ricorda la prima strada che risponde, finché il client vive.
    private enum HomeworkRoute: String { case app, appList, siteToken, siteSession }
    private var homeworkRoute: HomeworkRoute?
    /// La strada dei compiti che ha risposto per ultima (diagnostica del menu di debug).
    var homeworkRouteName: String? { homeworkRoute?.rawValue }
    private lazy var web = ClassevivaWebSession()
    static let homeworkPath = "homeworks/index"

    /// Il server vero dell'anno in corso (non la demo, non un archivio): solo lì si prova il sito.
    private var usesOfficialServer: Bool {
        (transport as? URLSessionTransport)?.baseURL == Self.officialBaseURL
    }

    /// I compiti del modulo Compiti. Senza rete, l'ultima copia salvata.
    func homework() async throws -> (value: HomeworksResponse, fromCache: Bool) {
        do {
            let data = try await homeworkData()
            let value = try JSONDecoder().decode(HomeworksResponse.self, from: data)
            cache.store(data, for: Self.homeworkPath)
            return (value, false)
        } catch let error as URLError {
            if let value = cached(HomeworksResponse.self, Self.homeworkPath) { return (value, true) }
            throw error
        }
    }

    private func homeworkData() async throws -> Data {
        try await ensureToken()
        guard let studentId, let token else { throw APIError.notAuthenticated }
        let path = "/students/\(studentId)/\(Self.homeworkPath)"
        var routes: [HomeworkRoute] = homeworkRoute.map { [$0] }
            ?? (usesOfficialServer ? [.app, .appList, .siteToken, .siteSession] : [.app])
        #if DEBUG
        // Per le prove con un account vero: `-BCWHomeworkRoute app|appList|siteToken|siteSession` prova solo quella.
        if let forced = UserDefaults.standard.string(forKey: "BCWHomeworkRoute").flatMap(HomeworkRoute.init) {
            routes = [forced]
        }
        #endif
        var lastError: Error = APIError.unavailable("I compiti di Classeviva non sono disponibili.")
        for route in routes {
            do {
                var data: Data?
                switch route {
                case .app, .appList:
                    let result = try await transport.send(.get, path: route == .app ? path : "/students/\(studentId)/homeworks",
                                                          body: nil, token: token)
                    if result.status == 200 { data = result.data }
                case .siteToken:
                    data = try await web.getWithToken(path, token: token)
                case .siteSession:
                    guard let credentials, credentials.identity == nil else { continue }
                    data = try await web.get(path, credentials: credentials)
                }
                if let data, HomeworksResponse.isValid(data) {
                    if homeworkRoute != route {
                        homeworkRoute = route
                        Self.homeworkLog.info("Compiti del modulo Compiti da: \(route.rawValue, privacy: .public)")
                        #if DEBUG
                        print("BCW-HOMEWORK route=\(route.rawValue)")
                        #endif
                    }
                    return data
                }
            } catch let error as URLError {
                throw error // senza rete le altre strade non vanno meglio
            } catch {
                lastError = error
            }
        }
        // La strada ricordata non risponde più: la prossima volta si riprovano tutte.
        homeworkRoute = nil
        Self.homeworkLog.error("Compiti del modulo Compiti non disponibili: \(lastError.localizedDescription, privacy: .public)")
        #if DEBUG
        print("BCW-HOMEWORK unavailable: \(lastError.localizedDescription)")
        #endif
        throw lastError
    }

    private static let homeworkLog = Logger(subsystem: "com.bcw-classeviva.app", category: "Homework")

    // MARK: Giustificazioni online

    /// Configurazione delle giustificazioni online ("libretto web") della scuola.
    func justificationConfig() async throws -> JustificationConfig {
        let result = try await raw(.get, "absences/librettowebconf")
        do {
            return try JSONDecoder().decode(JustificationConfig.self, from: result.data)
        } catch {
            throw APIError.decoding
        }
    }

    /// Invia una giustificazione (account genitore): POST JSON su `absences/librettoweb`, come il sito.
    func justify(_ request: JustificationRequest) async throws {
        let body = try JSONEncoder().encode(request)
        _ = try await raw(.post, "absences/librettoweb", body: body)
    }

    /// Ultima risposta salvata, per mostrare subito i dati all'avvio.
    func cached<T: Decodable>(_ type: T.Type, _ studentPath: String) -> T? {
        guard let data = cache.load(studentPath) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Scarica un file e lo salva in una cartella temporanea, pronto per Quick Look.
    func download(_ studentPath: String, method: HTTPMethod = .get, suggestedName: String) async throws -> URL {
        let result = try await raw(method, studentPath)
        return try Self.writeTemporary(result.data, name: result.fileName ?? suggestedName,
                                       contentType: result.contentType)
    }

    static func writeTemporary(_ data: Data, name: String, contentType: String?) throws -> URL {
        var fileName = name.replacingOccurrences(of: "/", with: "-")
        if (fileName as NSString).pathExtension.isEmpty {
            if contentType?.contains("pdf") == true { fileName += ".pdf" }
            else if contentType?.contains("png") == true { fileName += ".png" }
            else if contentType?.contains("jpeg") == true { fileName += ".jpg" }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BCWFiles", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
        try data.write(to: url, options: .atomic)
        return url
    }

    func signOut(clearingCache: Bool = true) {
        token = nil
        tokenExpiry = nil
        credentials = nil
        if clearingCache { cache.clear() }
    }
}

/// Cache su disco delle risposte JSON, usata per la modalità offline.
final class DiskCache {
    private let folder: URL

    init(namespace: String) {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("BCW/\(namespace)", isDirectory: true)
    }

    private func url(for key: String) -> URL {
        let safe = key.map { $0.isLetter || $0.isNumber ? $0 : "_" }
        return folder.appendingPathComponent(String(safe) + ".json")
    }

    func store(_ data: Data, for key: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: url(for: key), options: .atomic)
    }

    func load(_ key: String) -> Data? {
        try? Data(contentsOf: url(for: key))
    }

    func clear() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Elimina del tutto la cartella di una cache (es. quella di un account rimosso).
    static func remove(namespace: String) {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: base.appendingPathComponent("BCW/\(namespace)", isDirectory: true))
    }
}
