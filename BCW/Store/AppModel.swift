import Foundation
import SwiftUI

enum DidacticItem {
    case file(URL)
    case link(URL)
    case text(String)
}

/// Stato globale dell'app: sessione, dati del registro e operazioni.
@Observable
final class AppModel {
    enum Phase { case launching, signedOut, signedIn }

    var phase: Phase = .launching
    private(set) var isDemo = false
    private(set) var client: ClassevivaClient?
    /// Le richieste a Classeviva (con `-BCWIdentityFake` un server finto).
    private func makeTransport() -> Transport {
        #if DEBUG && os(iOS)
        if let transport = IdentityLoginTests.transport { return transport }
        #endif
        return URLSessionTransport(baseURL: ClassevivaClient.officialBaseURL)
    }
    let preferences = Preferences()
    /// Orario settimanale dell'account attivo (sul dispositivo; con l'account BCW anche sul server).
    let timetable = TimetableStore()
    /// Sincronizzazione di impostazioni e orario con l'account BCW.
    let cloudSync = CloudSync()
    /// Istantanea dei dati per i widget (nel contenitore dell'App Group; su Apple Watch per le complicazioni).
    let widgets = WidgetExporter()
    #if os(iOS)
    /// Attività in diretta "Orario di oggi" (segue le istantanee dei widget).
    let liveActivities = LiveActivityManager()
    #endif
    /// Avvisati quando cambia un'impostazione sincronizzata o l'orario di un account (oltre all'account
    /// BCW): li usa `CompanionLink` per la sincronizzazione tra iPhone e BCW Companion su Apple Watch.
    @ObservationIgnored var onSettingsChanged: (() -> Void)?
    @ObservationIgnored var onTimetableSaved: ((String) -> Void)?
    /// Collegamento `bcw://` aperto da un widget, in attesa che la scheda giusta lo usi.
    var openedLink: DeepLink?

    // Account BCW
    /// Sessione dell'account BCW. Con l'account BCW `accounts` sono gli account Classeviva
    /// abbinati sul server (con il loro id), altrimenti quelli salvati sul dispositivo.
    private(set) var cloud: BCWSession?
    /// Avviso per la schermata di accesso (es. sessione BCW scaduta).
    var cloudNotice: String?
    /// Nome utente dell'ultimo account BCW, per riempire il campo dopo l'uscita.
    private(set) var lastCloudUsername: String?
    /// Account del dispositivo da proporre di abbinare dopo l'accesso con l'account BCW.
    var localAccountsToLink: [SavedAccount] = []
    /// Account del dispositivo che non è stato possibile abbinare, con il motivo.
    var linkFailureMessage: String?
    @ObservationIgnored private var cloudRefreshedAt = Date.distantPast
    @ObservationIgnored private var cloudRefreshing = false
    /// `bootstrap` già fatto (una seconda finestra dell'iPad lo richiamerebbe).
    @ObservationIgnored private var didBootstrap = false

    // Account salvati
    private(set) var accounts: [SavedAccount] = []
    private(set) var activeAccountID: String?

    // Dati
    var loginName: String?
    var card: Card?
    /// I voti, le materie e le lezioni come sono sul registro: `grades`, `subjects` e `lessonsByDay` hanno i nomi
    /// delle materie scelti dall'utente (`Preferences.subjectNames`).
    private var registerGrades: [Grade] = []
    private var registerSubjects: [Subject] = []
    private var registerLessons: [String: [Lesson]] = [:]
    /// Eventi dell'agenda più i compiti del modulo Compiti (`updateAgenda`), come sono sul registro: `agenda` li
    /// legge con le regole di BCW.
    private(set) var registerAgenda: [AgendaEvent] = []
    /// Il parere del modello scelto nelle Impostazioni sugli eventi su cui le regole non sono sicure
    /// (`SmartAssistant`, per id).
    var smartGuesses: [Int: AgendaEvent.Kind] = [:]
    var periods: [Period] = []
    /// Le due fonti di `registerAgenda`: `agenda/all` e `homeworks/index` (issue 16), che arrivano a parte.
    @ObservationIgnored private var agendaSources: (events: [AgendaEvent], homework: [AgendaEvent]) = ([], [])
    var absences: [AbsenceEvent] = [] {
        didSet { absencesByDay = Dictionary(grouping: absences) { CVDate.dayKey($0.date) } }
    }
    var notices: [Notice] = []
    var notes: [DisciplinaryNote] = []
    var didactics: [DidacticTeacher] = []
    var documents: DocumentsResponse?
    var calendarDays: [CalendarDay] = [] {
        didSet { calendarByDay = Dictionary(calendarDays.map { (CVDate.dayKey($0.date), $0) }) { first, _ in first } }
    }
    var schoolbooks: [SchoolbookCourse] = []
    /// Indici per giorno (chiave `CVDate.dayKey`), ricostruiti quando cambiano i dati: la
    /// Dashboard chiede gli eventi di un giorno per ogni cella del calendario a ogni
    /// aggiornamento, e confrontare le date una per una con il calendario è lento.
    private(set) var absencesByDay: [String: [AbsenceEvent]] = [:]
    private(set) var calendarByDay: [String: CalendarDay] = [:]
    private var loadedLessonDays: Set<String> = []

    // Dati ricavati da quelli del registro: si ricalcolano da sé quando cambia ciò da cui dipendono (`Derived`).
    var grades: [Grade] { derivedGrades.value }
    var subjects: [Subject] { derivedSubjects.value }
    var lessonsByDay: [String: [Lesson]] { derivedLessons.value }
    /// L'agenda come la mostra BCW (`SmartAgenda`, 5.0): verifiche segnate come eventi e viceversa, materie
    /// ricavate, prove spostate, correzioni dell'utente. Con "Riconosci verifiche e compiti" spento è quella del
    /// registro.
    var agenda: [AgendaEvent] { derivedAgenda.value }
    /// Indice per giorno di `agenda` (vedi `absencesByDay`).
    var eventsByDay: [String: [AgendaEvent]] { derivedEvents.value }

    @ObservationIgnored private lazy var derivedGrades = Derived { [unowned self] in
        preferences.subjectNames.grades(registerGrades)
    }
    @ObservationIgnored private lazy var derivedSubjects = Derived { [unowned self] in
        preferences.subjectNames.subjects(registerSubjects)
    }
    @ObservationIgnored private lazy var derivedLessons = Derived { [unowned self] in
        let naming = preferences.subjectNames
        return naming.names.isEmpty ? registerLessons : registerLessons.mapValues(naming.lessons)
    }
    @ObservationIgnored private lazy var derivedAgenda = Derived { [unowned self] in readAgenda() }
    @ObservationIgnored private lazy var derivedEvents = Derived { [unowned self] in
        Dictionary(grouping: agenda) { CVDate.dayKey($0.begin) }
    }
    #if os(iOS)
    /// Il piano di studio per le prove delle prossime settimane, da oggi in avanti (`StudyPlanner`).
    var studyPlan: StudyPlan { derivedPlan.value }
    @ObservationIgnored private lazy var derivedPlan = Derived { [unowned self] in planStudy() }
    /// Il motore delle funzioni intelligenti: solo regole, un modello sull'iPhone o il servizio dell'utente. BCW
    /// Companion usa solo le regole.
    let smart = SmartAssistant()
    /// Le date trovate nelle circolari e quelle da ricordare.
    let noticeDates = NoticeDates()
    #endif

    // Stato
    var isRefreshing = false
    var isOffline = false
    var lastUpdated: Date?
    /// Un problema di tutto l'aggiornamento (rete, accesso).
    var lastError: String?
    /// Le sezioni che l'ultima volta non si sono aggiornate, con la risposta di Classeviva.
    private(set) var failures: [RegisterSection: String] = [:]
    /// L'accesso con SPID o CIE non si rinnova più: l'avviso propone di rifarlo.
    private(set) var identityExpired = false
    /// L'avviso in cima a Dashboard e Voti (su Apple Watch in Altro).
    var refreshMessage: String? { lastError ?? RegisterSection.failureMessage(failures, finished: !isRefreshing) }
    /// Client per cui è in corso un aggiornamento completo (cambia quando si cambia account).
    @ObservationIgnored private var refreshingClient: ClassevivaClient?
    /// Cambia a ogni cambio di sessione (account, demo, uscita): le viste lo usano per ricaricare.
    private(set) var sessionID = UUID()
    /// `true` mentre l'app sfuma per cambiare account: l'interfaccia scompare, i dati cambiano
    /// mentre non si vede e poi riappare (`RootView`), invece di trasformarsi davanti all'utente.
    private(set) var isChangingSession = false
    /// Cambio richiesto durante una dissolvenza già in corso: vale l'ultimo.
    @ObservationIgnored private var pendingSessionChange: (() -> Void)?
    /// Archivi degli anni passati caricati in questa sessione.
    @ObservationIgnored private var archives: [Int: ArchiveModel] = [:]

    private static let demoKey = "demoMode"
    private static let activeAccountKey = "activeAccount"
    private static let activeCloudAccountKey = "activeCloudAccount"
    /// La sessione dell'account BCW è arrivata dall'iPhone (solo su Apple Watch).
    private static let sharedCloudSessionKey = "companionSharedCloudSession"
    static let gradePaths = ["grades", "grades2324", "grades2"]

    init() {
        cloudSync.model = self
        preferences.onSyncedChange = { [weak self] in self?.syncedSettingsChanged() }
        timetable.onSaved = { [weak self] owner in
            self?.cloudSync.timetableChanged(owner: owner)
            self?.onTimetableSaved?(owner)
        }
        #if os(iOS)
        smart.start(model: self)
        noticeDates.start(model: self)
        #endif
    }

    /// Un'impostazione sincronizzata è cambiata qui (preferenze o aspetto).
    private func syncedSettingsChanged() {
        cloudSync.settingsChanged()
        onSettingsChanged?()
    }

    /// Account attivo salvato: separato per gli account del dispositivo e per l'account BCW.
    private var activeKey: String { cloud == nil ? Self.activeAccountKey : Self.activeCloudAccountKey }

    /// Con l'account BCW gli account abbinati hanno il loro elenco nel Portachiavi; quelli con SPID o CIE
    /// restano tra gli account del dispositivo, insieme a quelli con la password, che sono da parte finché non
    /// si esce da BCW.
    private func saveAccounts() {
        guard cloud != nil else {
            Keychain.saveAccounts(accounts)
            return
        }
        Keychain.saveCloudAccounts(accounts.filter { !$0.usesIdentity })
        let stored = Keychain.loadAccounts()
        var next = stored
        for account in accounts where account.usesIdentity {
            if let index = next.firstIndex(where: { $0.id == account.id }) {
                next[index] = account
            } else {
                next.append(account)
            }
        }
        if next != stored { Keychain.saveAccounts(next) }
    }

    /// Gli account con SPID o CIE, che si vedono con e senza l'account BCW.
    private func onDeviceAccounts() -> [SavedAccount] {
        Keychain.loadAccounts().filter(\.usesIdentity)
    }

    // MARK: Sessione

    var activeAccount: SavedAccount? {
        accounts.first { $0.id == activeAccountID }
    }

    /// Account genitore (il codice comincia con "G"): l'introduzione non saluta per nome, perché il nome
    /// sulla tessera è quello dello studente.
    var isParentAccount: Bool {
        if let card { return card.usrType == "G" }
        return activeAccount?.credentials.ident?.uppercased().hasPrefix("G") ?? false
    }

    /// Account a cui si torna uscendo dalla demo: quello da cui è stata aperta, o il primo salvato.
    var accountAfterDemo: SavedAccount? {
        activeAccount ?? accounts.first
    }

    /// Spiegazione per la conferma di uscita dalla demo.
    var demoExitMessage: String {
        if let account = accountAfterDemo {
            return "Stai usando la modalità demo. Uscendo tornerai a \(account.name)."
        }
        return "Stai usando la modalità demo."
    }

    func bootstrap() {
        // Su iPad ogni finestra in più ripasserebbe di qui (`RootView.task`): l'avvio si fa una volta.
        guard !didBootstrap else { return }
        didBootstrap = true
        // L'aspetto è in `ThemeStore`: anche i suoi cambi vanno all'account BCW.
        ThemeStore.shared.onSyncedChange = { [weak self] in self?.syncedSettingsChanged() }
        defer {
            #if os(iOS)
            liveActivities.start(model: self)
            #endif
            widgets.start(model: self)
        }
        cloud = Keychain.loadCloudSession()
        accounts = cloud == nil ? Keychain.loadAccounts() : Keychain.loadCloudAccounts() + onDeviceAccounts()
        // Con l'account BCW gli account abbinati arrivano dal server: intanto si usano quelli salvati.
        if cloud != nil { Task { await refreshCloud(force: true) } }
        // Cache delle versioni precedenti: ora ogni account (e la demo) ha la sua.
        DiskCache.remove(namespace: "live")
        for year in ArchiveModel.availableStartYears {
            DiskCache.remove(namespace: "archive-\(year)")
            DiskCache.remove(namespace: "archive-\(year)-demo")
        }
        let storedID = UserDefaults.standard.string(forKey: activeKey)
        if UserDefaults.standard.bool(forKey: Self.demoKey) {
            // La demo può essere aperta da un account: uscendo si torna a quello.
            activeAccountID = accounts.first { $0.id == storedID }?.id
            startDemo()
            return
        }
        guard let account = accounts.first(where: { $0.id == storedID }) ?? accounts.first else {
            phase = .signedOut
            return
        }
        activate(account)
    }

    /// Accede con le credenziali e aggiunge (o aggiorna) l'account tra quelli salvati,
    /// rendendolo quello attivo. Lancia `APIError.needsProfileChoice` per gli account
    /// genitore con più figli: in quel caso richiamare passando `ident`.
    func signIn(username: String, password: String, ident: String? = nil) async throws {
        let credentials = Credentials(username: username.trimmingCharacters(in: .whitespaces),
                                      password: password, ident: ident)
        let probe = ClassevivaClient(transport: makeTransport(), cacheNamespace: "login", credentials: credentials)
        let response = try await probe.login()
        var stored = credentials
        stored.ident = ident ?? response.ident
        let account: SavedAccount
        if let cloud {
            // Con l'account BCW l'account viene abbinato sul server, che verifica le credenziali.
            let linked = try await linkOnServer(stored, token: cloud.token)
            account = upsertCloudAccount(linked)
        } else {
            account = upsertLocalAccount(stored, response: response)
        }
        saveAccounts()
        await enter(account, session: probe)
    }

    /// Un accesso con SPID o CIE riuscito e già salvato, da aprire (`enter`) quando la pagina di Classeviva
    /// si è chiusa.
    struct IdentitySignIn {
        let accountID: String
        fileprivate let session: ClassevivaClient
    }

    /// Accede con SPID o CIE: `pa` è il token che la pagina di Classeviva dà alla fine dell'accesso
    /// (`IdentityLoginFlow`). Entra in un solo profilo, quello scelto sul sito. L'account resta solo su questo
    /// dispositivo, anche con l'account BCW (`SavedAccount.usesIdentity`).
    func signInWithIdentity(_ pa: String) async throws -> IdentitySignIn {
        let probe = ClassevivaClient(transport: makeTransport(), cacheNamespace: "login", credentials: nil)
        let response = try await probe.login(identityToken: pa)
        guard let stored = probe.credentials else { throw APIError.notAuthenticated }
        let account = upsertLocalAccount(stored, response: response)
        saveAccounts()
        return IdentitySignIn(accountID: account.id, session: probe)
    }

    /// Apre l'account di un accesso con SPID o CIE appena fatto.
    func enter(_ signIn: IdentitySignIn) async {
        guard let account = accounts.first(where: { $0.id == signIn.accountID }) else { return }
        await enter(account, session: signIn.session)
    }

    /// Aggiunge o aggiorna un account del dispositivo. Passando da password a SPID o CIE (o viceversa) lo
    /// stesso profilo resta lo stesso account, con il suo orario. Con l'account BCW si cerca tra gli account del
    /// dispositivo, non tra quelli abbinati: un profilo abbinato con la password resta com'è.
    private func upsertLocalAccount(_ credentials: Credentials, response: LoginResponse) -> SavedAccount {
        let name = [response.firstName, response.lastName].compactMap { $0 }.joined(separator: " ").nameCased
        let local = cloud == nil ? accounts : Keychain.loadAccounts()
        let existing = local.first { $0.matches(credentials) }
            ?? local.first {
                ($0.usesIdentity || credentials.identity != nil) && $0.credentials.isSameProfile(as: credentials)
            }
        guard var account = existing else {
            let account = SavedAccount(credentials: credentials, name: name.isEmpty ? credentials.username : name)
            accounts.append(account)
            return account
        }
        var stored = credentials
        // Con SPID o CIE non c'è un nome utente: resta quello di prima, da cui BCW Companion riconosce
        // l'account (`CompanionLink.profileKey`).
        if credentials.identity != nil { stored.username = account.credentials.username }
        account.credentials = stored
        if !name.isEmpty { account.name = name }
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index] = account
        } else {
            accounts.append(account)
        }
        return account
    }

    /// Classeviva ha rinnovato un accesso con SPID o CIE: quello vecchio può non valere più, quindi si salva
    /// subito.
    private func identityRenewed(_ identity: DigitalIdentity, account id: String, from source: ClassevivaClient?) {
        // Nel frattempo l'utente può aver rifatto l'accesso: vale quello.
        guard let index = accounts.firstIndex(where: { $0.id == id }),
              accounts[index].credentials.identity?.pa == identity.pa else { return }
        accounts[index].credentials.identity = identity
        saveAccounts()
        // Un'altra sessione dello stesso account (es. riaperto mentre il rinnovo era in corso).
        if client !== source, activeAccountID == id, !isDemo { client?.credentials = accounts[index].credentials }
    }

    /// Passa all'account appena aggiunto (o aggiornato) con la sessione usata per verificarlo.
    private func enter(_ account: SavedAccount, session probe: ClassevivaClient) async {
        if phase == .signedIn {
            // Account aggiunto mentre l'app è aperta: stessa dissolvenza del cambio di account.
            changeSession {
                self.activate(account, refresh: false)
                self.client?.adoptSession(from: probe)
                Task { await self.refreshAll() }
            }
            return
        }
        activate(account, refresh: false)
        client?.adoptSession(from: probe)
        await refreshAll()
    }

    /// Passa a un altro account salvato.
    func switchAccount(to id: String) {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        guard isDemo || account.id != activeAccountID else { return }
        // Dalla demo: si esce come con "Esci dalla demo" (cache e orario di prova cancellati).
        changeSession {
            if self.isDemo { self.leaveDemo() }
            self.activate(account)
        }
    }

    /// Cambia sessione con una dissolvenza: l'interfaccia scompare, i dati cambiano senza
    /// animazioni (nessun elemento si ridimensiona per accogliere i nuovi contenuti) e poi
    /// riappare. Fuori dall'app già avviata (avvio, schermata di accesso) cambia subito: lì
    /// c'è già la transizione tra le schermate.
    private func changeSession(_ change: @escaping () -> Void) {
        guard phase == .signedIn else { change(); return }
        let alreadyFading = pendingSessionChange != nil
        pendingSessionChange = change
        guard !alreadyFading else { return }
        withAnimation(Motion.effects) {
            isChangingSession = true
        } completion: {
            guard let change = self.pendingSessionChange else { return }
            self.pendingSessionChange = nil
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { change() }
            Task { @MainActor in
                await self.waitForSessionContent()
                // Un attimo per disegnare i nuovi dati mentre l'interfaccia è ancora nascosta.
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.easeIn(duration: 0.25)) { self.isChangingSession = false }
            }
        }
    }

    /// Rende attivo un account: azzera i dati, mostra subito la cache e aggiorna.
    private func activate(_ account: SavedAccount, refresh: Bool = true) {
        resetData()
        isDemo = false
        UserDefaults.standard.set(false, forKey: Self.demoKey)
        activeAccountID = account.id
        UserDefaults.standard.set(account.id, forKey: activeKey)
        loginName = account.name
        timetable.load(owner: account.id)
        loadNoticeReminders(owner: account.id)
        cloudSync.pullTimetable(account.id)
        let client = ClassevivaClient(transport: makeTransport(), cacheNamespace: "live-\(account.id)",
                                      credentials: account.credentials)
        client.onIdentityRenewed = { [weak self, weak client] identity in
            self?.identityRenewed(identity, account: account.id, from: client)
        }
        self.client = client
        loadFromCache()
        withAnimation { phase = .signedIn }
        if refresh { Task { await refreshAll() } }
    }

    /// Durante il cambio di sessione l'interfaccia riappare quando ci sono i dati: subito se
    /// c'è la cache dell'account, altrimenti (demo, account mai aperto) a fine aggiornamento,
    /// così i contenuti non compaiono a pezzi trasformando la pagina. Al massimo 3 secondi.
    private func waitForSessionContent() async {
        guard card == nil, registerAgenda.isEmpty, registerGrades.isEmpty else { return }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, lastUpdated == nil, refreshMessage == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// Apre la demo. Si può aprire anche con un account collegato: `activeAccountID` resta
    /// impostato, così uscendo dalla demo si torna a quell'account.
    func startDemo() {
        changeSession { self.beginDemo() }
    }

    private func beginDemo() {
        resetData()
        isDemo = true
        UserDefaults.standard.set(true, forKey: Self.demoKey)
        timetable.load(owner: "demo")
        loadNoticeReminders(owner: "demo")
        client = ClassevivaClient(transport: DemoTransport(), cacheNamespace: "demo",
                                  credentials: Credentials(username: "demo", password: "demo"))
        withAnimation { phase = .signedIn }
        Task { await refreshAll() }
    }

    /// Riapre la demo da capo (menu di debug, demo come account genitore, 4.1.2): i dati salvati della demo
    /// si cancellano, così la tessera e le assenze arrivano di nuovo dal server finto. L'orario resta.
    func restartDemo() {
        guard isDemo else { return }
        changeSession {
            self.resetData()
            self.removeCaches(owner: "demo")
            self.beginDemo()
        }
    }

    /// Esce dall'account attivo (o dalla demo). Se ci sono altri account salvati
    /// passa al successivo, altrimenti torna alla schermata di accesso.
    func signOut() {
        if cloud != nil, !isDemo {
            Task { await cloudSignOut() }
            return
        }
        if isDemo {
            if let next = accountAfterDemo {
                changeSession {
                    self.leaveDemo()
                    self.activate(next)
                }
            } else {
                leaveDemo()
                endSession()
            }
            return
        }
        if let id = activeAccountID {
            removeAccount(id)
        } else {
            endSession()
        }
    }

    private func leaveDemo() {
        resetData()
        removeCaches(owner: "demo")
        // L'orario della demo è di prova: uscendo si cancella come il resto.
        timetable.load(owner: nil)
        TimetableStore.removeData(owner: "demo")
        loadNoticeReminders(owner: nil)
        #if os(iOS)
        noticeDates.removeData(owner: "demo")
        #endif
        UserDefaults.standard.set(false, forKey: Self.demoKey)
        isDemo = false
    }

    /// Rimuove un account salvato e la sua cache. Se è quello attivo si passa al successivo
    /// con la stessa dissolvenza del cambio di account.
    func removeAccount(_ id: String) {
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        if id == activeAccountID, !isDemo, accounts.count > 1 {
            changeSession { self.performRemoval(of: account) }
        } else {
            performRemoval(of: account)
        }
    }

    /// Esce da tutti gli account salvati sul dispositivo ("Esci da tutti" dell'introduzione), senza
    /// passare dall'uno all'altro. Non con l'account BCW (lì si scollega) né nella demo.
    func removeAllAccounts() {
        guard cloud == nil, !isDemo else { return }
        for account in accounts where account.id != activeAccountID {
            performRemoval(of: account)
        }
        if let active = activeAccount {
            performRemoval(of: active)
        } else {
            endSession()
        }
    }

    private func performRemoval(of account: SavedAccount) {
        let id = account.id
        guard accounts.contains(where: { $0.id == id }) else { return }
        if id == activeAccountID, !isDemo { resetData() }
        removeCaches(owner: account.id)
        if cloud != nil {
            // L'orario di un account abbinato è sul server: dal dispositivo se ne va con l'account.
            TimetableStore.removeData(owner: account.id)
            if account.usesIdentity {
                Keychain.saveAccounts(Keychain.loadAccounts().filter { $0.id != id })
            } else {
                cloudSync.forgetTimetable(account.id)
            }
        }
        accounts.removeAll { $0.id == id }
        saveAccounts()
        guard id == activeAccountID, !isDemo else { return }
        if let next = accounts.first {
            activate(next)
        } else {
            endSession()
        }
    }

    private func endSession() {
        resetData()
        activeAccountID = nil
        timetable.load(owner: nil)
        loadNoticeReminders(owner: nil)
        UserDefaults.standard.removeObject(forKey: activeKey)
        Task { await Reminders.reschedule(events: [], hour: 18, enabled: false, completed: []) }
        withAnimation { phase = .signedOut }
    }

    private func resetData() {
        client?.signOut(clearingCache: false)
        client = nil
        archives = [:]
        sessionID = UUID()
        refreshingClient = nil
        isRefreshing = false
        isOffline = false
        lastError = nil
        failures = [:]
        identityExpired = false
        card = nil
        loginName = nil
        registerGrades = []; periods = []; registerSubjects = []; updateAgenda(events: [], homework: []); absences = []
        notices = []; notes = []; didactics = []; documents = nil; calendarDays = []; schoolbooks = []
        registerLessons = [:]; loadedLessonDays = []
        lastUpdated = nil
        #if os(iOS)
        smart.reset()
        noticeDates.reset()
        #endif
    }

    /// Le circolari da ricordare di un account (sul dispositivo, `NoticeDates`).
    private func loadNoticeReminders(owner: String?) {
        #if os(iOS)
        noticeDates.load(owner: owner)
        #endif
    }

    /// Aggiorna nome e scuola dell'account salvato con i dati della scheda.
    private func updateActiveAccount(from card: Card) {
        guard !isDemo, let index = accounts.firstIndex(where: { $0.id == activeAccountID }) else { return }
        let name = card.fullName.trimmingCharacters(in: .whitespaces)
        let school = card.schoolDescription
        guard (!name.isEmpty && accounts[index].name != name) || accounts[index].school != school else { return }
        if !name.isEmpty { accounts[index].name = name }
        accounts[index].school = school
        saveAccounts()
        let account = accounts[index]
        if let cloud, isLinked(account) {
            Task { try? await BCWAPI.updateAccount(token: cloud.token, id: account.id, name: account.name, school: account.school) }
        }
    }

    var credentialsForArchive: Credentials? { client?.credentials }

    /// Proprietario della cache su disco della sessione attuale.
    /// Di chi sono i dati in vista: `demo` o l'id dell'account attivo (anche le assenze consentite,
    /// `Preferences.absenceLimits`).
    var cacheOwner: String { isDemo ? "demo" : (activeAccountID ?? "live") }

    /// Archivio di un anno passato per la sessione attuale (viene azzerato cambiando sessione).
    func archive(for startYear: Int) -> ArchiveModel {
        _ = sessionID
        if let archive = archives[startYear] { return archive }
        let archive = ArchiveModel(startYear: startYear, owner: cacheOwner)
        archives[startYear] = archive
        return archive
    }

    /// Scarta l'archivio di un anno (e la sua cache) per ricaricarlo da capo.
    func reloadArchive(for startYear: Int) -> ArchiveModel {
        archives[startYear] = nil
        DiskCache.remove(namespace: ArchiveModel.cacheNamespace(owner: cacheOwner, startYear: startYear))
        return archive(for: startYear)
    }

    /// Elimina tutti i dati salvati su disco di un account (o della demo): risposte, archivi e file scaricati.
    private func removeCaches(owner: String) {
        DiskCache.remove(namespace: owner == "demo" ? "demo" : "live-\(owner)")
        for year in ArchiveModel.availableStartYears {
            DiskCache.remove(namespace: ArchiveModel.cacheNamespace(owner: owner, startYear: year))
        }
        try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory
            .appendingPathComponent("BCWFiles", isDirectory: true))
        #if os(iOS)
        if owner != "demo" { noticeDates.removeData(owner: owner) }
        #endif
    }

    // MARK: Collegamenti

    /// Apre un collegamento `bcw://` (dai widget): `MainTabView` sceglie la scheda e la scheda il
    /// giorno. All'avvio dell'app da un widget può arrivare prima della sessione: resta in attesa
    /// finché le schede non compaiono. Senza account non fa nulla.
    func open(_ url: URL) {
        // `bcw://app` (tocco sull'attività in diretta con "Apri BCW"): l'app si apre dov'era rimasta.
        guard let link = DeepLink(url: url), link != .app else { return }
        // BCW+ si apre anche senza account (la schermata dell'acquisto non ne ha bisogno).
        if link == .plus {
            PlusStore.shared.presentPaywall()
            return
        }
        #if os(iOS)
        // "Riprendi" e "Riprova" dell'attività in diretta di Gemma, che si può scaricare già dall'introduzione.
        if link == .model(resumes: true) { smart.gemma.resumeDownload() }
        #endif
        guard phase != .signedOut else { return }
        openedLink = link
    }

    // MARK: Account BCW

    var isCloud: Bool { cloud != nil }

    /// L'account è abbinato all'account BCW, che ne sincronizza l'orario (quelli con SPID o CIE non lo sono mai).
    func isLinked(_ account: SavedAccount) -> Bool { cloud != nil && !account.usesIdentity }

    /// L'account attivo è abbinato all'account BCW.
    var isActiveLinked: Bool { activeAccount.map(isLinked) ?? false }

    /// Spiegazione per la conferma di uscita dall'account BCW.
    var cloudSignOutMessage: String {
        let base = "Gli account Classeviva abbinati e i loro dati verranno rimossi da questo dispositivo. Restano nel tuo account BCW: li ritroverai accedendo di nuovo."
        return accounts.contains(where: \.usesIdentity) ? "\(base) Quelli con SPID o CIE restano qui." : base
    }

    /// Accede all'account BCW (o lo crea con `register`) e passa agli account Classeviva abbinati.
    /// Gli account del dispositivo non ancora abbinati finiscono in `localAccountsToLink`.
    func cloudSignIn(username: String, password: String, register: Bool) async throws {
        let session = try await BCWAPI.signIn(username: username.trimmingCharacters(in: .whitespaces),
                                              password: password, register: register)
        let remote = try await BCWAPI.accounts(token: session.token).compactMap(\.savedAccount)
        let local = cloud == nil ? Keychain.loadAccounts() : []
        // Senza password (SPID o CIE) un account non si può abbinare: resta qui insieme a quelli abbinati.
        let candidates = local.filter { account in
            !account.usesIdentity && !remote.contains { $0.isSameProfile(as: account) }
        }
        cloudNotice = nil
        cloudRefreshedAt = .now
        changeSession {
            if self.isDemo { self.leaveDemo() }
            self.cloudSync.reset()
            self.cloud = session
            Keychain.saveCloudSession(session)
            let onDevice = self.onDeviceAccounts()
            self.accounts = remote + onDevice
            self.saveAccounts()
            if let first = remote.first ?? onDevice.first(where: { $0.id == self.activeAccountID }) ?? onDevice.first {
                self.activate(first)
            } else {
                self.endSession()
            }
            self.cloudSync.pullSettings()
            // La proposta arriva quando l'account BCW è già aperto (dopo la dissolvenza).
            self.localAccountsToLink = candidates
        }
    }

    private func linkOnServer(_ credentials: Credentials, token: String) async throws -> SavedAccount {
        do {
            let remote = try await BCWAPI.link(token: token, credentials: credentials)
            guard let account = remote.savedAccount else {
                throw BCWError(code: "decoding", message: "Risposta inattesa dal server BCW.")
            }
            return account
        } catch let error as BCWError where error.isUnauthorized {
            cloudSessionExpired()
            throw error
        }
    }

    /// Aggiunge o aggiorna un account abbinato (stesso id del server).
    @discardableResult
    private func upsertCloudAccount(_ remote: SavedAccount) -> SavedAccount {
        guard let index = accounts.firstIndex(where: { $0.id == remote.id }) else {
            accounts.append(remote)
            return remote
        }
        accounts[index].credentials = remote.credentials
        accounts[index].name = remote.name
        if let school = remote.school { accounts[index].school = school }
        return accounts[index]
    }

    /// Abbina all'account BCW gli account del dispositivo, copiandone l'orario.
    func linkLocalAccounts(_ locals: [SavedAccount]) async {
        var failures: [String] = []
        for local in locals {
            guard let cloud else { return }
            do {
                let linked = try await linkOnServer(local.credentials, token: cloud.token)
                let account = upsertCloudAccount(linked)
                saveAccounts()
                TimetableStore.copyData(from: local.id, to: account.id)
                cloudSync.pullTimetable(account.id)
            } catch {
                guard self.cloud != nil else { return }
                failures.append("\(local.name): \(error.localizedDescription)")
            }
        }
        if phase == .signedOut, let first = accounts.first { activate(first) }
        if !failures.isEmpty { linkFailureMessage = failures.joined(separator: "\n") }
    }

    /// Aggiorna gli account abbinati e sincronizza impostazioni e orario dell'account attivo
    /// (all'avvio, aggiornando, tornando nell'app; al massimo ogni 30 secondi senza `force`).
    func refreshCloud(force: Bool = false) async {
        guard let session = cloud, !cloudRefreshing else { return }
        guard force || Date().timeIntervalSince(cloudRefreshedAt) > 30 else { return }
        cloudRefreshing = true
        defer { cloudRefreshing = false }
        do {
            let remote = try await BCWAPI.accounts(token: session.token).compactMap(\.savedAccount)
            guard cloud == session else { return }
            cloudRefreshedAt = .now
            applyRemoteAccounts(remote)
        } catch let error as BCWError where error.isUnauthorized {
            if cloud == session { cloudSessionExpired() }
            return
        } catch {
            // Senza rete restano gli account salvati; si riprova al prossimo aggiornamento.
            return
        }
        cloudSync.pullSettings()
        if let active = activeAccount, !isDemo { cloudSync.pullTimetable(active.id) }
    }

    /// Allinea gli account abbinati a quelli del server (aggiunti o tolti da un altro dispositivo).
    private func applyRemoteAccounts(_ list: [SavedAccount]) {
        let active = isDemo ? nil : activeAccount
        // Quelli con SPID o CIE non sono sul server: restano com'erano.
        let removed = accounts.filter { account in !account.usesIdentity && !list.contains { $0.id == account.id } }
        var next: [SavedAccount] = []
        for remote in list {
            if var existing = accounts.first(where: { $0.id == remote.id }) {
                existing.credentials = remote.credentials
                existing.name = remote.name
                if let school = remote.school { existing.school = school }
                next.append(existing)
            } else {
                next.append(remote)
            }
        }
        next += accounts.filter(\.usesIdentity)
        if next != accounts {
            accounts = next
            saveAccounts()
        }
        for account in removed {
            removeCaches(owner: account.id)
            TimetableStore.removeData(owner: account.id)
            cloudSync.forgetTimetable(account.id)
        }
        // Password cambiata da un altro dispositivo: il prossimo accesso usa quella nuova.
        if let active, !active.usesIdentity, let fresh = next.first(where: { $0.id == active.id }),
           fresh.credentials != active.credentials {
            client?.credentials = fresh.credentials
        }
        guard !isDemo else { return }
        if let active, !next.contains(where: { $0.id == active.id }) {
            if let first = next.first {
                changeSession { self.activate(first) }
            } else {
                endSession()
            }
        } else if phase == .signedOut, let first = next.first {
            activate(first)
        }
    }

    /// Scollega un account Classeviva dall'account BCW (con il suo orario sul server). Uno con SPID o CIE, che
    /// non è abbinato, si toglie dal dispositivo e basta.
    func unlinkAccount(_ id: String) async throws {
        guard let cloud, !accounts.contains(where: { $0.id == id && $0.usesIdentity }) else {
            removeAccount(id)
            return
        }
        do {
            try await BCWAPI.unlink(token: cloud.token, id: id)
        } catch let error as BCWError where error.isUnauthorized {
            cloudSessionExpired()
            return
        } catch let error as BCWError where error.code == "not_found" {
            // Già scollegato, ad esempio da un altro dispositivo.
        }
        removeAccount(id)
    }

    /// Esce dall'account BCW: gli account abbinati, le loro cache e i loro orari spariscono dal
    /// dispositivo (restano sul server) e tornano quelli salvati sul dispositivo. Quelli con SPID o CIE restano.
    func cloudSignOut() async {
        guard let session = cloud else { return }
        // Le ultime modifiche in attesa partono prima di uscire (al massimo 3 secondi).
        await cloudSync.flush(timeout: .seconds(3))
        // Una sessione ricevuta dall'iPhone ("Accedi con l'iPhone" di BCW Companion) è la stessa
        // dell'iPhone: chiuderla sul server farebbe uscire anche lui. Si dimentica e basta.
        if !sharesCloudSessionWithPhone {
            Task { try? await BCWAPI.signOut(token: session.token) }
        }
        leaveCloud()
    }

    func cloudSessionExpired() {
        guard cloud != nil else { return }
        leaveCloud(notice: "La sessione dell'account BCW è scaduta o è stata chiusa: accedi di nuovo.")
    }

    private func leaveCloud(notice: String? = nil) {
        guard let session = cloud else { return }
        let cloudAccounts = accounts.filter { !$0.usesIdentity }
        cloudNotice = notice
        lastCloudUsername = session.user.username
        localAccountsToLink = []
        changeSession {
            guard self.cloud != nil else { return }
            let current = self.activeAccountID
            if self.isDemo { self.leaveDemo() } else { self.resetData() }
            for account in cloudAccounts {
                self.removeCaches(owner: account.id)
                TimetableStore.removeData(owner: account.id)
            }
            Keychain.saveCloudSession(nil)
            Keychain.saveCloudAccounts([])
            UserDefaults.standard.removeObject(forKey: Self.activeCloudAccountKey)
            UserDefaults.standard.removeObject(forKey: Self.sharedCloudSessionKey)
            self.cloudSync.reset()
            self.cloud = nil
            #if os(iOS)
            // Senza avvisare la sincronizzazione: sul server restano per gli altri dispositivi.
            self.preferences.applySynced([SmartReadings.key: SmartReadings().json])
            #endif
            self.accounts = Keychain.loadAccounts()
            let storedID = UserDefaults.standard.string(forKey: Self.activeAccountKey)
            // Da un account con SPID o CIE, che c'era già, si resta lì.
            if let next = self.accounts.first(where: { $0.id == current })
                ?? self.accounts.first(where: { $0.id == storedID }) ?? self.accounts.first {
                self.activate(next)
            } else {
                self.endSession()
            }
        }
    }

    func changeCloudPassword(current: String, new: String) async throws {
        guard let session = cloud else { return }
        let token = try await BCWAPI.changePassword(token: session.token, current: current, new: new)
        let updated = BCWSession(token: token, user: session.user)
        cloud = updated
        Keychain.saveCloudSession(updated)
    }

    func deleteCloudAccount(password: String) async throws {
        guard let session = cloud else { return }
        try await BCWAPI.deleteAccount(token: session.token, password: password)
        leaveCloud()
    }

    /// Le impostazioni sono cambiate da un altro dispositivo.
    func settingsApplied() {
        guard phase == .signedIn else { return }
        Task { await rescheduleReminders() }
    }

    // MARK: Lato Classeviva

    /// Profilo e token di Classeviva dell'account attivo, che provano a BCW-api l'accesso.
    private func classevivaIdentity() async throws -> (ident: String, token: String) {
        guard let client, !isDemo else { throw BCWError(code: "demo", message: "Non disponibile nella demo.") }
        return try await client.currentSession()
    }

    /// Gli account BCW a cui è abbinato il profilo Classeviva attivo.
    func classevivaLinks() async throws -> [BCWLink] {
        let identity = try await classevivaIdentity()
        return try await BCWAPI.links(ident: identity.ident, classevivaToken: identity.token)
    }

    /// Scollega il profilo attivo da un account BCW (`nil` = da tutti).
    func removeClassevivaLink(_ id: String?) async throws {
        let identity = try await classevivaIdentity()
        try await BCWAPI.removeLink(id: id, ident: identity.ident, classevivaToken: identity.token)
        // Se era un abbinamento di questo account BCW, l'elenco degli account cambia.
        if cloud != nil { await refreshCloud(force: true) }
    }

    // MARK: Caricamento

    private var schoolYear: (start: Date, end: Date, startYear: Int) { CVDate.schoolYear() }

    private var agendaPath: String {
        "agenda/all/\(CVDate.apiString(schoolYear.start))/\(CVDate.apiString(schoolYear.end))"
    }

    /// Mostra subito gli ultimi dati salvati, prima che arrivi la risposta di rete.
    private func loadFromCache() {
        guard let client else { return }
        card = client.cached(CardResponse.self, "card")?.card
        registerGrades = Self.gradePaths.lazy.compactMap { client.cached(GradesResponse.self, $0) }.first?.grades ?? []
        periods = client.cached(PeriodsResponse.self, "periods")?.periods ?? []
        registerSubjects = client.cached(SubjectsResponse.self, "subjects")?.subjects ?? []
        updateAgenda(events: client.cached(AgendaResponse.self, agendaPath)?.events ?? [],
                     homework: client.cached(HomeworksResponse.self, ClassevivaClient.homeworkPath)?.items
                         .map(AgendaEvent.init(homework:)) ?? [])
        absences = client.cached(AbsencesResponse.self, "absences/details")?.events ?? []
        notices = client.cached(NoticeboardResponse.self, "noticeboard")?.items ?? []
        notes = client.cached(NotesResponse.self, "notes/all")?.notes ?? []
        calendarDays = client.cached(CalendarResponse.self, "calendar/all")?.days ?? []
        dataArrived()
    }

    func refreshAll() async {
        guard let client else { return }
        // Già in corso per questo account (es. quello partito all'avvio mentre gira l'aggiornamento in
        // background, o un secondo Aggiorna): si aspetta che finisca, così chi chiama ritrova i dati
        // nuovi e le notifiche già partite. Prima tornava subito: in background l'aggiornamento finiva
        // prima di quello dell'avvio, iOS sospendeva l'app a metà e le notifiche delle novità
        // arrivavano solo alla riapertura (segnalato da un utente: "in ritardo, o mai").
        if refreshingClient === client {
            while refreshingClient === client {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            return
        }
        if cloud != nil { Task { await refreshCloud() } }
        refreshingClient = client
        isRefreshing = true
        lastError = nil
        identityExpired = false
        defer {
            if refreshingClient === client {
                refreshingClient = nil
                isRefreshing = false
            }
        }

        // Il primo login serve a tutte le richieste successive.
        do {
            try await client.ensureToken()
        } catch let error as URLError {
            guard client === self.client else { return }
            isOffline = true
            lastError = offlineMessage(error)
            return
        } catch {
            guard client === self.client else { return }
            if !accessLost(error) { lastError = error.localizedDescription }
            return
        }

        // Le notifiche delle novità di ogni tipo partono appena arrivano i suoi dati (`loadThenNotify`),
        // senza aspettare le altre richieste.
        let session = sessionID
        async let a: Void = loadCard()
        async let b: Void = loadThenNotify(.grades, session: session)
        async let c: Void = loadThenNotify(.agenda, session: session)
        async let d: Void = loadThenNotify(.absences, session: session)
        async let e: Void = loadThenNotify(.notices, session: session)
        async let f: Void = loadThenNotify(.notes, session: session)
        async let g: Void = loadCalendar()
        _ = await (a, b, c, d, e, f, g)
        guard client === self.client else { return }
        registerLessons = [:]
        loadedLessonDays = []
        lastUpdated = .now
        dataArrived()
    }

    /// Dati nuovi, dalla cache o da Classeviva: il modello scelto legge ciò su cui le regole non bastano.
    private func dataArrived() {
        #if os(iOS)
        smart.refresh()
        #endif
    }

    /// Scarica i dati di un tipo di novità e, se l'account è ancora quello, manda le sue notifiche.
    private func loadThenNotify(_ kind: NewsKind, session: UUID) async {
        switch kind {
        case .grades: await loadGrades()
        case .agenda: await loadAgenda(notifyingFor: session)
        case .absences: await loadAbsences()
        case .notices: await loadNotices()
        case .notes: await loadNotes()
        }
        guard session == sessionID else { return }
        await NewsNotifications.process(model: self, kinds: [kind])
    }

    private func offlineMessage(_ error: URLError) -> String {
        "Sei offline: stai vedendo gli ultimi dati salvati."
    }

    /// Classeviva non fa più entrare con questo accesso: l'avviso dice come rifarlo. `false` per gli altri
    /// errori.
    private func accessLost(_ error: Error) -> Bool {
        switch error as? APIError {
        case .identityExpired:
            lastError = "L'accesso con SPID o CIE di \(displayName) è scaduto."
            identityExpired = true
        case .wrongCredentials:
            lastError = "Le credenziali di \(displayName) non sono più valide. Accedi di nuovo da Tu › Account › Aggiungi account."
        default:
            return false
        }
        return true
    }

    private func sectionFailed(_ section: RegisterSection, _ error: Error) {
        if accessLost(error) { return }
        if error is URLError {
            // Senza rete non è un problema della sezione.
            if lastError == nil { lastError = error.localizedDescription }
        } else {
            failures[section] = error.localizedDescription
        }
    }

    /// Scarica un endpoint e applica il risultato. Gli errori delle sezioni principali (`section`)
    /// finiscono nell'avviso in cima; quelli delle altre vengono solo restituiti, così non compaiono in
    /// Dashboard o in Voti.
    @discardableResult
    private func run<T: Decodable>(_ type: T.Type, _ path: String, method: HTTPMethod = .get,
                                   section: RegisterSection? = nil, apply: (T) -> Void) async -> String? {
        guard let client else { return nil }
        do {
            let result = try await client.fetch(type, path, method: method)
            guard client === self.client else { return nil }
            apply(result.value)
            if let section {
                failures[section] = nil
                if result.fromCache {
                    isOffline = true
                    lastError = "Sei offline: stai vedendo gli ultimi dati salvati."
                } else {
                    isOffline = false
                }
            }
            return nil
        } catch {
            guard client === self.client else { return nil }
            if let section { sectionFailed(section, error) }
            return error.localizedDescription
        }
    }

    func loadCard() async {
        await run(CardResponse.self, "card", section: .card) {
            self.card = $0.card
            if let card = $0.card { self.updateActiveAccount(from: card) }
        }
    }

    func loadGrades() async {
        async let p: String? = run(PeriodsResponse.self, "periods", section: .periods) { self.periods = $0.periods }
        async let s: String? = run(SubjectsResponse.self, "subjects", section: .subjects) { self.registerSubjects = $0.subjects }
        async let g: Void = loadGradeList()
        _ = await (p, s, g)
    }

    private func loadGradeList() async {
        guard let client else { return }
        do {
            let result = try await client.fetchFirst(GradesResponse.self, Self.gradePaths) { !$0.grades.isEmpty }
            guard client === self.client else { return }
            registerGrades = result.value.grades.sorted { $0.date > $1.date }
            failures[.grades] = nil
            if result.fromCache { isOffline = true }
        } catch {
            guard client === self.client else { return }
            sectionFailed(.grades, error)
        }
    }

    func loadAgenda() async {
        await loadAgenda(notifyingFor: nil)
    }

    /// Agenda e compiti del modulo Compiti. Con `session` le notifiche dei compiti e delle verifiche
    /// dell'agenda partono appena arriva l'agenda: i compiti del modulo Compiti possono metterci di più
    /// (fino a tre strade, con l'accesso al sito), e le loro notifiche partono dopo (`loadThenNotify`).
    private func loadAgenda(notifyingFor session: UUID?) async {
        async let events: String? = run(AgendaResponse.self, agendaPath, section: .agenda) { self.updateAgenda(events: $0.events) }
        async let homework: Void = loadHomework()
        _ = await events
        if let session, session == sessionID {
            // Solo se le novità dell'agenda sono già state viste almeno una volta: la prima volta si
            // ricordano tutte insieme, compiti compresi (altrimenti questi sembrerebbero nuovi).
            await NewsNotifications.process(model: self, kinds: [.agenda], establishingBaseline: false)
        }
        _ = await homework
        await rescheduleReminders()
    }

    /// I compiti del modulo Compiti di Classeviva (issue 16), che `agenda/all` non contiene. Se non
    /// arrivano restano quelli di prima, senza errori nel banner: è una fonte in più.
    private func loadHomework() async {
        guard let client else { return }
        guard let result = try? await client.homework(), client === self.client else { return }
        let items = result.value.items
        preferences.importDoneHomework(items.filter(\.isDone).map { AgendaEvent.homeworkEventID($0.id) })
        updateAgenda(homework: items.map(AgendaEvent.init(homework:)))
    }

    /// Unisce le due fonti dell'agenda (`nil` = quella fonte non cambia).
    private func updateAgenda(events: [AgendaEvent]? = nil, homework: [AgendaEvent]? = nil) {
        if let events { agendaSources.events = events }
        if let homework { agendaSources.homework = homework }
        registerAgenda = AgendaEvent.merging(agendaSources.events, homework: agendaSources.homework)
    }

    /// Il calcolo di `agenda`.
    private func readAgenda() -> [AgendaEvent] {
        // Anche a dati uguali un aggiornamento la rifà: "oggi" può essere cambiato.
        _ = lastUpdated
        var events = registerAgenda
        if preferences.uses(.events) {
            events = SmartAgenda.read(events, context: SmartContext(
                today: .today, subjects: subjects,
                entries: { [timetable] in timetable.entries(on: $0.date, includingDraft: false) },
                isHoliday: { [unowned self] in calendarStatus(on: $0.date)?.isHoliday == true },
                corrections: preferences.eventCorrections, guesses: smartGuesses,
                lessons: { [unowned self] in lessonsByDay.values.flatMap(\.self) }))
        }
        events = preferences.subjectNames.agenda(events)
        #if os(iOS)
        // Le scadenze delle circolari che l'utente vuole ricordare, insieme al resto.
        if preferences.uses(.notices), !noticeDates.reminders.isEmpty {
            events = (events + noticeDates.reminders.map(AgendaEvent.init(notice:))).sorted { $0.begin < $1.begin }
        }
        #endif
        return events
    }

    func loadAbsences() async {
        await run(AbsencesResponse.self, "absences/details", section: .absences) {
            self.absences = $0.events.sorted { $0.date > $1.date }
        }
    }

    // MARK: Giustificazioni (account genitore)

    /// Configurazione delle giustificazioni online della scuola (`nil` senza account o se non risponde).
    func justificationConfig() async -> JustificationConfig? {
        guard let client else { return nil }
        return try? await client.justificationConfig()
    }

    /// Invia una giustificazione e ricarica le assenze (lo stato diventa "in approvazione").
    func justify(_ request: JustificationRequest) async throws {
        guard let client else { throw APIError.notAuthenticated }
        try await client.justify(request)
        await loadAbsences()
    }

    func loadNotices() async {
        await run(NoticeboardResponse.self, "noticeboard", section: .notices) {
            self.notices = $0.items.filter { !$0.isDeleted }.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        }
    }

    func loadNotes() async {
        await run(NotesResponse.self, "notes/all", section: .notes) { self.notes = $0.notes }
    }

    @discardableResult
    func loadDidactics() async -> String? {
        await run(DidacticsResponse.self, "didactics") { self.didactics = $0.teachers }
    }

    @discardableResult
    func loadDocuments() async -> String? {
        await run(DocumentsResponse.self, "documents", method: .post) { self.documents = $0 }
    }

    func loadCalendar() async {
        await run(CalendarResponse.self, "calendar/all", section: .calendar) { self.calendarDays = $0.days }
    }

    @discardableResult
    func loadSchoolbooks() async -> String? {
        await run(SchoolbooksResponse.self, "schoolbooks") { self.schoolbooks = $0.courses }
    }

    func rescheduleReminders() async {
        #if os(watchOS)
        // Su Apple Watch i promemoria dell'app per iPhone arrivano già (iOS inoltra le notifiche): BCW
        // Companion li programma da sé solo senza l'app sull'iPhone, così non arrivano due volte.
        let enabled = preferences.homeworkReminders && !CompanionLink.shared.isCompanionAppInstalled
        #else
        let enabled = preferences.homeworkReminders
        #endif
        // Una circolare da ricordare l'ha scelta l'utente: il suo promemoria arriva anche con quelli dei compiti
        // spenti.
        let events = enabled ? agenda : agenda.filter { $0.notice != nil }
        await Reminders.reschedule(events: events, hour: preferences.reminderHour,
                                   enabled: enabled || !events.isEmpty,
                                   completed: preferences.completedHomework,
                                   hidingDetails: preferences.notificationsHideDetails)
    }

    // MARK: Lezioni

    func lessons(on day: Date) -> [Lesson] {
        lessonsByDay[CVDate.dayKey(day)] ?? []
    }

    func hasLoadedLessons(on day: Date) -> Bool {
        loadedLessonDays.contains(CVDate.dayKey(day))
    }

    /// Scarica le lezioni dei giorni non ancora caricati nell'intervallo (solo giorni passati e oggi).
    func ensureLessons(from: Date, to: Date) async {
        guard let client else { return }
        let end = min(to.startOfDay, Date().startOfDay)
        var start = from.startOfDay
        while start <= end, loadedLessonDays.contains(CVDate.dayKey(start)) { start = start.adding(days: 1) }
        guard start <= end else { return }
        let path = "lessons/\(CVDate.apiString(start))/\(CVDate.apiString(end))"
        do {
            let result = try await client.fetch(LessonsResponse.self, path)
            guard client === self.client else { return }
            var day = start
            while day <= end {
                let key = CVDate.dayKey(day)
                loadedLessonDays.insert(key)
                registerLessons[key] = []
                day = day.adding(days: 1)
            }
            for lesson in result.value.lessons {
                registerLessons[CVDate.dayKey(lesson.date), default: []].append(lesson)
            }
            for key in registerLessons.keys {
                registerLessons[key]?.sort { $0.hour < $1.hour }
            }
        } catch {
            // Le lezioni non sono essenziali: in caso di errore restano vuote.
        }
    }

    /// Lezioni di un intervallo, senza salvarle (usato dal registro per materia).
    func fetchLessons(from: Date, to: Date) async throws -> [Lesson] {
        guard let client else { return [] }
        let path = "lessons/\(CVDate.apiString(from))/\(CVDate.apiString(to))"
        return preferences.subjectNames.lessons(try await client.fetch(LessonsResponse.self, path).value.lessons)
    }

    // MARK: Bacheca

    /// Apre una comunicazione (segnandola come letta) ed eventualmente aderisce, firma o risponde.
    func openNotice(_ notice: Notice, join: Bool? = nil, sign: Bool? = nil, text: String? = nil) async throws -> NoticeDetail {
        guard let client else { throw APIError.notAuthenticated }
        // Per la sola lettura si invia un corpo vuoto: `{}` viene rifiutato dal server.
        var body: [String: Any] = [:]
        if let join { body["join"] = join }
        if let sign { body["sign"] = sign }
        if let text { body["text"] = text }
        let data = body.isEmpty ? nil : try JSONSerialization.data(withJSONObject: body)
        let path = "noticeboard/read/\(notice.eventCode)/\(notice.pubId)/101"
        let detail = try await client.fetch(NoticeDetail.self, path, method: .post, body: data, useCache: false).value
        if let index = notices.firstIndex(where: { $0.id == notice.id }) {
            notices[index].isRead = true
        }
        return detail
    }

    func downloadAttachment(_ attachment: NoticeAttachment, of notice: Notice) async throws -> URL {
        guard let client else { throw APIError.notAuthenticated }
        // Classeviva risponde "item must first be read" se la comunicazione non è stata aperta.
        if notices.first(where: { $0.id == notice.id })?.isRead != true {
            _ = try await openNotice(notice)
        }
        let path = "noticeboard/attach/\(notice.eventCode)/\(notice.pubId)/\(attachment.number)"
        return try await client.download(path, suggestedName: attachment.fileName)
    }

    var unreadNoticesCount: Int { notices.filter { !$0.isRead }.count }

    /// "Leggi tutto" della Bacheca: segna come lette tutte le comunicazioni da leggere, aprendole su
    /// Classeviva come la lettura normale (che è l'unico modo per segnarle), quattro alla volta.
    /// Adesioni e firme non vengono toccate. Restituisce quante non è riuscita a segnare.
    func markAllNoticesRead() async -> Int {
        var pending = notices.filter { !$0.isRead }[...]
        var failed = 0
        await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<4 {
                guard let notice = pending.popFirst() else { break }
                group.addTask { @MainActor in (try? await self.openNotice(notice)) != nil }
            }
            for await succeeded in group {
                if !succeeded { failed += 1 }
                if let notice = pending.popFirst() {
                    group.addTask { @MainActor in (try? await self.openNotice(notice)) != nil }
                }
            }
        }
        return failed
    }

    // MARK: Note

    func readNote(_ note: DisciplinaryNote) async {
        guard let client, !note.isRead else { return }
        let path = "notes/\(note.category.rawValue)/read/\(note.id)"
        if let response = try? await client.fetch(NoteReadResponse.self, path, method: .post, useCache: false).value,
           let index = notes.firstIndex(where: { $0.id == note.id && $0.category == note.category }) {
            notes[index].isRead = true
            if let text = response.text, !text.isEmpty { notes[index].text = text }
        }
    }

    // MARK: Didattica

    func openDidacticContent(_ content: DidacticContent) async throws -> DidacticItem {
        guard let client else { throw APIError.notAuthenticated }
        let result = try await client.raw(.get, "didactics/item/\(content.id)")
        if result.isJSON, let json = try? JSONSerialization.jsonObject(with: result.data) as? [String: Any] {
            let item = json["item"] as? [String: Any] ?? json
            if let link = item["link"] as? String, let url = URL(string: link.hasPrefix("http") ? link : "https://\(link)") {
                return .link(url)
            }
            if let text = item["text"] as? String { return .text(text) }
        }
        let url = try ClassevivaClient.writeTemporary(result.data, name: result.fileName ?? content.name,
                                                      contentType: result.contentType)
        return .file(url)
    }

    // MARK: Documenti

    func downloadDocument(_ document: ReportDocument) async throws -> URL {
        guard let client else { throw APIError.notAuthenticated }
        let check = try await client.fetch(DocumentCheckResponse.self, "documents/check/\(document.documentHash)",
                                           method: .post, useCache: false).value
        guard check.available else {
            throw APIError.unavailable("Il documento non è ancora disponibile.")
        }
        return try await client.download("documents/read/\(document.documentHash)", method: .post,
                                         suggestedName: document.title + ".pdf")
    }

    // MARK: Dati derivati

    var gradeBook: GradeBook {
        GradeBook(grades: grades, periods: periods, mode: preferences.averageMode,
                  weighted: preferences.weightedAverage)
    }

    var displayName: String {
        card?.fullName ?? loginName ?? (isDemo ? "Giulia Esposito" : "Studente")
    }

    /// Classe dello studente, ricavata da agenda/lezioni (la scheda non la include).
    var classDescription: String? {
        registerAgenda.lazy.compactMap(\.classDescription).first
            ?? registerLessons.values.lazy.flatMap { $0 }.compactMap(\.classDescription).first
    }

    func events(on day: Date) -> [AgendaEvent] {
        eventsByDay[CVDate.dayKey(day)] ?? []
    }

    func absences(on day: Date) -> [AbsenceEvent] {
        absencesByDay[CVDate.dayKey(day)] ?? []
    }

    func calendarStatus(on day: Date) -> CalendarDay? {
        calendarByDay[CVDate.dayKey(day)]
    }

    /// Da giustificare: non quelle già giustificate online, in attesa che la scuola approvi.
    var unjustifiedAbsences: [AbsenceEvent] { absences.filter { !$0.isJustified && !$0.isAwaitingApproval } }
}

// MARK: - BCW Companion

extension AppModel {
    /// La sessione dell'account BCW è quella dell'iPhone, arrivata con "Accedi con l'iPhone" (BCW Companion).
    var sharesCloudSessionWithPhone: Bool { UserDefaults.standard.bool(forKey: Self.sharedCloudSessionKey) }

    /// Account arrivati dall'iPhone ("Accedi con l'iPhone" di BCW Companion su Apple Watch). Gli account del
    /// dispositivo si aggiungono a quelli già salvati qui (o li aggiornano, con un id proprio di questo
    /// dispositivo); la sessione dell'account BCW, se c'è, prende il posto di quella di prima con i suoi
    /// account abbinati (stesso id del server). Poi si apre l'account che l'iPhone sta usando, o il primo.
    func adoptCompanionAccounts(local: [SavedAccount], cloud session: BCWSession?, cloudAccounts: [SavedAccount],
                                activeProfile: Credentials?) {
        changeSession {
            if self.isDemo { self.leaveDemo() }
            var stored = Keychain.loadAccounts()
            for account in local {
                if let index = stored.firstIndex(where: { $0.matches(account.credentials) }) {
                    stored[index].credentials = account.credentials
                    stored[index].name = account.name
                    if let school = account.school { stored[index].school = school }
                } else {
                    stored.append(SavedAccount(credentials: account.credentials, name: account.name, school: account.school))
                }
            }
            Keychain.saveAccounts(stored)
            if let session {
                if self.cloud?.token != session.token { self.cloudSync.reset() }
                self.cloud = session
                Keychain.saveCloudSession(session)
                UserDefaults.standard.set(true, forKey: Self.sharedCloudSessionKey)
                self.accounts = cloudAccounts
                Keychain.saveCloudAccounts(cloudAccounts)
                self.cloudNotice = nil
                self.cloudRefreshedAt = .now
                self.cloudSync.pullSettings()
            } else if self.cloud == nil {
                self.accounts = stored
            }
            let target = activeProfile.flatMap { profile in self.accounts.first { $0.matches(profile) } } ?? self.accounts.first
            if let target {
                self.activate(target)
            } else {
                self.endSession()
            }
        }
    }
}
