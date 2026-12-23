import OSLog
import StoreKit
import SwiftUI

/// Le due build di BCW, dalla stessa base di codice (richiesta dell'utente, 4.0):
/// - **GitHub** (schema "BCW", configurazioni Debug e Release): tutto sbloccato, con l'avviso delle
///   nuove versioni pubblicate su GitHub (`UpdateChecker`).
/// - **App Store** (schema "BCW App Store", configurazioni Debug-AppStore e Release-AppStore, che
///   aggiungono la condizione di compilazione `APPSTORE`): orario, funzioni intelligenti, widget e attività in diretta con
///   BCW+ (acquisto unico, `PlusStore`), niente avviso delle nuove versioni (le installa l'App Store).
enum BuildVariant {
    case github, appStore

    /// La build in uso. Nella build GitHub il menu di debug può farla sembrare quella dell'App Store
    /// (`DebugOverrides.plus`, osservabile: le viste che la leggono si aggiornano).
    static var current: BuildVariant {
        #if !APPSTORE
        if DebugOverrides.shared.simulatesAppStore { return .appStore }
        #endif
        return compiled
    }

    /// La build compilata (schema e configurazione), senza le prove del menu di debug.
    static let compiled: BuildVariant = {
        #if DEBUG
        // Per le prove: `-BCWVariant appStore` fa da build dell'App Store anche con lo schema "BCW"
        // (senza StoreKit: con `-BCWPlusSimulate YES` l'acquisto riesce dopo un secondo).
        if let value = UserDefaults.standard.string(forKey: "BCWVariant") {
            return value == "appStore" ? .appStore : .github
        }
        #endif
        #if APPSTORE
        return .appStore
        #else
        return .github
        #endif
    }()

    static var isAppStore: Bool { current == .appStore }

    /// Nome mostrato in Impostazioni › Generale.
    var title: String { self == .appStore ? "App Store" : "GitHub" }
}

/// BCW+: l'acquisto unico (non consumabile, 2,99 €) che nella build dell'App Store sblocca la scheda
/// Orario (con l'attività in diretta) e i widget. Nella build GitHub è tutto sbloccato.
///
/// Lo stato viene da StoreKit 2 (`Transaction.currentEntitlements`, poi `Transaction.updates` per
/// acquisti fatti altrove, rimborsi e "Chiedi di acquistare") ed è tenuto anche in UserDefaults, così
/// all'avvio senza rete l'app è subito giusta. Tutto ciò che dipende dall'acquisto legge `isUnlocked`
/// (osservabile): dopo il pagamento la scheda Orario compare, i widget si ridisegnano (l'istantanea dei
/// widget cambia e `WidgetExporter` ricarica le linee temporali) e l'attività in diretta può partire.
///
/// Acquisto promosso (4.1): BCW+ può comparire sulla pagina dell'App Store (App Store Connect › BCW+ ›
/// App Store Promotion). Toccandolo iOS apre l'app e consegna un `PurchaseIntent`, ascoltato dall'avvio
/// (`start()` in `BCWApp.init`): la richiesta resta in `pendingRequest` finché `PlusRequestPresenter` (in
/// `RootView`) non può mostrare la schermata di BCW+, che avvia subito l'acquisto. Non serve il delegato di
/// StoreKit 1 (`paymentQueue(_:shouldAddStorePayment:for:)`): con StoreKit 2 basta `PurchaseIntent`.
/// Codici (4.1): "Riscatta un codice" (`PlusCodeRedemption`) apre il foglio di sistema; il codice arriva
/// come una transazione (risposta del foglio o `Transaction.updates`) e mostra il grazie come un acquisto.
@Observable
final class PlusStore {
    static let shared = PlusStore()

    /// Identificativo del prodotto in App Store Connect (non consumabile).
    static let productID = "com.bcw_classeviva.app.plus"
    /// Prezzo mostrato finché l'App Store non risponde (quello di listino in Italia).
    static let fallbackPrice = "2,99\u{00A0}€"
    private static let purchasedKey = "plusPurchased"
    private static let log = Logger(subsystem: "com.bcw-classeviva.app", category: "BCWPlus")

    enum Outcome: Equatable {
        case purchased
        /// In attesa di approvazione ("Chiedi di acquistare" o un pagamento da confermare).
        case pending
        case cancelled
        case failed(String)
    }

    /// Acquisto fatto e non rimborsato.
    var isPurchased: Bool {
        #if !APPSTORE
        // Menu di debug: la build dell'App Store simulata, con o senza BCW+.
        switch DebugOverrides.shared.plus {
        case .automatic: break
        case .appStoreLocked: return false
        case .appStoreUnlocked: return true
        }
        #endif
        return purchased
    }
    /// L'acquisto come lo dice l'App Store (e UserDefaults all'avvio).
    private var purchased: Bool
    /// Il prodotto dell'App Store (prezzo nella valuta dell'utente), quando è arrivato.
    private(set) var product: Product?
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    /// La schermata dell'acquisto è aperta (`PlusPaywallView`, in `RootView`).
    var isPaywallPresented = false
    /// La schermata si apre direttamente sul grazie (BCW+ arrivata da fuori, per esempio con un codice).
    var opensOnThanks = false
    /// Acquisto promosso da avviare appena la schermata di BCW+ è aperta (`PlusPaywallView` lo azzera).
    var promotedPurchase: UUID?
    /// Richiesta in attesa di un momento adatto (niente introduzione, blocco o altri fogli aperti):
    /// la mostra `PlusRequestPresenter`.
    private(set) var pendingRequest: PendingRequest?

    enum PendingRequest: Equatable {
        /// Acquisto promosso sull'App Store: schermata di BCW+ e acquisto avviato.
        case promotedPurchase
        /// BCW+ è arrivata senza il pulsante della schermata (codice, "Chiedi di acquistare"): il grazie.
        case thanks
        /// Solo un avviso (BCW+ già attiva, build GitHub).
        case notice(String)
    }

    @ObservationIgnored private var started = false
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var intents: Task<Void, Never>?

    /// Orario, widget e attività in diretta sono disponibili.
    var isUnlocked: Bool { !BuildVariant.isAppStore || isPurchased }

    /// Prezzo nella valuta dell'utente (o quello di listino finché l'App Store non risponde).
    var price: String { product?.displayPrice ?? Self.fallbackPrice }

    private init() {
        var purchased = UserDefaults.standard.bool(forKey: Self.purchasedKey)
        #if DEBUG
        // Per le prove: `-BCWPlus locked|unlocked` (non salvato, StoreKit non lo cambia).
        if let forced = UserDefaults.standard.string(forKey: "BCWPlus") { purchased = forced == "unlocked" }
        #endif
        self.purchased = purchased
    }

    /// All'avvio (`BCWApp.init`, prima possibile: aprendo l'app a freddo dall'App Store l'acquisto promosso
    /// arriva da qui): acquisti promossi, aggiornamenti delle transazioni, stato dall'App Store e prezzo.
    func start() {
        guard !started else { return }
        started = true
        // Anche nella build GitHub, che ha lo stesso identificativo: se è installata lei, toccando BCW+
        // sull'App Store si apre questa build, che non deve far pagare nulla (`receivePurchaseIntent`).
        intents = Task { [weak self] in
            for await intent in PurchaseIntent.intents {
                await self?.receivePurchaseIntent(productID: intent.product.id, product: intent.product)
            }
        }
        #if DEBUG
        // Per le prove: `-BCWPurchaseIntentTest YES` fa arrivare un acquisto promosso finto all'avvio, o dopo
        // `-BCWPurchaseIntentDelay N` secondi (per provarlo con un foglio aperto o con l'app bloccata).
        if UserDefaults.standard.bool(forKey: "BCWPurchaseIntentTest") {
            let delay = UserDefaults.standard.double(forKey: "BCWPurchaseIntentDelay")
            Task { [weak self] in
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                await self?.receivePurchaseIntent(productID: Self.productID, product: nil)
            }
        }
        #endif
        guard BuildVariant.compiled == .appStore else { return }
        // Avviata in background prima del primo sblocco (aggiornamento in background, attività in diretta
        // programmata) le preferenze non si leggono né si scrivono: le transazioni si seguono quando i dati
        // diventano leggibili (in background il processo esce prima, `ProtectedData`). Gli acquisti promossi
        // arrivano solo con il dispositivo sbloccato.
        if ProtectedData.isAvailableAtLaunch {
            startTransactions()
        } else {
            NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                   object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.startTransactions() }
            }
        }
    }

    /// Aggiornamenti delle transazioni, stato dall'App Store e prezzo (una volta sola).
    private func startTransactions() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task {
            await refreshEntitlements()
            await loadProduct()
        }
    }

    /// Apre la schermata dell'acquisto (banner delle Impostazioni, scheda Orario, introduzione, widget).
    func presentPaywall() {
        guard BuildVariant.isAppStore, !isPurchased else { return }
        opensOnThanks = false
        isPaywallPresented = true
    }

    #if !APPSTORE
    /// Menu di debug: apre la schermata di BCW+ (o il grazie) in qualsiasi stato, anche nella build GitHub.
    func debugPresentPaywall(thanks: Bool) {
        opensOnThanks = thanks
        isPaywallPresented = true
    }

    /// Menu di debug: un acquisto promosso finto, come toccando BCW+ sulla pagina dell'App Store.
    func debugPromotedPurchase() async {
        await receivePurchaseIntent(productID: Self.productID, product: nil)
    }
    #endif

    // MARK: Acquisto promosso

    private static let alreadyActiveNotice = "BCW+ è già attiva su questo Apple ID"

    /// Un acquisto avviato fuori dall'app (BCW+ toccata sulla pagina dell'App Store o nei risultati della
    /// ricerca). Con BCW+ già attiva niente secondo acquisto, solo un avviso; nella build GitHub, dove è
    /// tutto sbloccato, un avviso che spiega che non serve (pagando non si sbloccherebbe nulla in più).
    private func receivePurchaseIntent(productID: String, product intentProduct: Product?) async {
        Self.log.info("Acquisto promosso: \(productID, privacy: .public)")
        #if DEBUG
        print("BCW-PLUS acquisto promosso \(productID)")
        #endif
        guard productID == Self.productID else { return }
        guard BuildVariant.isAppStore else {
            pendingRequest = .notice("Questa è la build GitHub: BCW+ è già inclusa, non serve acquistarla")
            return
        }
        // Lo stesso prodotto, già con il prezzo: l'acquisto usa questo.
        if product == nil, let intentProduct { product = intentProduct }
        // Lo stato salvato può essere vecchio (per esempio, primo avvio dopo l'installazione).
        await refreshEntitlements()
        pendingRequest = isPurchased ? .notice(Self.alreadyActiveNotice) : .promotedPurchase
    }

    /// Mostra la richiesta in attesa (da `PlusRequestPresenter`, quando si può). Restituisce il testo
    /// dell'avviso da mostrare, se la richiesta è solo un avviso.
    func presentPendingRequest() -> String? {
        guard let request = pendingRequest else { return nil }
        pendingRequest = nil
        switch request {
        case let .notice(text):
            return text
        case .promotedPurchase:
            guard !isPurchased else { return Self.alreadyActiveNotice }
            // Con la schermata già aperta l'acquisto parte lì (`PlusPaywallView`, `promotedPurchase`).
            if !isPaywallPresented {
                opensOnThanks = false
                isPaywallPresented = true
            }
            promotedPurchase = UUID()
        case .thanks:
            guard isPurchased, !isPaywallPresented else { return nil }
            opensOnThanks = true
            isPaywallPresented = true
        }
        return nil
    }

    /// BCW+ è appena arrivata senza il pulsante della schermata: il grazie, come dopo un acquisto. Con la
    /// schermata aperta ci pensa lei (`onChange` di `isPurchased`).
    private func requestThanks() {
        // "Ripristina acquisti" (dalle Impostazioni) ha già il suo avviso: niente grazie.
        guard !isPaywallPresented, !isRestoring else { return }
        pendingRequest = .thanks
    }

    /// Da `Transaction.updates` il grazie solo per un acquisto recente: uno vecchio che arriva da lì (per
    /// esempio al primo avvio su un dispositivo nuovo) è un ripristino, non una novità.
    private static let thanksWindow: TimeInterval = 2 * 86_400

    // MARK: Codici

    /// Risposta del foglio dei codici da iOS 27 (`offerCodeRedemption(options:…)`): la transazione del
    /// codice riscattato.
    func codeRedeemed(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case let .verified(transaction) = result, transaction.productID == Self.productID else {
            await codeRedemptionFinished()
            return
        }
        await apply(transaction)
    }

    /// Foglio dei codici chiuso (iOS 26, senza la transazione): il codice arriva da `Transaction.updates`,
    /// ma lo stato si rilegge anche qui, nel caso sia già passato.
    func codeRedemptionFinished() async {
        let wasPurchased = isPurchased
        await refreshEntitlements()
        if !wasPurchased && isPurchased { requestThanks() }
    }

    /// Acquisto, ripristino e codici senza StoreKit: `-BCWPlusSimulate YES` (DEBUG) o la build dell'App Store
    /// simulata dal menu di debug (build GitHub, che non ha un prodotto da comprare).
    static var simulatesStore: Bool {
        #if !APPSTORE
        if DebugOverrides.shared.simulatesAppStore { return true }
        #endif
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "BCWPlusSimulate")
        #else
        return false
        #endif
    }

    #if DEBUG || !APPSTORE
    /// Senza StoreKit (`simulatesStore`) "Riscatta un codice" non apre il foglio di sistema: dopo un secondo
    /// BCW+ arriva come da un codice (stesso percorso, con il grazie).
    func simulateCodeRedemption() async {
        try? await Task.sleep(for: .seconds(1))
        print("BCW-PLUS codice di prova riscattato")
        let wasPurchased = isPurchased
        setPurchased(true)
        if !wasPurchased { requestThanks() }
    }
    #endif

    func loadProduct() async {
        guard BuildVariant.isAppStore, product == nil, !Self.simulatesStore else { return }
        do {
            product = try await Product.products(for: [Self.productID]).first
        } catch {
            Self.log.error("Prodotto non caricato: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Rilegge dall'App Store gli acquisti validi su questo account.
    func refreshEntitlements() async {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "BCWPlus") != nil { return }
        #endif
        if Self.simulatesStore { return }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        setPurchased(owned)
        syncPromotion()
    }

    /// Acquisto con l'azione di SwiftUI (`@Environment(\.purchase)`, che sa in che finestra mostrare la
    /// conferma dell'App Store).
    func purchase(with action: PurchaseAction) async -> Outcome {
        guard !isPurchasing else { return .cancelled }
        isPurchasing = true
        defer { isPurchasing = false }
        if Self.simulatesStore {
            try? await Task.sleep(for: .seconds(1))
            setPurchased(true)
            return .purchased
        }
        await loadProduct()
        guard let product else {
            return .failed("L'App Store non risponde. Controlla la connessione e riprova.")
        }
        do {
            switch try await action(product) {
            case let .success(verification):
                guard case let .verified(transaction) = verification else {
                    return .failed("L'App Store non ha potuto verificare l'acquisto. Riprova più tardi.")
                }
                await transaction.finish()
                setPurchased(true)
                syncPromotion()
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            Self.log.error("Acquisto non riuscito: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    /// "Ripristina acquisti": sincronizza con l'App Store (può chiedere l'Apple ID). `true` se BCW+ c'è.
    func restore() async -> Bool {
        isRestoring = true
        defer { isRestoring = false }
        if Self.simulatesStore {
            try? await Task.sleep(for: .seconds(1))
            return isPurchased
        }
        try? await AppStore.sync()
        await refreshEntitlements()
        return isPurchased
    }

    /// Transazioni arrivate senza il pulsante della schermata: codici riscattati (anche sull'App Store o con
    /// un collegamento), "Chiedi di acquistare" approvato, acquisti su un altro dispositivo, rimborsi.
    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case let .verified(transaction) = result, transaction.productID == Self.productID else { return }
        await apply(transaction)
    }

    private func apply(_ transaction: StoreKit.Transaction) async {
        let wasPurchased = isPurchased
        setPurchased(transaction.revocationDate == nil)
        await transaction.finish()
        syncPromotion()
        if !wasPurchased && isPurchased && transaction.purchaseDate.timeIntervalSinceNow > -Self.thanksWindow {
            requestThanks()
        }
    }

    /// Sulla pagina dell'App Store vista da questo dispositivo BCW+ non va più promossa dopo l'acquisto
    /// (`Product.PromotionInfo`); senza acquisto vale quanto scelto in App Store Connect. Si chiede solo
    /// quando cambia (l'ultimo valore riuscito resta in UserDefaults).
    private func syncPromotion() {
        guard BuildVariant.isAppStore else { return }
        #if DEBUG
        if UserDefaults.standard.string(forKey: "BCWPlus") != nil { return }
        #endif
        if Self.simulatesStore { return }
        let key = "plusPromotionVisibility"
        let wanted: Product.PromotionInfo.Visibility = isPurchased ? .hidden : .appStoreConnectDefault
        let saved = UserDefaults.standard.object(forKey: key) as? Int
        // Senza nulla di salvato e senza acquisto vale già quello di App Store Connect.
        guard saved != wanted.rawValue, saved != nil || isPurchased else { return }
        Task {
            do {
                try await Product.PromotionInfo.updateProductVisibility(wanted, for: Self.productID)
                UserDefaults.standard.set(wanted.rawValue, forKey: key)
            } catch {
                Self.log.error("Promozione non aggiornata: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func setPurchased(_ purchased: Bool) {
        guard purchased != isPurchased else { return }
        #if !APPSTORE
        // Build dell'App Store simulata dal menu di debug: l'acquisto finto cambia la prova, non lo stato salvato.
        if DebugOverrides.shared.simulatesAppStore {
            withAnimation(Motion.spatial) { DebugOverrides.shared.plus = purchased ? .appStoreUnlocked : .appStoreLocked }
            if purchased, pendingRequest == .promotedPurchase { pendingRequest = nil }
            return
        }
        #endif
        withAnimation(Motion.spatial) { self.purchased = purchased }
        // Un acquisto promosso ancora in attesa (per esempio durante l'introduzione) non serve più: senza,
        // dopo un acquisto fatto a mano diventava l'avviso "BCW+ è già attiva".
        if purchased, pendingRequest == .promotedPurchase { pendingRequest = nil }
        UserDefaults.standard.set(purchased, forKey: Self.purchasedKey)
        Self.log.info("BCW+ \(purchased ? "attiva" : "non attiva", privacy: .public)")
    }
}
