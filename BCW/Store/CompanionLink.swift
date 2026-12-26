import Foundation
import SwiftUI
import UserNotifications
import WatchConnectivity
#if os(iOS)
import UIKit
#endif

/// Collegamento tra BCW per iPhone e BCW Companion su Apple Watch (WatchConnectivity). Comune ai due
/// target: le parti che valgono solo da un lato stanno dentro `#if os(iOS)` / `#if os(watchOS)`.
///
/// BCW Companion è indipendente (accede da sé a Classeviva e all'account BCW): il collegamento serve a
/// tenere allineati i due dispositivi quando si raggiungono, e a nient'altro.
///
/// - **Impostazioni condivise** (`shared`): le stesse dell'account BCW (`Preferences.syncedValues` e
///   `ThemeStore.syncedValues`, senza l'icona dell'app), chiave per chiave: vince la modifica più recente
///   (`SettingsLedger`). A parità vince l'iPhone, così un orologio appena installato prende le scelte già
///   fatte sul telefono. Con le impostazioni separate (`Preferences.companionSharesSettings`) passano solo
///   i compiti fatti (`SyncCategory.companionAlwaysShared`).
/// - **Impostazioni dell'orologio** (`watch`): tutte quelle che BCW Companion usa, comprese le sue
///   (notifiche, impostazioni separate). L'orologio ne è la fonte; l'iPhone ne tiene una copia per
///   Impostazioni › Companion e la cambia da lì.
/// - **Orario** degli account salvati sul dispositivo (non quelli dell'account BCW, che passano dal
///   server): stesso account Classeviva = stesso orario, vince il salvataggio più recente. Gli id degli
///   account sono diversi sui due dispositivi: conta il profilo (nome utente e codice).
/// - Dall'iPhone anche i colori del tema (per un colore d'accento scelto a mano, che l'orologio non sa
///   calcolare), BCW+ e quando ha controllato le novità; su richiesta dell'orologio, dopo una conferma
///   sull'iPhone, gli account ("Accedi con l'iPhone").
/// - Dall'orologio come sta BCW Companion (`CompanionWatchInfo`: account in uso, versione, ultimo
///   aggiornamento) per la card in cima a Impostazioni › Companion.
@Observable
final class CompanionLink {
    static let shared = CompanionLink()

    enum AccountRequest: Equatable {
        case idle
        case waiting
        case failed(String)
    }

    /// WatchConnectivity è attivo (sull'iPad non c'è).
    private(set) var isActivated = false
    /// iPhone: c'è un Apple Watch abbinato.
    private(set) var isPaired = false
    /// iPhone: BCW Companion è installata sull'orologio.
    private(set) var isWatchAppInstalled = false
    /// Apple Watch: BCW è installata sull'iPhone.
    private(set) var isCompanionAppInstalled = false
    /// L'altro dispositivo risponde subito (app aperta o raggiungibile in background).
    private(set) var isReachable = false
    /// Ultimo messaggio ricevuto dall'altro dispositivo.
    private(set) var lastReceived: Date? {
        didSet { UserDefaults.standard.set(lastReceived, forKey: Keys.lastReceived) }
    }
    /// Apple Watch: richiesta degli account all'iPhone.
    private(set) var accountRequest: AccountRequest = .idle
    #if os(iOS)
    /// Perché è aperto il dialogo degli account (`CompanionAccountsPopup`, in `RootView`).
    enum AccountPrompt: Equatable {
        /// L'orologio li ha chiesti con "Accedi con l'iPhone".
        case requested
        /// "Invia account" in Impostazioni › Companion.
        case offered
    }

    /// A che punto è l'invio degli account.
    enum AccountTransfer: Equatable {
        case idle, sending
        /// L'orologio li ha ricevuti e ci è entrato.
        case delivered
        /// Non risponde: arriveranno all'apertura di BCW Companion.
        case queued
    }

    private(set) var accountPrompt: AccountPrompt?
    private(set) var accountTransfer = AccountTransfer.idle
    /// L'attivazione di WatchConnectivity è fallita.
    private(set) var activationFailed = false
    /// "Sincronizza" aspetta la risposta dell'orologio.
    private(set) var isSyncing = false
    /// Come sta BCW Companion, detto dall'orologio l'ultima volta (`nil`: mai sentita).
    private(set) var watchInfo: CompanionWatchInfo? {
        didSet {
            if let watchInfo { Self.save(watchInfo, Keys.watchInfo) } else { UserDefaults.standard.removeObject(forKey: Keys.watchInfo) }
        }
    }
    @ObservationIgnored private var transferTimeout: Task<Void, Never>?
    @ObservationIgnored private var syncTimeout: Task<Void, Never>?
    #endif
    /// iPhone: impostazioni di BCW Companion (copia di quelle dell'orologio, cambiabile da qui).
    private(set) var watchSettings: [String: JSONValue] = [:]
    /// Apple Watch: BCW+ è sbloccata sull'iPhone (build dell'App Store).
    private(set) var phonePlusUnlocked: Bool {
        didSet { UserDefaults.standard.set(phonePlusUnlocked, forKey: Keys.phonePlus) }
    }

    #if !APPSTORE
    /// Menu di debug: esito dell'ultima prova del collegamento.
    enum Ping: Equatable {
        case none, waiting
        case answered(milliseconds: Int)
        case failed
    }

    private(set) var ping = Ping.none
    /// iPhone: prove attive sull'orologio e la sua diagnostica (`nil` finché non risponde).
    private(set) var watchDebug: CompanionDebugState?
    private(set) var watchReport: String?
    @ObservationIgnored private var pingTimeout: Task<Void, Never>?
    #endif

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private let delegate = CompanionSessionDelegate()
    @ObservationIgnored private var sharedLedger: SettingsLedger
    @ObservationIgnored private var watchLedger: SettingsLedger
    /// Ultimo salvataggio dell'orario per account (id di questo dispositivo).
    @ObservationIgnored private var timetableStamps: [String: Date]
    /// Novità controllate dall'iPhone: quando e di che tipo (Apple Watch).
    @ObservationIgnored private var phoneNews: (date: Date, kinds: Set<String>)?
    @ObservationIgnored private var publishTask: Task<Void, Never>?
    @ObservationIgnored private var requestTimeout: Task<Void, Never>?
    @ObservationIgnored private var applying = false

    private enum Keys {
        static let shared = "companion.sharedLedger"
        static let watch = "companion.watchLedger"
        static let timetables = "companion.timetableStamps"
        static let phonePlus = "companion.phonePlusUnlocked"
        static let phoneNews = "companion.phoneNews"
        static let lastReceived = "companion.lastReceived"
        static let watchInfo = "companion.watchInfo"
    }

    /// Impostazioni solo dell'orologio, oltre a quelle sincronizzate.
    static let watchOnlyKeys = ["newsNotifications", "notificationsHideDetails", "companionSharesSettings"]

    /// Le novità controllate dall'iPhone valgono per l'orologio per questo tempo.
    private static let phoneNewsValidity: TimeInterval = 45 * 60

    private init() {
        let defaults = UserDefaults.standard
        sharedLedger = Self.load(Keys.shared) ?? SettingsLedger()
        watchLedger = Self.load(Keys.watch) ?? SettingsLedger()
        timetableStamps = Self.load(Keys.timetables) ?? [:]
        phonePlusUnlocked = defaults.bool(forKey: Keys.phonePlus)
        lastReceived = defaults.object(forKey: Keys.lastReceived) as? Date
        if let news: StoredNews = Self.load(Keys.phoneNews) { phoneNews = (news.date, Set(news.kinds)) }
        #if os(iOS)
        watchSettings = watchLedger.values
        watchInfo = Self.load(Keys.watchInfo)
        #endif
        #if os(watchOS) && DEBUG
        // Per gli screenshot: `-BCWPhoneRequest YES`, come dopo "Accedi con l'iPhone".
        if UserDefaults.standard.bool(forKey: "BCWPhoneRequest") { accountRequest = .waiting }
        #endif
    }

    // MARK: Avvio

    /// Avvia il collegamento (all'avvio dell'app, dopo `AppModel.bootstrap`).
    func start(model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        model.onSettingsChanged = { [weak self] in self?.settingsChanged() }
        model.onTimetableSaved = { [weak self] owner in self?.timetableSaved(owner: owner) }
        model.preferences.onCompanionChange = { [weak self] in self?.companionSettingChanged() }
        #if os(watchOS)
        NewsNotifications.delivers = { [weak self] kind in self?.delivers(kind) ?? true }
        #endif
        // Prima volta: le impostazioni di adesso contano come "mai cambiate" (a parità vince l'iPhone).
        refreshSharedLedger(initial: sharedLedger.values.isEmpty)
        #if os(watchOS)
        refreshWatchLedger(initial: watchLedger.values.isEmpty)
        #endif
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = delegate
        session.activate()
        observeState()
    }

    /// Lo stato della sessione è cambiato (attivazione, orologio abbinato, app installata, raggiungibile).
    fileprivate func sessionChanged(failed: Bool = false) {
        let session = WCSession.default
        isActivated = session.activationState == .activated
        isReachable = isActivated && session.isReachable
        #if os(iOS)
        activationFailed = failed && !isActivated
        isPaired = isActivated && session.isPaired
        isWatchAppInstalled = isPaired && session.isWatchAppInstalled
        #else
        isCompanionAppInstalled = isActivated && session.isCompanionAppInstalled
        #endif
        if isActivated {
            // Le ultime notizie ricevute mentre l'app era chiusa.
            if let data = session.receivedApplicationContext["p"] as? Data { receive(data) }
            publishNow()
            sendAllTimetables()
        }
    }

    /// Ripubblica quando cambia qualcosa che l'altro dispositivo mostra: aggiornamento dei dati (per le
    /// novità), BCW+, colori del tema.
    private func observeState() {
        withObservationTracking {
            _ = model?.lastUpdated
            _ = model?.preferences.newsNotifications
            _ = PlusStore.shared.isUnlocked
            _ = ThemeStore.shared.values.dark
            #if os(watchOS)
            _ = currentWatchInfo
            #endif
        } onChange: {
            Task { @MainActor in
                self.schedulePublish()
                self.observeState()
            }
        }
    }

    // MARK: Pubblicazione dello stato

    private var canSend: Bool {
        guard isActivated else { return false }
        #if os(iOS)
        return isWatchAppInstalled
        #else
        return true
        #endif
    }

    /// Pubblica lo stato dopo una breve attesa (più modifiche di seguito, un solo invio).
    func schedulePublish() {
        publishTask?.cancel()
        publishTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.publishNow()
        }
    }

    /// Pubblica subito lo stato (anche andando in secondo piano).
    func publishNow() {
        publishTask?.cancel()
        publishTask = nil
        guard canSend, let model else { return }
        refreshSharedLedger()
        var payload = CompanionPayload()
        payload.shared = sharedLedger.filtered { key in sharesWithCompanion(key: key) }
        #if os(iOS)
        payload.watch = watchLedger
        let theme = ThemeStore.shared
        payload.theme = theme.values.dark.roles
        payload.themeSignature = Self.signature(accent: theme.accentColor, style: theme.colorStyle.rawValue,
                                                contrast: theme.contrast.rawValue)
        payload.plusUnlocked = PlusStore.shared.isUnlocked
        if !model.isDemo, let checked = model.lastUpdated, !model.preferences.newsNotifications.isEmpty {
            payload.newsCheckedAt = checked
            payload.newsKinds = model.preferences.newsNotifications.map(\.rawValue).sorted()
        }
        #else
        refreshWatchLedger()
        payload.watch = watchLedger
        payload.watchInfo = currentWatchInfo
        #endif
        send(payload, context: true)
    }

    private func send(_ payload: CompanionPayload, context: Bool = false, message: Bool = false) {
        guard WCSession.isSupported(), let data = try? JSONEncoder().encode(payload) else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let dictionary: [String: Any] = ["p": data]
        if context {
            try? session.updateApplicationContext(dictionary)
            return
        }
        if message, session.isReachable {
            session.sendMessage(dictionary, replyHandler: nil) { _ in
                // Non raggiungibile all'ultimo: resta l'invio in coda.
                Task { @MainActor in WCSession.default.transferUserInfo(dictionary) }
            }
            return
        }
        session.transferUserInfo(dictionary)
    }

    // MARK: Ricezione

    fileprivate func receive(_ data: Data?) {
        guard let data, let payload = try? JSONDecoder().decode(CompanionPayload.self, from: data) else { return }
        lastReceived = .now
        applying = true
        defer { applying = false }
        #if os(watchOS)
        if let roles = payload.theme, let signature = payload.themeSignature {
            ThemeStore.shared.storeRoles(roles, signature: signature)
        }
        if let unlocked = payload.plusUnlocked { phonePlusUnlocked = unlocked }
        if let checked = payload.newsCheckedAt {
            phoneNews = (checked, Set(payload.newsKinds ?? []))
            Self.save(StoredNews(date: checked, kinds: payload.newsKinds ?? []), Keys.phoneNews)
        }
        #endif
        if let watch = payload.watch { mergeWatchSettings(watch) }
        if let shared = payload.shared { mergeShared(shared) }
        if let timetables = payload.timetables { receiveTimetables(timetables) }
        if let request = payload.request { handleRequest(request) }
        #if os(iOS)
        if let info = payload.watchInfo, info != watchInfo { watchInfo = info }
        if payload.adopted == true { accountsAdopted() }
        finishSync()
        #endif
        #if !APPSTORE
        if let debug = payload.debug { handleDebug(debug) }
        #endif
        #if os(watchOS)
        if let accounts = payload.accounts { adopt(accounts) }
        if payload.declined == true {
            requestTimeout?.cancel()
            accountRequest = .failed("Invio annullato sull'iPhone.")
        }
        #endif
    }

    // MARK: Impostazioni condivise

    /// La chiave passa tra iPhone e orologio (impostazioni condivise, o compiti fatti anche se separate).
    private func sharesWithCompanion(key: String) -> Bool {
        let category = SyncCategory.of(key: key)
        guard !SyncCategory.companionNeverShared.contains(category) else { return false }
        if model?.preferences.companionSharesSettings ?? true { return true }
        return SyncCategory.companionAlwaysShared.contains(category)
    }

    private func currentSharedValues() -> [String: JSONValue] {
        guard let model else { return [:] }
        return model.preferences.syncedValues.merging(ThemeStore.shared.syncedValues) { first, _ in first }
            .filter { !SyncCategory.companionNeverShared.contains(SyncCategory.of(key: $0.key)) }
    }

    /// Segna come cambiate adesso le impostazioni diverse dall'ultima volta (`initial`: senza data, la prima
    /// volta su questo dispositivo).
    private func refreshSharedLedger(initial: Bool = false) {
        if sharedLedger.refresh(with: currentSharedValues(), at: initial ? .distantPast : .now) {
            Self.save(sharedLedger, Keys.shared)
        }
    }

    private func settingsChanged() {
        guard !applying else { return }
        refreshSharedLedger()
        schedulePublish()
    }

    /// Unisce le impostazioni condivise arrivate dall'altro dispositivo e applica quelle più recenti.
    private func mergeShared(_ remote: SettingsLedger) {
        refreshSharedLedger()
        #if os(watchOS)
        let remoteWinsTies = true
        #else
        let remoteWinsTies = false
        #endif
        let incoming = remote.filtered { sharesWithCompanion(key: $0) }
        let changed = sharedLedger.merge(incoming, remoteWinsTies: remoteWinsTies)
        guard !changed.isEmpty, let model else { return }
        Self.save(sharedLedger, Keys.shared)
        model.preferences.applySynced(changed)
        ThemeStore.shared.applySynced(changed)
        model.settingsApplied()
        // Le impostazioni applicate qui vanno anche all'account BCW (se c'è): lì contano come cambiate su
        // questo dispositivo, quindi l'unione a tre vie le tiene.
        model.cloudSync.settingsChanged()
        #if os(watchOS)
        refreshWatchLedger()
        #endif
    }

    // MARK: Impostazioni dell'orologio

    #if os(watchOS)
    /// Tutte le impostazioni che BCW Companion usa, comprese le sue.
    private func currentWatchValues() -> [String: JSONValue] {
        guard let model else { return [:] }
        let preferences = model.preferences
        var values = currentSharedValues()
        values["newsNotifications"] = .array(preferences.newsNotifications.map { .string($0.rawValue) }.sorted { ($0.string ?? "") < ($1.string ?? "") })
        values["notificationsHideDetails"] = .bool(preferences.notificationsHideDetails)
        values["companionSharesSettings"] = .bool(preferences.companionSharesSettings)
        return values
    }

    private func refreshWatchLedger(initial: Bool = false) {
        if watchLedger.refresh(with: currentWatchValues(), at: initial ? .distantPast : .now) {
            Self.save(watchLedger, Keys.watch)
        }
    }
    #endif

    /// Le impostazioni dell'orologio arrivate dall'altro lato: sull'iPhone la copia per Impostazioni ›
    /// Companion, sull'orologio le modifiche fatte da lì.
    private func mergeWatchSettings(_ remote: SettingsLedger) {
        #if os(iOS)
        // L'orologio ne è la fonte: a parità vince lui.
        let changed = watchLedger.merge(remote, remoteWinsTies: true)
        guard !changed.isEmpty else { return }
        Self.save(watchLedger, Keys.watch)
        watchSettings = watchLedger.values
        if let shares = changed["companionSharesSettings"]?.bool, let model,
           model.preferences.companionSharesSettings != shares {
            model.preferences.companionSharesSettings = shares
        }
        #else
        refreshWatchLedger()
        let changed = watchLedger.merge(remote, remoteWinsTies: false)
        guard !changed.isEmpty, let model else { return }
        Self.save(watchLedger, Keys.watch)
        let preferences = model.preferences
        if let list = changed["newsNotifications"]?.array {
            preferences.newsNotifications = Set(list.compactMap { $0.string.flatMap(NewsKind.init(rawValue:)) })
        }
        if let value = changed["notificationsHideDetails"]?.bool { preferences.notificationsHideDetails = value }
        if let value = changed["companionSharesSettings"]?.bool, value != preferences.companionSharesSettings {
            preferences.companionSharesSettings = value
        }
        let synced = changed.filter { !Self.watchOnlyKeys.contains($0.key) }
        if !synced.isEmpty {
            preferences.applySynced(synced)
            ThemeStore.shared.applySynced(synced)
            model.settingsApplied()
            refreshSharedLedger()
        }
        #endif
    }

    /// `companionSharesSettings` è cambiata su questo dispositivo.
    private func companionSettingChanged() {
        guard !applying, let model else { return }
        #if os(iOS)
        setWatchSetting("companionSharesSettings", .bool(model.preferences.companionSharesSettings))
        #else
        refreshWatchLedger()
        if model.preferences.companionSharesSettings {
            // Di nuovo condivise: l'account BCW riprende le impostazioni (vince quello cambiato più di recente).
            model.cloudSync.pullSettings()
        }
        schedulePublish()
        #endif
    }

    #if os(iOS)
    /// Cambia un'impostazione di BCW Companion da Impostazioni › Companion.
    func setWatchSetting(_ key: String, _ value: JSONValue) {
        guard watchLedger.values[key] != value else { return }
        watchLedger.values[key] = value
        watchLedger.stamps[key] = .now
        Self.save(watchLedger, Keys.watch)
        watchSettings = watchLedger.values
        schedulePublish()
    }
    #endif

    // MARK: Orario

    /// Profilo di un account (uguale sui due dispositivi): nome utente e codice.
    static func profileKey(_ credentials: Credentials) -> String {
        credentials.username.lowercased() + "|" + (credentials.ident ?? "").uppercased()
    }

    /// Account salvati sul dispositivo (non quelli dell'account BCW, il cui orario passa dal server).
    private var localAccounts: [SavedAccount] {
        guard let model else { return [] }
        return model.isCloud ? Keychain.loadAccounts() : model.accounts
    }

    private func stamp(owner: String) -> Date {
        if let stamp = timetableStamps[owner] { return stamp }
        let url = TimetableStore.directory(owner: owner).appendingPathComponent("timetable.json")
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.modificationDate] as? Date ?? .distantPast
    }

    private func timetableSaved(owner: String) {
        guard !applying, let account = localAccounts.first(where: { $0.id == owner }) else { return }
        timetableStamps[owner] = .now
        Self.save(timetableStamps, Keys.timetables)
        sendTimetables(for: [account])
    }

    private func sendAllTimetables() {
        sendTimetables(for: localAccounts)
    }

    private func sendTimetables(for accounts: [SavedAccount]) {
        guard canSend else { return }
        let copies = accounts.compactMap { account -> CompanionTimetable? in
            guard let data = TimetableStore.storedData(owner: account.id) else { return nil }
            return CompanionTimetable(profile: Self.profileKey(account.credentials), stamp: stamp(owner: account.id), data: data)
        }
        guard !copies.isEmpty else { return }
        var payload = CompanionPayload()
        payload.timetables = copies
        send(payload)
    }

    private func receiveTimetables(_ copies: [CompanionTimetable]) {
        guard let model else { return }
        for copy in copies {
            guard let account = localAccounts.first(where: { Self.profileKey($0.credentials) == copy.profile }) else { continue }
            #if os(watchOS)
            let wins = copy.stamp >= stamp(owner: account.id)
            #else
            let wins = copy.stamp > stamp(owner: account.id)
            #endif
            guard wins, copy.data != TimetableStore.storedData(owner: account.id) else { continue }
            guard model.timetable.applyRemote(owner: account.id, data: copy.data) != nil else { continue }
            timetableStamps[account.id] = copy.stamp
        }
        Self.save(timetableStamps, Keys.timetables)
    }

    // MARK: Accesso con l'iPhone

    private func handleRequest(_ request: String) {
        #if os(iOS)
        guard request == "accounts" else { return }
        transferTimeout?.cancel()
        accountTransfer = .idle
        accountPrompt = .requested
        Task { await notifyAccountRequest() }
        #else
        // "Sincronizza" sull'iPhone: si risponde subito con lo stato (il contesto uguale a prima non partirebbe).
        guard request == "status" else { return }
        var payload = CompanionPayload()
        payload.watchInfo = currentWatchInfo
        send(payload, message: true)
        #endif
    }

    #if os(iOS)
    /// Con BCW in secondo piano l'avviso arriva come notifica: toccandola si apre il dialogo.
    private func notifyAccountRequest() async {
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = "BCW Companion"
        content.body = "L'Apple Watch chiede di accedere con gli account di questo iPhone. Tocca per confermare."
        let request = UNNotificationRequest(identifier: "companion.accounts", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// Apre il dialogo degli account da Impostazioni › Companion.
    func offerAccounts() {
        transferTimeout?.cancel()
        accountTransfer = .idle
        accountPrompt = .offered
    }

    /// Chiude il dialogo degli account. Se l'orologio li aveva chiesti e non sono partiti, sa che non arrivano.
    func dismissAccountPrompt() {
        if accountPrompt == .requested, accountTransfer == .idle {
            var payload = CompanionPayload()
            payload.declined = true
            send(payload, message: true)
        }
        accountPrompt = nil
    }

    /// Invia all'orologio gli account di questo iPhone (dopo la conferma nel dialogo, che resta aperto finché
    /// l'orologio non risponde).
    func sendAccounts() {
        #if !APPSTORE
        if let simulated = DebugOverrides.shared.companion { return simulateTransfer(simulated) }
        #endif
        guard let model else { return }
        var payload = CompanionPayload()
        let active = model.isDemo ? nil : model.activeAccount
        payload.accounts = CompanionAccounts(local: Self.sendableAccounts, cloud: model.cloud,
                                             cloudAccounts: model.isCloud ? model.accounts : [],
                                             active: active?.usesIdentity == true ? nil : active?.credentials)
        send(payload, message: true)
        // Con gli account anche gli orari salvati sul dispositivo.
        sendAllTimetables()
        guard hasAccountsToSend else {
            // Niente da inviare: l'orologio lo dice da sé.
            accountPrompt = nil
            return
        }
        accountTransfer = isReachable ? .sending : .queued
        transferTimeout?.cancel()
        transferTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.accountTransfer == .sending else { return }
            self.accountTransfer = .queued
        }
    }

    private func accountsAdopted() {
        guard accountTransfer != .idle else { return }
        transferTimeout?.cancel()
        accountTransfer = .delivered
    }

    /// Invia impostazioni, tema e orari senza aspettare una modifica e chiede all'orologio come sta.
    func syncNow() {
        publishNow()
        sendAllTimetables()
        guard canSend, isReachable else { return }
        var payload = CompanionPayload()
        payload.request = "status"
        send(payload, message: true)
        isSyncing = true
        syncTimeout?.cancel()
        syncTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.isSyncing = false
        }
    }

    private func finishSync() {
        guard isSyncing else { return }
        syncTimeout?.cancel()
        isSyncing = false
    }

    /// L'iPhone è passato a un altro Apple Watch: ciò che si sapeva era di quello di prima.
    fileprivate func watchReplaced() {
        watchInfo = nil
        lastReceived = nil
    }

    /// Account che si possono inviare all'orologio.
    var hasAccountsToSend: Bool {
        guard let model else { return false }
        return model.isCloud || !Self.sendableAccounts.isEmpty
    }

    /// Gli account del dispositivo, senza quelli in cui si entra con SPID o CIE: la loro credenziale cambia a
    /// ogni rinnovo e vale per un dispositivo solo, quindi iPhone e orologio se la toglierebbero a vicenda.
    static var sendableAccounts: [SavedAccount] {
        Keychain.loadAccounts().filter { !$0.usesIdentity }
    }
    #endif

    #if os(watchOS)
    /// Chiede gli account all'iPhone, che li invia dopo una conferma.
    func requestAccounts() {
        guard isActivated else {
            accountRequest = .failed("Collegamento con l'iPhone non disponibile.")
            return
        }
        guard isCompanionAppInstalled else {
            accountRequest = .failed("Installa BCW sull'iPhone per accedere da lì.")
            return
        }
        accountRequest = .waiting
        var payload = CompanionPayload()
        payload.request = "accounts"
        send(payload, message: true)
        requestTimeout?.cancel()
        requestTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled, let self, self.accountRequest == .waiting else { return }
            self.accountRequest = .failed("Nessuna risposta dall'iPhone. Apri BCW sull'iPhone e riprova.")
        }
    }

    func cancelAccountRequest() {
        requestTimeout?.cancel()
        accountRequest = .idle
    }

    private func adopt(_ accounts: CompanionAccounts) {
        requestTimeout?.cancel()
        accountRequest = .idle
        guard let model else { return }
        guard !accounts.local.isEmpty || accounts.cloud != nil else {
            accountRequest = .failed("Sull'iPhone non c'è nessun account da inviare (quelli con SPID o CIE restano lì).")
            return
        }
        model.adoptCompanionAccounts(local: accounts.local, cloud: accounts.cloud, cloudAccounts: accounts.cloudAccounts,
                                     activeProfile: accounts.active)
        // L'iPhone può dire che sono arrivati.
        var payload = CompanionPayload()
        payload.adopted = true
        send(payload, message: true)
        Haptics.success()
    }

    /// Come sta BCW Companion, per la card in cima a Impostazioni › Companion sull'iPhone.
    private var currentWatchInfo: CompanionWatchInfo {
        let info = Bundle.main.infoDictionary ?? [:]
        var result = CompanionWatchInfo(version: info["CFBundleShortVersionString"] as? String ?? "?",
                                        build: info["CFBundleVersion"] as? String ?? "?")
        guard let model else { return result }
        result.cloudUser = model.cloud?.user.username
        result.accountCount = model.accounts.count
        result.refreshedAt = model.lastUpdated
        if model.phase == .signedIn, model.isDemo || model.activeAccount != nil {
            result.isDemo = model.isDemo
            result.accountName = model.isDemo ? "Demo" : model.activeAccount?.name
            result.accountInitials = model.isDemo ? "D" : model.activeAccount?.initials
        }
        return result
    }

    /// Le notifiche delle novità di un tipo partono dall'orologio solo se l'iPhone non le ha controllate da
    /// poco (le sue arrivano già sull'orologio).
    private func delivers(_ kind: NewsKind) -> Bool {
        guard isCompanionAppInstalled, let news = phoneNews, news.kinds.contains(kind.rawValue) else { return true }
        return Date().timeIntervalSince(news.date) > Self.phoneNewsValidity
    }
    #endif

    // MARK: Utilità

    static func signature(accent: String, style: String, contrast: String) -> String {
        [ThemeStore.normalize(accent) ?? accent, style, contrast].joined(separator: "|")
    }

    private struct StoredNews: Codable {
        var date: Date
        var kinds: [String]
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - Menu di debug

#if !APPSTORE
extension CompanionLink {
    /// Prova il collegamento: l'altro dispositivo rimanda indietro l'ora di partenza. Con l'altra app chiusa
    /// non arriva nessuna risposta entro 8 secondi.
    func debugPing() {
        guard canSend else {
            ping = .failed
            return
        }
        ping = .waiting
        sendDebug(CompanionDebugMessage(action: .ping, sentAt: .now))
        pingTimeout?.cancel()
        pingTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, self.ping == .waiting else { return }
            self.ping = .failed
        }
    }

    /// Invia adesso impostazioni, tema e orari, senza aspettare una modifica.
    func debugSyncNow() {
        publishNow()
        sendAllTimetables()
    }

    private func sendDebug(_ message: CompanionDebugMessage) {
        var payload = CompanionPayload()
        payload.debug = message
        send(payload, message: true)
    }

    private func handleDebug(_ message: CompanionDebugMessage) {
        switch message.action {
        case .ping:
            sendDebug(CompanionDebugMessage(action: .pong, sentAt: message.sentAt))
        case .pong:
            guard ping == .waiting, let sentAt = message.sentAt else { return }
            pingTimeout?.cancel()
            ping = .answered(milliseconds: max(1, Int(Date().timeIntervalSince(sentAt) * 1000)))
        default:
            handleDebugCommand(message)
        }
    }

    #if os(iOS)
    /// Chiede all'orologio le prove attive e la diagnostica.
    func debugRequestStatus() {
        guard canSend else { return }
        sendDebug(CompanionDebugMessage(action: .requestStatus))
    }

    /// Cambia le prove dell'orologio.
    func debugApply(_ state: CompanionDebugState) {
        watchDebug = state
        sendDebug(CompanionDebugMessage(action: .apply, state: state))
    }

    /// Un comando all'orologio. Con BCW Companion chiusa resta in coda fino alla prossima apertura.
    func debugCommand(_ action: CompanionDebugMessage.Action, news: NewsKind? = nil) {
        sendDebug(CompanionDebugMessage(action: action, news: news?.rawValue))
    }

    /// Mostra il dialogo "Accedere su Apple Watch?" come se l'orologio avesse chiesto gli account.
    func debugShowAccountRequest() {
        transferTimeout?.cancel()
        accountTransfer = .idle
        accountPrompt = .requested
    }

    /// Con uno stato di BCW Companion simulato gli account non partono: si vede solo l'animazione.
    private func simulateTransfer(_ status: CompanionStatus) {
        accountTransfer = .sending
        transferTimeout?.cancel()
        transferTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.accountTransfer = status == .connected || status == .needsAccount ? .delivered : .queued
        }
    }

    private func handleDebugCommand(_ message: CompanionDebugMessage) {
        guard message.action == .status else { return }
        if let state = message.state { watchDebug = state }
        if let report = message.report { watchReport = report }
    }
    #else
    /// Manda all'iPhone le prove attive e la diagnostica (per il suo menu di debug).
    func debugSendStatus() {
        sendDebug(CompanionDebugMessage(action: .status, state: DebugOverrides.shared.state,
                                        report: WatchDiagnostics.text(model: model)))
    }

    private func handleDebugCommand(_ message: CompanionDebugMessage) {
        guard let model else { return }
        switch message.action {
        case .apply:
            if let state = message.state { DebugOverrides.shared.apply(state) }
        case .refresh:
            Task { await model.refreshAll() }
        case .reloadWidgets:
            WatchDiagnostics.reloadComplications(model: model)
        case .testNotification:
            let kind = message.news.flatMap(NewsKind.init(rawValue:))
            Task { _ = await NewsNotifications.sendTest(kind, hidingDetails: model.preferences.notificationsHideDetails) }
        case .startDemo:
            if !model.isDemo { model.startDemo() }
        default:
            break
        }
        debugSendStatus()
    }
    #endif
}
#endif

// MARK: - Dati scambiati

/// Impostazioni con la data dell'ultima modifica di ogni chiave: vince la più recente.
struct SettingsLedger: Codable, Equatable {
    var values: [String: JSONValue] = [:]
    var stamps: [String: Date] = [:]

    /// Segna con `date` le chiavi diverse da quelle salvate. `true` se qualcosa è cambiato.
    mutating func refresh(with current: [String: JSONValue], at date: Date) -> Bool {
        var changed = false
        for (key, value) in current where values[key] != value {
            values[key] = value
            stamps[key] = date
            changed = true
        }
        return changed
    }

    /// Prende dall'altro lato le chiavi modificate più di recente; restituisce i valori presi.
    mutating func merge(_ remote: SettingsLedger, remoteWinsTies: Bool) -> [String: JSONValue] {
        var taken: [String: JSONValue] = [:]
        for (key, value) in remote.values {
            let theirs = remote.stamps[key] ?? .distantPast
            let ours = stamps[key] ?? .distantPast
            let wins = values[key] == nil || theirs > ours || (remoteWinsTies && theirs == ours)
            guard wins, values[key] != value || stamps[key] != theirs else { continue }
            if values[key] != value { taken[key] = value }
            values[key] = value
            stamps[key] = theirs
        }
        return taken
    }

    func filtered(_ include: (String) -> Bool) -> SettingsLedger {
        SettingsLedger(values: values.filter { include($0.key) }, stamps: stamps.filter { include($0.key) })
    }
}

/// Orario di un account salvato sul dispositivo.
struct CompanionTimetable: Codable {
    var profile: String
    var stamp: Date
    var data: Data
}

/// Account inviati all'orologio ("Accedi con l'iPhone").
struct CompanionAccounts: Codable {
    var local: [SavedAccount]
    var cloud: BCWSession?
    var cloudAccounts: [SavedAccount]
    var active: Credentials?
}

/// Come sta BCW Companion (dall'orologio all'iPhone): quale account usa, che versione è, quando ha aggiornato i
/// dati. Niente credenziali.
struct CompanionWatchInfo: Codable, Equatable {
    var version: String
    var build: String
    /// Account Classeviva in uso (`nil`: manca l'accesso).
    var accountName: String?
    var accountInitials: String?
    /// Account Classeviva sull'orologio.
    var accountCount = 0
    /// Nome utente dell'account BCW.
    var cloudUser: String?
    var isDemo = false
    var refreshedAt: Date?
}

/// Un messaggio tra iPhone e orologio (JSON nel campo `p`).
struct CompanionPayload: Codable {
    var shared: SettingsLedger?
    var watch: SettingsLedger?
    var theme: [String: String]?
    var themeSignature: String?
    var plusUnlocked: Bool?
    var newsCheckedAt: Date?
    var newsKinds: [String]?
    var timetables: [CompanionTimetable]?
    var accounts: CompanionAccounts?
    /// "accounts" (dall'orologio) o "status" (dall'iPhone).
    var request: String?
    var declined: Bool?
    /// L'orologio è entrato con gli account inviati dall'iPhone.
    var adopted: Bool?
    var watchInfo: CompanionWatchInfo?
    #if !APPSTORE
    /// Menu di debug (build GitHub).
    var debug: CompanionDebugMessage?
    #endif
}

// MARK: - Delegato

/// Riceve gli eventi di WatchConnectivity (da una coda in background) e li passa a `CompanionLink`.
final class CompanionSessionDelegate: NSObject, WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let failed = error != nil
        Task { @MainActor in CompanionLink.shared.sessionChanged(failed: failed) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in CompanionLink.shared.sessionChanged() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let data = applicationContext["p"] as? Data
        Task { @MainActor in CompanionLink.shared.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let data = userInfo["p"] as? Data
        Task { @MainActor in CompanionLink.shared.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let data = message["p"] as? Data
        Task { @MainActor in CompanionLink.shared.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let data = message["p"] as? Data
        replyHandler([:])
        Task { @MainActor in CompanionLink.shared.receive(data) }
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Orologio cambiato: si riattiva per quello nuovo.
        Task { @MainActor in CompanionLink.shared.watchReplaced() }
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in CompanionLink.shared.sessionChanged() }
    }
    #else
    nonisolated func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        Task { @MainActor in CompanionLink.shared.sessionChanged() }
    }
    #endif
}
