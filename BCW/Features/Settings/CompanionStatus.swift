import SwiftUI

/// Come sta BCW Companion, per la card in cima a Impostazioni › Companion: il segno sull'orologio disegnato, il
/// titolo e che cosa fare.
enum CompanionStatus: String, CaseIterable, Identifiable {
    /// L'orologio risponde adesso.
    case connected
    /// Installata e sentita di recente.
    case synced
    /// Installata, ma nessun messaggio da più di due settimane.
    case quiet
    /// Installata ma mai aperta (nessun messaggio dall'orologio).
    case neverOpened
    /// Aperta, ma senza nessun account.
    case needsAccount
    case notInstalled
    case unpaired
    /// Build dell'App Store senza BCW+.
    case locked
    /// Il collegamento di iOS con l'orologio non parte.
    case failed
    case loading

    var id: String { rawValue }

    /// Dopo quanto silenzio si avvisa: le notizie arrivano a ogni apertura e a ogni aggiornamento in background.
    private static let quietAfter: TimeInterval = 14 * 24 * 3600

    static func current(_ link: CompanionLink) -> CompanionStatus {
        #if !APPSTORE
        if let simulated = DebugOverrides.shared.companion { return simulated }
        #endif
        if BuildVariant.isAppStore && !PlusStore.shared.isUnlocked { return .locked }
        if link.activationFailed { return .failed }
        if !link.isActivated { return .loading }
        if !link.isPaired { return .unpaired }
        if !link.isWatchAppInstalled { return .notInstalled }
        if let info = link.watchInfo, info.accountName == nil { return .needsAccount }
        if link.isReachable { return .connected }
        guard let last = link.lastReceived else { return .neverOpened }
        return Date().timeIntervalSince(last) > quietAfter ? .quiet : .synced
    }

    var title: String {
        switch self {
        case .connected: "Collegata"
        case .synced: "Sincronizzata"
        case .quiet: "Non si sente da un po'"
        case .neverOpened: "Da aprire la prima volta"
        case .needsAccount: "Manca l'accesso"
        case .notInstalled: "Non installata"
        case .unpaired: "Nessun Apple Watch"
        case .locked: "Inclusa in BCW+"
        case .failed: "Collegamento assente"
        case .loading: "Controllo…"
        }
    }

    /// Una frase sotto il titolo, dove non ci sono notizie dall'orologio da mostrare.
    var message: String? {
        switch self {
        case .connected, .synced: nil
        case .quiet: "Apri BCW Companion sull'orologio per aggiornarla."
        case .neverOpened: "È sull'orologio, ma non si è ancora fatta sentire."
        case .needsAccount: "Mandale gli account di questo iPhone, o accedi dall'orologio."
        case .notInstalled: "L'Apple Watch è abbinato, ma BCW Companion non c'è ancora."
        case .unpaired: "Quando ne abbini uno a questo iPhone, qui trovi il suo stato."
        case .locked: "Registro, orario e voti al polso, anche senza iPhone."
        case .failed: "iOS non riesce a parlare con l'orologio. Riapri BCW o riavvia l'iPhone."
        case .loading: "Cerco il tuo Apple Watch."
        }
    }

    var icon: String {
        switch self {
        case .connected, .synced: "check"
        case .quiet, .neverOpened: "?"
        case .needsAccount: "person"
        case .notInstalled, .failed: "x"
        case .unpaired: "plus"
        case .locked: "lock"
        case .loading: "refresh"
        }
    }

    var tone: DeviceTone {
        switch self {
        case .connected, .synced: .good
        case .quiet, .neverOpened, .needsAccount: .fair
        case .notInstalled, .failed: .poor
        case .unpaired: .muted
        case .loading: .neutral
        case .locked: .accent
        }
    }

    /// Forma del segno sullo schermo.
    var shape: MaterialShapeName {
        switch self {
        case .connected, .synced: .cookie9Sided
        case .quiet, .neverOpened: .cookie6Sided
        case .needsAccount: .pentagon
        case .notInstalled, .failed: .cookie4Sided
        case .unpaired, .loading: .circle
        case .locked: .clover4Leaf
        }
    }

    /// La forma grande dietro l'orologio.
    var backdrop: MaterialShapeName {
        switch tone {
        case .good, .muted: .cookie12Sided
        case .fair: .cookie7Sided
        case .poor: .softBurst
        case .accent: .clover8Leaf
        case .neutral: .sunny
        }
    }

    /// Contenitore del tono, per la forma grande dietro l'orologio.
    var container: Color {
        switch tone {
        case .good: Theme.goodContainer
        case .fair: Theme.fairContainer
        case .poor: Theme.poorContainer
        case .neutral, .muted: Theme.surfaceContainerHighest
        case .accent: Theme.primaryContainer
        }
    }

    /// BCW Companion è sull'orologio: si vedono le sue impostazioni.
    var isInstalled: Bool {
        switch self {
        case .connected, .synced, .quiet, .neverOpened, .needsAccount: true
        case .notInstalled, .unpaired, .locked, .failed, .loading: false
        }
    }
}

#if !APPSTORE
extension CompanionWatchInfo {
    /// Per le prove con uno stato simulato (menu di debug, solo aspetto).
    static func sample(_ status: CompanionStatus) -> CompanionWatchInfo {
        var info = CompanionWatchInfo(version: "4.2", build: "5")
        guard status != .needsAccount else { return info }
        info.accountName = "Giulia Esposito"
        info.accountInitials = "GE"
        info.accountCount = 2
        info.cloudUser = "giulia"
        info.refreshedAt = Date(timeIntervalSinceNow: -26 * 60)
        return info
    }
}
#endif

// MARK: - Account da inviare

/// Un account nell'elenco del dialogo "Accedere su Apple Watch?".
struct CompanionTransferAccount: Identifiable, Equatable {
    let id: String
    let name: String
    let detail: String
    /// Iniziali (`nil`: l'account BCW, con la nuvola).
    var initials: String?
}

extension CompanionLink {
    /// Ciò che parte per l'orologio, il primo è quello mostrato nell'animazione: l'account BCW con quanti account
    /// ha abbinati, poi quelli salvati sul dispositivo (prima quello in uso), senza gli SPID e CIE.
    var transferAccounts: [CompanionTransferAccount] {
        #if !APPSTORE
        if DebugOverrides.shared.companion != nil {
            return [.init(id: "1", name: "Giulia Esposito", detail: "Liceo scientifico G. Galilei", initials: "GE"),
                    .init(id: "2", name: "Marco Esposito", detail: "Istituto comprensivo 3", initials: "ME")]
        }
        #endif
        guard let model else { return [] }
        var result: [CompanionTransferAccount] = []
        if let cloud = model.cloud {
            let count = model.accounts.filter(model.isLinked).count
            result.append(.init(id: "cloud", name: cloud.user.username,
                                detail: "Account BCW con \(count) account Classeviva"))
        }
        let active = model.isDemo ? nil : model.activeAccount?.id
        let local = Self.sendableAccounts.sorted { first, _ in first.id == active }
        result += local.map { .init(id: $0.id, name: $0.name, detail: $0.detail, initials: $0.initials) }
        return result
    }

    /// Le iniziali che volano dall'iPhone all'orologio.
    var transferInitials: String? {
        if let model, model.isCloud {
            let linked = model.accounts.filter(model.isLinked)
            if let account = linked.first(where: { $0.id == model.activeAccountID }) ?? linked.first { return account.initials }
        }
        return transferAccounts.first(where: { $0.initials != nil })?.initials ?? model.map { String($0.displayName.prefix(1)) }
    }
}
