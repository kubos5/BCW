import Foundation
import OSLog
import StoreKit
import SwiftUI
import WatchKit
import WidgetKit

// Versioni per Apple Watch dei tipi dell'app per iPhone che il codice comune usa (`AppModel`,
// `WidgetExporter`, `ClassevivaClient`, `Preferences`…) e che là dipendono da UIKit, BackgroundTasks o dal
// menu di debug. Stessi nomi e stesse firme, così il codice comune resta uguale.

// MARK: - Build e BCW+

enum BuildVariant {
    case github, appStore

    static var current: BuildVariant {
        #if APPSTORE
        return .appStore
        #else
        return .github
        #endif
    }

    static var isAppStore: Bool { current == .appStore }

    var title: String { self == .appStore ? "App Store" : "GitHub" }
}

/// BCW+ su Apple Watch: nella build dell'App Store BCW Companion è un'esclusiva di BCW+ (richiesta
/// dell'utente). Lo sblocco viene da StoreKit (stesso acquisto dell'iPhone: l'app per l'orologio fa parte
/// della stessa app) o, se StoreKit non risponde, dall'iPhone (`CompanionLink.phonePlusUnlocked`).
@Observable
final class PlusStore {
    static let shared = PlusStore()

    static let productID = "com.bcw_classeviva.app.plus"
    static let fallbackPrice = "2,99\u{00A0}€"
    private static let purchasedKey = "plusPurchased"
    private static let log = Logger(subsystem: "com.bcw-classeviva.app", category: "BCWPlus")

    private(set) var isPurchased: Bool {
        didSet { UserDefaults.standard.set(isPurchased, forKey: Self.purchasedKey) }
    }
    private(set) var product: Product?
    private(set) var isWorking = false
    var message: String?

    @ObservationIgnored private var updates: Task<Void, Never>?

    private init() {
        isPurchased = UserDefaults.standard.bool(forKey: Self.purchasedKey)
    }

    /// BCW Companion si può usare: build GitHub, BCW+ acquistata qui o sull'iPhone.
    var isUnlocked: Bool {
        !BuildVariant.isAppStore || isPurchased || CompanionLink.shared.phonePlusUnlocked
    }

    var price: String { product?.displayPrice ?? Self.fallbackPrice }

    /// Sull'orologio non c'è la schermata dell'acquisto dell'iPhone: la scheda bloccata ha il suo pulsante.
    func presentPaywall() {}

    func start() {
        guard BuildVariant.isAppStore, updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case let .verified(transaction) = result {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task {
            await refreshEntitlements()
            product = try? await Product.products(for: [Self.productID]).first
        }
    }

    func refreshEntitlements() async {
        var found = false
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                found = true
            }
        }
        isPurchased = found
    }

    func purchase() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            if product == nil { product = try await Product.products(for: [Self.productID]).first }
            guard let product else {
                message = "BCW+ non è disponibile ora. Riprova più tardi."
                return
            }
            switch try await product.purchase() {
            case let .success(.verified(transaction)):
                await transaction.finish()
                isPurchased = true
            case .success(.unverified):
                message = "Acquisto non verificato."
            case .pending:
                message = "Acquisto in attesa di approvazione."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            Self.log.error("Acquisto non riuscito: \(error.localizedDescription, privacy: .public)")
            message = error.localizedDescription
        }
    }

    func restore() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        try? await AppStore.sync()
        await refreshEntitlements()
        if !isPurchased { message = "Nessun acquisto di BCW+ da ripristinare." }
    }
}

// MARK: - Menu di debug

/// Il menu di debug è solo nell'app per iPhone: qui le prove sono sempre spente.
@Observable
final class DebugOverrides {
    static let shared = DebugOverrides()

    let nowMinute: Int? = nil
    let demoParent = false
    let widgetNowLesson = false
    let simulatesAppStore = false

    func simulateNetwork() async throws {}
}

// MARK: - Dati protetti

/// Come `ProtectedData` dell'app per iPhone: avviato in background prima del primo sblocco, l'orologio non
/// legge preferenze né Portachiavi.
enum ProtectedData {
    static let isAvailableAtLaunch: Bool = {
        guard let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first,
              let bundleID = Bundle.main.bundleIdentifier else { return true }
        let url = library.appendingPathComponent("Preferences/\(bundleID).plist")
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        return (try? FileHandle(forReadingFrom: url)) != nil
    }()
}

// MARK: - Aggiornamento in background

/// Aggiornamento in background di watchOS (`WKApplication.scheduleBackgroundRefresh`): novità con le
/// loro notifiche e complicazioni, anche con l'iPhone lontano. watchOS ne concede circa quattro all'ora
/// alle app con una complicazione sul quadrante.
enum BackgroundRefresh {
    static let newsInterval: TimeInterval = 15 * 60
    private static let log = Logger(subsystem: "com.bcw-classeviva.app", category: "BackgroundRefresh")

    @MainActor
    static func wantsNews(_ model: AppModel) -> Bool {
        !model.preferences.newsNotifications.isEmpty && model.phase == .signedIn && !model.isDemo
    }

    /// Chiede il prossimo aggiornamento: tra 15 minuti con le notifiche delle novità, altrimenti tra
    /// un'ora (per le complicazioni).
    @MainActor
    static func schedule(model: AppModel) {
        guard model.phase == .signedIn else { return }
        let interval = wantsNews(model) ? newsInterval : 60 * 60
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: Date(timeIntervalSinceNow: interval),
                                                         userInfo: nil) { error in
            if let error {
                log.error("Aggiornamento in background non programmato: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    @MainActor
    static func run(model: AppModel) async {
        if model.phase == .launching { model.bootstrap() }
        schedule(model: model)
        if model.phase == .signedIn, !model.isDemo {
            await model.refreshAll()
            model.widgets.export()
        }
        schedule(model: model)
    }

    @MainActor
    static var isUnavailable: Bool { false }
}
