#if DEBUG
import Foundation

/// Un Classeviva finto con i token di prova: come quello vero, a ogni rinnovo cambia la credenziale e la
/// vecchia non vale più. Le richieste del registro vanno alla demo.
private final class IdentityTestServer: Transport {
    static let pa = "token-pagina+di/prova=="

    struct Request {
        let path: String
        let body: String?
        let token: String?
    }

    private(set) var requests: [Request] = []
    private(set) var logins = 0
    private var refresh = ""
    var valid: Set<String> = []
    /// Risposta al posto del rinnovo (stato e corpo).
    var refusal: (status: Int, body: String)?
    /// Sezioni che questa scuola non dà.
    var refusedSections: [String] = []
    private let register: Transport?

    init(register: Transport? = nil) {
        self.register = register
    }

    func send(_ method: HTTPMethod, path: String, body: Data?, token: String?) async throws -> HTTPResult {
        requests.append(Request(path: path, body: body.map { String(decoding: $0, as: UTF8.self) }, token: token))
        try? await Task.sleep(for: .milliseconds(20))
        let sent = body.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        switch path {
        case "/auth/spidlogin":
            return sent?["pa"] as? String == Self.pa ? accept() : json(422, #"{"error":"InvalidPAToken"}"#)
        case "/auth/spidrf":
            if let refusal { return json(refusal.status, refusal.body) }
            let good = sent?["pa"] as? String == Self.pa && sent?["rf"] as? String == refresh && token == nil
            return good ? accept() : json(422, #"{"error":"RFTokenNotValid"}"#)
        default:
            guard let token, valid.contains(token) else { return json(401, #"{"error":"token scaduto"}"#) }
            if refusedSections.contains(where: path.hasSuffix) { return json(422, #"{"error":"Anno Scolastico non valido: 0"}"#) }
            return try await register?.send(method, path: path, body: body, token: token) ?? json(200, "{}")
        }
    }

    private func accept() -> HTTPResult {
        logins += 1
        refresh = "rinnovo-\(logins)"
        valid = ["token-\(logins)"]
        var result = json(200, #"{"ident":"S1234567X","firstName":"PROVA","lastName":"SPID","token":"token-\#(logins)","expire":"2099-01-01T00:00:00+01:00"}"#)
        result.identityRefresh = refresh
        return result
    }

    private func json(_ status: Int, _ text: String) -> HTTPResult {
        HTTPResult(data: Data(text.utf8), status: status, contentType: "application/json", fileName: nil)
    }
}

/// Prove dell'accesso con SPID o CIE e dell'avviso delle sezioni non aggiornate (solo DEBUG).
///
/// - `-BCWIdentitySelfTest YES`: autotest (scambio e rinnovo, account salvati, navigazione, ritorno da CieID,
///   testi dell'avviso); scrive `BCW-SELFTEST PASS/FAIL` ed esce.
/// - `-BCWIdentityFake YES`: un Classeviva finto e, al posto del sito, una pagina di prova che dà il token.
///   Con `expired` i rinnovi vengono rifiutati (avviso "Accedi di nuovo"), con `sections` due sezioni non si
///   aggiornano. Da usare con `-BCWKeychainService prova`.
enum IdentityLoginTests {
    private static let fakeMode = UserDefaults.standard.string(forKey: "BCWIdentityFake").flatMap { $0 == "NO" ? nil : $0 }

    static var usesTestPage: Bool { fakeMode != nil }

    /// Il server finto, lo stesso per tutta l'esecuzione.
    static let transport: Transport? = fakeMode.map { mode in
        let server = IdentityTestServer(register: DemoTransport())
        if mode == "expired" { server.refusal = (422, #"{"error":"RFTokenNotValid"}"#) }
        if mode == "sections" { server.refusedSections = ["/absences/details", "/notes/all"] }
        return server
    }

    static let pageURL = URL(string: "https://web.spaggiari.eu/home/app/default/mspidauth.php")!
    static let page = """
    <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
    <style>body{font:17px -apple-system;padding:24px}button,a{display:block;width:100%;margin:12px 0;padding:14px;font:inherit}</style>
    </head><body><h3>Pagina di prova di BCW</h3><p>Scegli il profilo</p>
    <button onclick="document.getElementById('spid-patoken').value='\(IdentityTestServer.pa)'">Prova Spid</button>
    <button onclick="document.getElementById('answer').textContent=confirm('Vuoi continuare?')">Domanda</button>
    <a href="https://idserver.servizicie.interno.gov.it/idp/login/OpenApp?prova=1">CieID</a>
    <a href="spid-prova://apri">App del gestore</a>
    <input placeholder="Campo"><p id="answer"></p><input type="hidden" id="spid-patoken" value="">
    </body></html>
    """

    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "BCWIdentitySelfTest") else { return }
        Task {
            var failures: [String] = []
            func check(_ condition: Bool, _ message: String) { if !condition { failures.append(message) } }
            await checkRenewal(check)
            checkAccounts(check)
            checkNavigation(check)
            checkCieID(check)
            checkNotice(check)
            print(failures.isEmpty ? "BCW-SELFTEST PASS" : "BCW-SELFTEST FAIL: \(failures.joined(separator: "; "))")
            exit(failures.isEmpty ? 0 : 1)
        }
    }

    private typealias Check = (Bool, String) -> Void

    // MARK: Scambio e rinnovo

    private static func signedIn() async -> (IdentityTestServer, ClassevivaClient) {
        let server = IdentityTestServer()
        let client = ClassevivaClient(transport: server, cacheNamespace: "prova-spid", credentials: nil)
        _ = try? await client.login(identityToken: IdentityTestServer.pa)
        return (server, client)
    }

    private static func error(_ client: ClassevivaClient, _ path: String = "prova") async -> APIError? {
        do {
            _ = try await client.raw(.get, path)
            return nil
        } catch {
            return error as? APIError ?? .decoding
        }
    }

    private static func checkRenewal(_ check: Check) async {
        do {
            let (server, client) = await signedIn()
            check(client.token == "token-1" && client.studentId == "1234567", "primo accesso")
            check(client.credentials?.identity?.refresh == "rinnovo-1" && client.credentials?.password == "", "credenziale del primo accesso")
            check(server.requests.map(\.body) == [#"{"pa":"\#(IdentityTestServer.pa)","rf":null}"#], "corpo del primo accesso")
            var dumped = ""
            dump(client.credentials, to: &dumped)
            check(!"\(String(describing: client.credentials)) \(dumped)".contains("rinnovo-1"), "i token finiscono nei messaggi")
        }
        do {
            let (server, client) = await signedIn()
            var saved: [DigitalIdentity] = []
            client.onIdentityRenewed = { saved.append($0) }
            server.valid = []
            let results = (0..<7).map { index in Task { try await client.raw(.get, "prova/\(index)").status } }
            for result in results { check((try? await result.value) == 200, "richiesta dopo il rinnovo") }
            check(server.logins == 2, "un solo rinnovo per sette richieste (\(server.logins - 1))")
            check(saved.map(\.refresh) == ["rinnovo-2"] && saved.first?.token == "token-2", "rinnovo salvato")
            server.valid = []
            check(await error(client) == nil && saved.last?.refresh == "rinnovo-3", "secondo rinnovo con la credenziale nuova")
        }
        do {
            let (server, client) = await signedIn()
            // Un guasto o una pagina di errore della rete non vuol dire che l'accesso è scaduto.
            for refusal in [(503, ""), (403, "<html>Access Denied</html>"), (500, #"{"error":"x"}"#)] {
                server.valid = []
                server.refusal = (status: refusal.0, body: refusal.1)
                if case .server = await error(client) {} else { check(false, "guasto \(refusal.0) preso per un accesso scaduto") }
            }
            server.refusal = nil
            check(await error(client) == nil, "accesso ancora buono dopo il guasto")
            server.valid = []
            server.refusal = (422, #"{"error":"RFTokenNotValid"}"#)
            if case .identityExpired = await error(client) {} else { check(false, "rinnovo rifiutato") }
        }
        do {
            // Nel primo minuto il rinnovo viene rifiutato: una sezione negata non deve far perdere le altre.
            let (server, client) = await signedIn()
            let good = server.valid
            server.refusal = (422, #"{"error":"PATokenNotYetExpired"}"#)
            server.valid = []
            check(await error(client, "negata") != nil, "sezione negata")
            server.valid = good
            check(await error(client) == nil && client.token == "token-1", "rinnovo troppo presto")
        }
        do {
            // Il rinnovo cambia la credenziale: si salva anche se chi l'ha chiesto se ne va.
            let (server, client) = await signedIn()
            var saved: [String?] = []
            client.onIdentityRenewed = { saved.append($0.refresh) }
            server.valid = []
            let request = Task { try await client.raw(.get, "prova") }
            while !server.requests.contains(where: { $0.path == "/auth/spidrf" }) { try? await Task.sleep(for: .milliseconds(2)) }
            request.cancel()
            _ = try? await request.value
            try? await Task.sleep(for: .milliseconds(100))
            check(saved == ["rinnovo-2"], "rinnovo perso annullando la richiesta")
        }
    }

    // MARK: Account salvati

    private static func checkAccounts(_ check: Check) {
        let identity = DigitalIdentity(pa: IdentityTestServer.pa, refresh: "rinnovo", token: "token", expires: Date(timeIntervalSince1970: 1_800_000_000))
        var credentials = Credentials(username: "S1234567X", password: "", ident: "S1234567X")
        credentials.identity = identity
        let account = SavedAccount(credentials: credentials, name: "Prova")
        let copy = (try? JSONEncoder().encode(account)).flatMap { try? JSONDecoder().decode(SavedAccount.self, from: $0) }
        check(copy?.credentials == credentials && copy?.id == account.id && copy?.usesIdentity == true, "account con SPID salvato")
        // Gli account salvati prima della 4.2.
        let old = Data(#"{"username":"prova","password":"segreta","ident":null}"#.utf8)
        let decoded = try? JSONDecoder().decode(Credentials.self, from: old)
        check(decoded?.password == "segreta" && decoded?.identity == nil, "account di prima della 4.2")
    }

    // MARK: Navigazione

    private static func checkNavigation(_ check: Check) {
        func step(_ url: String, from page: String? = pageURL.absoluteString, backFromCieID: Bool = false) -> IdentityLogin.Step? {
            URL(string: url).map { IdentityLogin.step($0, page: page.flatMap(URL.init(string:)), backFromCieID: backFromCieID) }
        }
        func load(_ url: String) -> IdentityLogin.Step? { URL(string: url).map(IdentityLogin.Step.load) }

        check(step("https://eid.istruzione.it:8443/acs") == .follow, "pagina https")
        check(step("http://eid.istruzione.it/acs?a=1%2B2#f") == load("https://eid.istruzione.it/acs?a=1%2B2#f"), "da http a https")
        check(step("http://eid.istruzione.it:80/acs") == load("https://eid.istruzione.it/acs"), "da http:80 a https")
        let openApp = "https://idserver.servizicie.interno.gov.it/idp/login/OpenApp?SAMLRequest=x"
        check(step(openApp) == URL(string: openApp).map(IdentityLogin.Step.cieID), "apre CieID")
        check(step(openApp, backFromCieID: true) == .follow, "ritorno da CieID nella pagina")
        check(step("https://servizicie.interno.gov.it.example/OpenApp") == .follow, "solo il server della CIE apre CieID")
        check(step("spid-prova://apri") == URL(string: "spid-prova://apri").map(IdentityLogin.Step.external), "app del gestore")
        for url in ["file:///data/x", "javascript:alert(1)", "bcw://voti"] { check(step(url) == .block, url) }

        let callback = "eu.spaggiari.classevivastudente://spid-callback?x=1&spidToken=abcdefghij+klmnop/qr=="
        let encoded = callback.replacingOccurrences(of: "+", with: "%2B").replacingOccurrences(of: "==", with: "%3D%3D")
        check(step(callback) == .finished("abcdefghij+klmnop/qr=="), "ritorno con il token")
        check(step(encoded) == .finished("abcdefghij+klmnop/qr=="), "ritorno con il token codificato")
        for other in [nil, "https://web.spaggiari.eu.example/", "http://web.spaggiari.eu/", "https://a@web.spaggiari.eu/", "https://eid.istruzione.it/"] {
            check(step(callback, from: other) == .block, "token da \(other ?? "nessuna pagina")")
        }
        check(step("eu.spaggiari.classevivastudente://spid-callback") == .block, "ritorno senza token")

        func token(_ origin: String, _ value: String) -> String? { IdentityLogin.tokenFromPage(["origin": origin, "token": value]) }
        check(token("https://web.spaggiari.eu", "abcdefghij+klmnop==") == "abcdefghij+klmnop==", "token della pagina")
        check(token("https://web.spaggiari.eu", "") == nil && token("https://example.com", "abcdefghij+klmnop==") == nil
            && IdentityLogin.tokenFromPage(nil) == nil, "token di un'altra pagina")
        check(IdentityLogin.isResultPage(pageURL) && !IdentityLogin.isResultPage(IdentityLogin.startURL)
            && !IdentityLogin.isResultPage(URL(string: "https://example.com/mspidauth.php")), "pagina finale")
    }

    private static func checkCieID(_ check: Check) {
        let page = "https://idserver.servizicie.interno.gov.it/idp/login/OpenApp?a=1&b=2"
        check(URL(string: page).flatMap(IdentityLogin.cieIDURL)?.absoluteString == "CIEID://\(page)&sourceApp=bcw", "indirizzo per CieID")
        func back(_ url: String) -> IdentityLogin.CieReturn? { URL(string: url).flatMap(IdentityLogin.cieReturn) }
        let expected = URL(string: page).map(IdentityLogin.CieReturn.page)
        check(back("bcw:\(page)") == expected && back("bcw://\(page)") == expected, "ritorno da CieID")
        check(back("bcw://" + page.replacingOccurrences(of: "https:", with: "https")) == expected, "ritorno riscritto da iOS")
        check(back("bcw:https://example.com/") == nil && back("bcw://voti") == nil && back("bcw://orario?giorno=2026-12-23") == nil,
              "collegamenti che non sono di CieID")
        check(back("bcw://cieiderror?cieid_error_message=Carta%20non%20letta") == .failure("Carta non letta"), "errore di CieID")
    }

    // MARK: Avviso

    private static func checkNotice(_ check: Check) {
        let year = "Anno Scolastico non valido: 0"
        func notice(_ failures: [RegisterSection: String], _ finished: Bool = true) -> String? {
            RegisterSection.failureMessage(failures, finished: finished)
        }
        check(notice([:]) == nil, "avviso senza problemi")
        check(notice([.absences: year], false) == "Classeviva non ha aggiornato le assenze: «\(year)».", "avviso a metà")
        check(notice([.absences: year]) == "Classeviva non ha aggiornato le assenze: «\(year)». Il resto è aggiornato.", "avviso di una sezione")
        check(notice([.calendar: "\(year).", .grades: year, .notes: "Errore del server (500)."])
            == "Classeviva non ha aggiornato i voti, le note e il calendario: «\(year)», «Errore del server (500)». Il resto è aggiornato.", "avviso di tre sezioni")
        check(notice([.notices: ""]) == "Classeviva non ha aggiornato la bacheca. Il resto è aggiornato.", "avviso senza motivo")
        let all = Dictionary(uniqueKeysWithValues: RegisterSection.allCases.map { ($0, "Errore del server (503).") })
        check(notice(all) == "Classeviva non ha aggiornato nessun dato: «Errore del server (503)».", "avviso di tutte le sezioni")
    }
}
#endif
