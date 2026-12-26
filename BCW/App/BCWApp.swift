import SwiftUI
import UIKit
import UserNotifications

@main
struct BCWApp: App {
    @State private var model = AppModel()

    init() {
        ProtectedData.restartWhenAvailableIfNeeded()
        Theme.configureAppearance()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        #if DEBUG
        TimetableSelfTest.runIfRequested()
        IdentityLoginTests.runIfRequested()
        AppIconGenerator.runIfRequested()
        WidgetSelfTest.runIfRequested()
        #endif
        // BCW+: transazioni e acquisti promossi sull'App Store, ascoltati da subito (anche quando l'App Store
        // apre l'app a freddo per un acquisto promosso).
        PlusStore.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.preferences.appearance.colorScheme)
        }
        // Aggiornamento in background, uno solo per tutta l'app: notifiche delle novità, widget e
        // attività in diretta (`BackgroundRefresh`).
        .backgroundTask(.appRefresh(BackgroundRefresh.taskID)) {
            await BackgroundRefresh.run(model: model)
        }
        // Richiesta dell'attività in diretta di prima della 4.0, se è ancora in sospeso.
        .backgroundTask(.appRefresh(BackgroundRefresh.legacyTaskID)) {
            await BackgroundRefresh.run(model: model)
        }
        // Il download di Gemma 4 (`GemmaDownload`) finito o fermato con l'app chiusa.
        .backgroundTask(.urlSession(GemmaDownload.sessionID)) {
            await model.smart.gemma.finishBackgroundDownload()
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = BiometricLock()
    /// Orario di Class Timetable aperto da un'altra app ("Apri con BCW").
    @State private var openedTimetable: ClassTimetableImportRequest?
    @State private var openedFileError: String?
    /// File aperto con "Apri con BCW" ad app chiusa, arrivato prima della fine dell'avvio: si apre appena si
    /// sa se c'è un account (prima diceva "Accedi a un account" anche con un account salvato).
    @State private var pendingFileURL: URL?
    #if DEBUG
    /// Galleria di prova dei widget (`-BCWWidgetGallery YES`).
    @State private var showsWidgetGallery = UserDefaults.standard.bool(forKey: "BCWWidgetGallery")
    /// `-BCWOpenFile` con un file che non è un orario.
    @State private var debugPreview: URL?
    #endif

    var body: some View {
        ZStack {
            switch model.phase {
            case .launching:
                Theme.background.ignoresSafeArea()
            case .signedOut:
                // Sotto l'introduzione niente accesso, che ha forme animate: la fine lo mostra.
                if !Onboarding.shared.isPresented {
                    LoginView()
                        .transition(.opacity)
                }
            case .signedIn:
                Group {
                    MainTabView()
                }
                // Sotto il blocco con Face ID e l'introduzione niente fogli aperti da un collegamento
                // (il dettaglio dell'evento dall'attività in diretta aspetta lo sblocco).
                .environment(\.appIsBlocked, lock.isLocked || Onboarding.shared.isPresented)
                // Cambiando account tutto scompare e riappare con i nuovi dati (`changeSession`).
                .opacity(model.isChangingSession ? 0 : 1)
                .background(Theme.background.ignoresSafeArea())
                .transition(.opacity)
                .accessibilityHidden(Onboarding.shared.isPresented)
            }

            if lock.isLocked && model.phase == .signedIn {
                LockView(lock: lock)
                    .transition(.opacity)
                    .zIndex(1)
            }

            if Onboarding.shared.isPresented {
                OnboardingView()
                    .zIndex(2)
                    // Compare e sparisce con il cerchio dei colori (`ThemeReveal`).
                    .transition(.identity)
            }
        }
        .animation(Motion.effects, value: model.phase)
        // Note di rilascio dopo un aggiornamento e, nella build GitHub, la versione nuova (`UpdateChecker`).
        .sheet(item: Bindable(UpdateChecker.shared).sheet) { sheet in
            ReleaseSheet(sheet: sheet)
                .environment(model)
                .appTheme()
        }
        // Dopo l'accesso con l'account BCW: abbinare anche gli account del dispositivo?
        .m3Dialog(linkOfferTitle,
                  isPresented: Binding(get: { !model.localAccountsToLink.isEmpty },
                                       set: { if !$0 { model.localAccountsToLink = [] } }),
                  message: linkOfferMessage) {
            let accounts = model.localAccountsToLink
            return [DialogAction.cancel("Non ora"), DialogAction(title: "Abbina", style: .strong) {
                Task { await model.linkLocalAccounts(accounts) }
            }]
        }
        // BCW Companion chiede gli account di questo iPhone ("Accedi con l'iPhone"). Non sopra l'avvio,
        // l'introduzione e il blocco con Face ID: gli account partono solo con l'app sbloccata.
        .m3Dialog("Accedere su Apple Watch?",
                  isPresented: Binding(get: { CompanionLink.shared.pendingAccountRequest && canAnswerCompanion },
                                       set: { if !$0 { CompanionLink.shared.pendingAccountRequest = false } }),
                  message: companionRequestMessage) {
            [DialogAction.cancel("Non inviare") { CompanionLink.shared.declineAccounts() },
             DialogAction(title: "Invia", style: .strong) { CompanionLink.shared.sendAccounts() }]
        }
        .m3Dialog("Alcuni account non sono stati abbinati",
                  isPresented: Binding(get: { model.linkFailureMessage != nil },
                                       set: { if !$0 { model.linkFailureMessage = nil } }),
                  message: model.linkFailureMessage) {
            [.cancel("OK")]
        }
        // Accesso con SPID o CIE scaduto, da rifare (dall'avviso di Dashboard e Voti).
        .identityLogin(isPresented: Bindable(IdentityLoginPresenter.shared).isPresented, explains: false) { signIn in
            Task { await model.enter(signIn) }
        }
        // BCW+ (build dell'App Store): dal banner delle Impostazioni, dalla scheda Orario, dall'introduzione
        // e dai widget bloccati. Sopra l'introduzione, che è una sovrapposizione e non un foglio.
        .sheet(isPresented: Bindable(PlusStore.shared).isPaywallPresented) {
            PlusPaywallView()
                .environment(model)
                .appTheme()
        }
        .appTheme()
        .modifier(AppIconStatusReporter())
        .modifier(LiveActivityFailureReporter())
        // Acquisto promosso sull'App Store, grazie dopo un codice: non sopra avvio, introduzione e blocco.
        .modifier(PlusRequestPresenter(isBlocked: model.phase == .launching || (lock.isLocked && model.phase == .signedIn)
                                           || model.isChangingSession,
                                       isOnboarding: Onboarding.shared.isPresented))
        .overlayHost()
        // Classe della finestra (iPad largo o layout dell'iPhone), anche per menu e dialoghi.
        .modifier(WindowLayoutReader())
        #if DEBUG
        .modifier(FakeWindow())
        .filePreview($debugPreview)
        #endif
        #if DEBUG
        .fullScreenCover(isPresented: Binding(get: { showsWidgetGallery && model.phase == .signedIn },
                                              set: { showsWidgetGallery = $0 })) {
            WidgetGalleryView()
                .environment(model)
                .appTheme()
        }
        #endif
        .task {
            // La finestra ora esiste: prende il colore d'accento del tema per i componenti di UIKit.
            Theme.applyTint()
            #if DEBUG
            DebugOrientation.applyIfRequested()
            DebugScript.shared.start()
            #endif
            model.bootstrap()
            // BCW Companion su Apple Watch: impostazioni, orario e "Accedi con l'iPhone".
            CompanionLink.shared.start(model: model)
            #if DEBUG
            // Per le prove: `-BCWPaywall YES` apre la schermata di BCW+ (build dell'App Store).
            if UserDefaults.standard.bool(forKey: "BCWPaywall") { PlusStore.shared.presentPaywall() }
            Task { await ModelProbe.runIfRequested(model.smart) }
            // `-BCWOpenFile /percorso/Orario.timetable` fa come "Apri con BCW" da un'altra app; con un altro
            // file ne apre l'anteprima (`filePreview`).
            if let path = UserDefaults.standard.string(forKey: "BCWOpenFile") {
                try? await Task.sleep(for: .seconds(1))
                let file = URL(fileURLWithPath: path)
                if file.pathExtension.lowercased() == "timetable" { openFile(file) } else { debugPreview = file }
            }
            PlusPromoImage.generateIfRequested()
            StoreAssets.generateIfRequested()
            #endif
            UpdateChecker.shared.launch()
            AppIconController.shared.start()
            if model.preferences.useBiometrics && model.phase == .signedIn {
                lock.lock()
                await lock.unlock()
            }
            await presentReleaseSheetIfNeeded()
        }
        // BCW+ acquistata, ripristinata o rimborsata: le funzioni intelligenti si accendono o si spengono.
        .onChange(of: PlusStore.shared.isUnlocked) { model.plusChanged() }
        // Finita l'introduzione (mai la prima volta: `UpdateChecker` lo sa da sé) o sbloccata l'app.
        .onChange(of: Onboarding.shared.isPresented) { _, presented in
            if !presented { Task { await presentReleaseSheetIfNeeded() } }
        }
        .onChange(of: lock.isLocked) { _, locked in
            if !locked { Task { await presentReleaseSheetIfNeeded() } }
        }
        // Collegamenti `bcw://` dei widget (scheda e giorno) e file `.timetable` aperti da un'altra app.
        .onOpenURL { url in
            // Il ritorno dall'app CieID (accesso con SPID o CIE) usa lo stesso schema.
            if url.isFileURL { openFile(url) } else if !IdentityLoginFlow.handle(url) { model.open(url) }
        }
        .onChange(of: model.phase) { _, phase in
            if phase != .launching, let url = pendingFileURL {
                pendingFileURL = nil
                openFile(url)
            }
        }
        .sheet(item: $openedTimetable) { request in
            ClassTimetableImportSheet(request: request)
                .environment(model)
                .appTheme()
        }
        .m3Dialog("Importazione non riuscita", isPresented: Binding(get: { openedFileError != nil },
                                                                    set: { if !$0 { openedFileError = nil } }),
                  message: openedFileError) {
            [.cancel("OK")]
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                NewsNotifications.scheduleBackgroundRefresh(model: model)
                model.widgets.flush()
                CompanionLink.shared.publishNow()
                finishRefreshInBackground()
                model.smart.enteredBackground()
            }
            if phase == .active {
                AppIconController.shared.sceneBecameActive()
                Task { await presentReleaseSheetIfNeeded() }
                CompanionLink.shared.schedulePublish()
                // Un'attività in diretta che iOS non disegna più si riprende solo rifacendola.
                model.liveActivities.sceneBecameActive()
                model.smart.becameActive()
            }
            if model.isCloud {
                // Tornando nell'app arrivano le modifiche degli altri dispositivi; uscendo partono
                // subito quelle in attesa.
                if phase == .active { Task { await model.refreshCloud() } }
                if phase == .background { flushCloudChanges() }
            }
            guard model.preferences.useBiometrics, model.phase == .signedIn else { return }
            if phase == .background { lock.lock() }
            if phase == .active, lock.isLocked { Task { await lock.unlock() } }
        }
    }
}

extension EnvironmentValues {
    /// Vero sotto il blocco con Face ID o con l'introduzione aperta: le schede non aprono fogli da sé.
    @Entry var appIsBlocked = false
}

extension RootView {
    private var linkOfferTitle: String {
        let accounts = model.localAccountsToLink
        if accounts.count == 1, let account = accounts.first { return "Abbinare \(account.name) al tuo account BCW?" }
        return "Abbinare \(accounts.count) account al tuo account BCW?"
    }

    private var linkOfferMessage: String {
        let accounts = model.localAccountsToLink
        let names = accounts.map(\.name).joined(separator: ", ")
        let intro = accounts.count == 1
            ? "Su questo dispositivo c'è un account Classeviva"
            : "Su questo dispositivo ci sono \(accounts.count) account Classeviva"
        return "\(intro) (\(names)). Abbinandoli li ritroverai con il tuo account BCW su ogni dispositivo, insieme al loro orario."
    }

    /// La richiesta degli account di BCW Companion si mostra solo con l'app pronta e sbloccata.
    private var canAnswerCompanion: Bool {
        model.phase != .launching && !Onboarding.shared.isPresented && !(lock.isLocked && model.phase == .signedIn)
    }

    private var companionRequestMessage: String {
        let what = model.isCloud ? "il tuo account BCW e gli account Classeviva" : "gli account Classeviva"
        return "BCW Companion chiede di accedere con \(what) di questo iPhone. Invia solo se l'Apple Watch è tuo."
    }

    /// Note di rilascio o versione nuova, con l'app in primo piano e pronta: non sopra l'introduzione, il
    /// blocco con Face ID o l'avvio.
    private func presentReleaseSheetIfNeeded() async {
        guard scenePhase == .active, model.phase != .launching, !Onboarding.shared.isPresented,
              !(lock.isLocked && model.phase == .signedIn) else { return }
        await UpdateChecker.shared.presentIfNeeded(updateAlerts: model.preferences.updateAlerts)
    }

    /// Un aggiornamento in corso quando l'app va in secondo piano finisce lo stesso (iOS concede circa
    /// 30 secondi): senza, l'app veniva sospesa a metà e le notifiche delle novità arrivavano solo alla
    /// riapertura.
    private func finishRefreshInBackground() {
        guard model.isRefreshing else { return }
        let activity = BackgroundActivity(name: "BCW-refresh")
        Task {
            await model.refreshAll()
            activity.end()
        }
    }

    /// Un orario di Class Timetable aperto da un'altra app (Condividi › BCW): si importa nell'account attivo,
    /// con l'anteprima. Serve un account (e, nella build dell'App Store, BCW+).
    private func openFile(_ url: URL) {
        guard url.pathExtension.lowercased() == "timetable" else { return }
        if model.phase == .launching {
            pendingFileURL = url
            return
        }
        guard model.phase == .signedIn, model.timetable.owner != nil else {
            openedFileError = "Accedi a un account per importare l'orario."
            return
        }
        guard PlusStore.shared.isUnlocked else {
            PlusStore.shared.presentPaywall()
            return
        }
        do {
            openedTimetable = try ClassTimetableImportRequest.read(url)
        } catch {
            openedFileError = error.localizedDescription
        }
    }

    /// Invia le modifiche in attesa per l'account BCW anche se l'app va in secondo piano.
    private func flushCloudChanges() {
        let task = UIApplication.shared.beginBackgroundTask(withName: "BCW-sync", expirationHandler: nil)
        Task {
            await model.cloudSync.flush()
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}

/// Tempo in più chiesto a iOS andando in secondo piano: finisce con `end()` o, allo scadere, da sé
/// (senza, iOS chiuderebbe l'app).
final class BackgroundActivity {
    private var id: UIBackgroundTaskIdentifier = .invalid

    init(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

extension View {
    /// Carattere, colore d'accento e sfondo dell'app (Google Sans Flex e i colori di Material 3).
    func appTheme() -> some View {
        font(.m3(16))
            .tint(Theme.primary)
            .foregroundStyle(Theme.ink)
    }
}
