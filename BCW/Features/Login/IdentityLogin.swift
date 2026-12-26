import Foundation
import Observation
import UIKit
import WebKit

/// L'accesso a Classeviva con SPID o CIE (4.2, in beta), cioè la pagina del sito di Classeviva che apre l'app
/// ufficiale. Qui ci sono solo le regole della navigazione, le stesse di BCW per Android (`IdentityLogin.kt`);
/// la pagina la apre `IdentityLoginFlow`. BCW legge soltanto il token che Classeviva scrive nell'ultima
/// pagina, mai quelle di SPID, CIE o del Ministero.
enum IdentityLogin {
    static let startURL = URL(string: "https://web.spaggiari.eu/home/app/default/login_spid.php?mob=on")!
    static let portalHost = "web.spaggiari.eu"
    /// CieID, l'app del Ministero dell'Interno che legge la Carta d'identità elettronica.
    static let cieIDStoreURL = URL(string: "https://apps.apple.com/it/app/id1504644677")!
    private static let cieDomain = "servizicie.interno.gov.it"
    private static let callbackScheme = "eu.spaggiari.classevivastudente"

    /// Legge il token dalla pagina finale, che serve anche (prima) a scegliere il profilo: senza token non è un
    /// errore. L'origine si controlla insieme al token, perché nel frattempo la pagina può cambiare.
    static let readToken = """
    (function () {
        var e = document.getElementById('spid-patoken') || document.getElementsByName('spid-patoken')[0];
        return { origin: location.origin, token: e && e.value ? String(e.value) : '' };
    })()
    """

    /// Cosa fare quando la pagina vuole andare a un altro indirizzo.
    enum Step: Equatable {
        /// La pagina ci va da sola.
        case follow
        /// Si carica al suo posto quest'altro indirizzo.
        case load(URL)
        /// La lettura della carta con l'app CieID, che poi riapre BCW con l'indirizzo da cui continuare.
        case cieID(URL)
        /// L'app di un gestore SPID.
        case external(URL)
        /// Accesso finito: il token da scambiare subito.
        case finished(String)
        case block
    }

    /// `page` è l'indirizzo della pagina che chiede di andare a `url`. Con `backFromCieID` si è appena tornati
    /// dall'app CieID: l'indirizzo che dà per continuare contiene ancora `/OpenApp`, ma va aperto nella pagina
    /// (rimandarlo a CieID fa scadere la sessione).
    static func step(_ url: URL, page: URL?, backFromCieID: Bool = false) -> Step {
        switch url.scheme?.lowercased() {
        case "https":
            let opensCieID = isCie(url) && url.absoluteString.contains("/OpenApp")
                && !backFromCieID && !url.absoluteString.contains("sourceApp=")
            return opensCieID ? .cieID(url) : .follow
        case "http":
            // Niente pagine in chiaro: iOS le rifiuterebbe comunque.
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return .block }
            components.scheme = "https"
            if components.port == 80 { components.port = nil }
            return components.url.map(Step.load) ?? .block
        case callbackScheme:
            // Il collegamento che tornerebbe all'app ufficiale: vale solo se lo apre Classeviva.
            guard isPortal(page), let token = callbackToken(url) else { return .block }
            return .finished(token)
        case "about", "data", "blob":
            return .follow
        case nil, "", "file", "javascript", BCWShared.urlScheme:
            return .block
        default:
            return .external(url)
        }
    }

    /// Il "+" del token è un più, non uno spazio.
    private static func callbackToken(_ url: URL) -> String? {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery ?? ""
        let value = query.split(separator: "&").first { $0.hasPrefix("spidToken=") }?.dropFirst("spidToken=".count)
        return validToken(value.flatMap { String($0).removingPercentEncoding })
    }

    private static func validToken(_ token: String?) -> String? {
        guard let token, token.range(of: #"\A[A-Za-z0-9._~+/=-]{16,8192}\z"#, options: .regularExpression) != nil else { return nil }
        return token
    }

    static func isPortal(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https" else { return false }
        return url.host()?.lowercased() == portalHost && [nil, 443].contains(url.port)
            && url.user() == nil && url.password() == nil
    }

    /// La pagina di Classeviva in cui, alla fine, compare il token.
    static func isResultPage(_ url: URL?) -> Bool {
        guard let url, isPortal(url) else { return false }
        return url.path().hasSuffix("/mspidauth.php")
    }

    /// Il token dalla risposta di `readToken`, solo se viene da Classeviva.
    static func tokenFromPage(_ result: Any?) -> String? {
        guard let page = result as? [String: Any], page["origin"] as? String == "https://\(portalHost)" else { return nil }
        return validToken(page["token"] as? String)
    }

    private static func isCie(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host == cieDomain || host.hasSuffix(".\(cieDomain)")
    }

    // MARK: CieID

    /// L'indirizzo che apre l'app CieID, a cui si dice come tornare in BCW (`sourceApp`).
    static func cieIDURL(for page: URL) -> URL? {
        URL(string: "CIEID://\(page.absoluteString)&sourceApp=\(BCWShared.urlScheme)")
    }

    /// Come CieID riapre BCW: `bcw:https://…` con la pagina da cui continuare, o un errore.
    enum CieReturn: Equatable {
        case page(URL)
        case failure(String?)
    }

    /// `nil` se non è un ritorno da CieID. Il collegamento può aprirlo qualsiasi app: vale solo una pagina
    /// https del server della CIE o di Classeviva.
    static func cieReturn(_ url: URL) -> CieReturn? {
        let text = url.absoluteString
        let prefix = "\(BCWShared.urlScheme):"
        guard text.lowercased().hasPrefix(prefix) else { return nil }
        let rest = text.dropFirst(prefix.count).drop { $0 == "/" }
        if let marker = rest.range(of: "cieid_error_message=", options: .caseInsensitive) {
            let message = rest[marker.upperBound...].prefix { $0 != "&" }
                .replacingOccurrences(of: "+", with: " ").removingPercentEncoding?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(message.flatMap { $0.isEmpty ? nil : String($0.prefix(160)) })
        }
        if rest.lowercased().hasPrefix("cieiderror") { return .failure(nil) }
        // iOS può riscrivere `bcw://https://…` come `bcw://https//…`.
        guard rest.lowercased().hasPrefix("https") else { return nil }
        let address = rest.dropFirst("https".count).drop { $0 == ":" || $0 == "/" }
        guard let page = URL(string: "https://\(address)"), isCie(page) || isPortal(page) else { return nil }
        return .page(page)
    }
}

// MARK: - Accesso in corso

/// La pagina ufficiale di Classeviva per entrare con SPID o CIE, dentro BCW. Sulle pagine di SPID, CIE e del
/// Ministero BCW non esegue nulla e non legge nulla: guarda solo l'ultima, di Classeviva, per il token che
/// chiude l'accesso. Cookie e dati del sito restano in memoria e spariscono con la pagina.
///
/// Non è `ASWebAuthenticationSession`: il token può comparire solo dentro la pagina, che lì non si può
/// leggere, e lo schema di ritorno è quello dell'app ufficiale.
@Observable
final class IdentityLoginFlow: NSObject {
    enum Phase: Equatable {
        case page
        /// Il token è arrivato: Classeviva apre l'account.
        case entering
        case failed(String)
    }

    /// Un avviso o una domanda della pagina (`alert`, `confirm`).
    struct Prompt {
        let host: String
        let message: String
        let asks: Bool
        fileprivate let answer: (Bool) -> Void
    }

    private(set) var phase = Phase.page
    private(set) var webView: WKWebView?
    /// Il sito su cui si sta scrivendo, come nella barra di un browser.
    private(set) var host = IdentityLogin.portalHost
    private(set) var progress: Double = 0
    private(set) var isLoading = false
    private(set) var prompt: Prompt?
    var cieIDMissing = false
    /// Un problema che lascia aperta la pagina (app del gestore SPID mancante, errore di CieID).
    var notice: String?

    @ObservationIgnored private var signIn: ((String) async throws -> Void)?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var tokenWatch: Task<Void, Never>?
    /// CieID è stata aperta da questa pagina: solo allora vale un indirizzo che dice di venire da lì.
    @ObservationIgnored private var openedCieID = false
    @ObservationIgnored private var cieIDReturnedAt: Date?
    /// Cresce a ogni navigazione cominciata.
    @ObservationIgnored private var navigations = 0

    /// L'accesso aperto adesso, a cui va il ritorno da CieID.
    private(set) static weak var current: IdentityLoginFlow?

    /// Da `RootView.onOpenURL`: il ritorno da CieID. `false` se l'indirizzo è un'altra cosa.
    static func handle(_ url: URL) -> Bool {
        guard let result = IdentityLogin.cieReturn(url) else { return false }
        current?.returned(result)
        return true
    }

    /// Apre la pagina, o ricomincia da capo con una nuova e senza l'accesso di prima. `signIn` riceve il token
    /// finale ed entra in Classeviva.
    func start(signIn: @escaping (String) async throws -> Void) {
        close()
        self.signIn = signIn
        Self.current = self
        phase = .page
        host = IdentityLogin.portalHost
        progress = 0
        let view = makeWebView()
        webView = view
        #if DEBUG
        if IdentityLoginTests.usesTestPage {
            view.loadHTMLString(IdentityLoginTests.page, baseURL: IdentityLoginTests.pageURL)
            return
        }
        #endif
        view.load(URLRequest(url: IdentityLogin.startURL))
    }

    /// Chiude la pagina (con lei spariscono cookie e dati).
    func close() {
        tokenWatch?.cancel()
        answerPrompt(false)
        observations = []
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView = nil
        openedCieID = false
        cieIDReturnedAt = nil
        isLoading = false
        if Self.current === self { Self.current = nil }
    }

    func answerPrompt(_ accepted: Bool) {
        guard let prompt else { return }
        self.prompt = nil
        prompt.answer(accepted)
    }

    // MARK: Pagina

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // Le pagine dei gestori e della CIE scelgono cosa mostrare dal browser: come Safari. Sull'iPad la
        // versione per computer, dove la CIE dà il codice QR da leggere con il telefono (l'iPad non ha l'NFC).
        let version = UIDevice.current.systemVersion
        if WindowClass.isPad {
            configuration.defaultWebpagePreferences.preferredContentMode = .desktop
            configuration.applicationNameForUserAgent = "Version/\(version) Safari/605.1.15"
        } else {
            configuration.applicationNameForUserAgent = "Version/\(version) Mobile/15E148 Safari/604.1"
        }
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.allowsLinkPreview = false
        observations = [
            view.observe(\.estimatedProgress) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.progress = view.estimatedProgress }
            },
            view.observe(\.isLoading) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.isLoading = view.isLoading }
            },
            view.observe(\.url) { [weak self] view, _ in
                MainActor.assumeIsolated {
                    if let host = view.url?.host()?.lowercased(), !host.isEmpty { self?.host = host }
                }
            },
        ]
        return view
    }

    private var isBackFromCieID: Bool {
        cieIDReturnedAt.map { Date().timeIntervalSince($0) < 20 } ?? false
    }

    private func take(_ step: IdentityLogin.Step) {
        switch step {
        case .follow, .block: break
        case .load(let url): webView?.load(URLRequest(url: url))
        case .cieID(let url): openCieID(url)
        case .external(let url): openProvider(url)
        case .finished(let token): finish(token)
        }
    }

    /// Sulla pagina finale prima si sceglie il profilo, poi compare il token: si guarda finché resta aperta.
    /// Il codice gira separato da quello della pagina (`defaultClient`).
    private func watchToken(_ view: WKWebView) {
        tokenWatch?.cancel()
        guard IdentityLogin.isResultPage(view.url) else { return }
        tokenWatch = Task { [weak self] in
            while !Task.isCancelled, let self, phase == .page, webView === view, IdentityLogin.isResultPage(view.url) {
                let result = try? await view.evaluateJavaScript(IdentityLogin.readToken, in: nil, contentWorld: .defaultClient)
                if !Task.isCancelled, let token = IdentityLogin.tokenFromPage(result) {
                    finish(token)
                    return
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    /// Lo scambio vale circa un minuto, quindi si fa subito.
    private func finish(_ token: String) {
        guard phase == .page, let signIn else { return }
        phase = .entering
        tokenWatch?.cancel()
        webView?.stopLoading()
        Task {
            do {
                do {
                    try await signIn(token)
                } catch let error as URLError where error.code == .networkConnectionLost {
                    // Tornando da un'altra app la prima richiesta può trovare la connessione caduta.
                    try await signIn(token)
                }
                close()
            } catch is URLError {
                fail("Impossibile contattare Classeviva. Controlla la connessione e riprova.")
            } catch {
                fail(error.localizedDescription)
            }
        }
    }

    private func fail(_ message: String) {
        close()
        phase = .failed(message)
    }

    // MARK: Altre app

    /// CieID legge la carta e riapre BCW con la pagina da cui continuare.
    private func openCieID(_ url: URL) {
        guard let app = IdentityLogin.cieIDURL(for: url) else { return }
        UIApplication.shared.open(app) { [weak self] opened in
            self?.openedCieID = opened
            self?.cieIDMissing = !opened
        }
    }

    private func returned(_ result: IdentityLogin.CieReturn) {
        guard openedCieID, phase == .page, let webView else { return }
        switch result {
        case .page(let url):
            cieIDReturnedAt = .now
            webView.load(URLRequest(url: url))
        case .failure(let message):
            notice = message.map { "CieID non ha completato l'accesso: «\($0)»." } ?? "CieID non ha completato l'accesso. Riprova."
        }
    }

    /// L'app del gestore SPID.
    private func openProvider(_ url: URL) {
        UIApplication.shared.open(url) { [weak self] opened in
            if !opened { self?.notice = "Per continuare serve l'app del tuo gestore SPID." }
        }
    }
}

extension IdentityLoginFlow: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
        let step = IdentityLogin.step(url, page: webView.url, backFromCieID: isBackFromCieID)
        guard step != .follow else { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        // Nei riquadri interni alla pagina si va solo su altre pagine, mai in un'app.
        if navigationAction.targetFrame?.isMainFrame ?? true { take(step) }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        navigations += 1
        tokenWatch?.cancel()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        watchToken(webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        pageFailed(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        pageFailed(error)
    }

    private func pageFailed(_ error: Error) {
        let error = error as NSError
        // Fermata da BCW o sostituita da un'altra pagina (102: la navigazione l'ha presa in carico `take`).
        guard phase == .page, error.code != NSURLErrorCancelled, !(error.domain == "WebKitErrorDomain" && error.code == 102) else { return }
        let offline = [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                       NSURLErrorNetworkConnectionLost, NSURLErrorDNSLookupFailed]
        if error.domain == NSURLErrorDomain, offline.contains(error.code) {
            fail("La pagina non risponde. Controlla la connessione e riprova.")
        } else {
            let site = (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)?.host() ?? "La pagina"
            fail("\(site) non si è aperta (errore \(error.code)).")
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        tokenWatch?.cancel()
        let before = navigations
        Task {
            // Succede soprattutto mentre si è in un'altra app: tornando da CieID la pagina da cui continuare
            // arriva un attimo dopo e si carica lo stesso.
            try? await Task.sleep(for: .seconds(1.5))
            guard self.webView === webView, phase == .page, navigations == before else { return }
            fail("iOS ha chiuso la pagina dell'accesso. Riprova.")
        }
    }
}

extension IdentityLoginFlow: WKUIDelegate {
    /// Le finestre nuove si aprono nella stessa pagina.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, navigationAction.request.url != nil { webView.load(navigationAction.request) }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable () -> Void) {
        answerPrompt(false)
        prompt = Prompt(host: frame.securityOrigin.host, message: message, asks: false) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        answerPrompt(false)
        prompt = Prompt(host: frame.securityOrigin.host, message: message, asks: true, answer: completionHandler)
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType, decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}
