#if !APPSTORE
import SwiftUI
import UserNotifications
import WidgetKit

/// Impostazioni › Debug, solo nella build GitHub (richiesta dell'utente, 4.1): prove dell'interfaccia (BCW+
/// come nell'App Store, ora simulata, rete lenta o assente, classe della finestra, animazioni lente),
/// schermate da aprire (introduzione da un passaggio, BCW+, note di rilascio, avvisi), widget (galleria
/// nell'app, lezione in corso, ricarica), attività in diretta (prova con un orario finto, chiusura),
/// notifiche (di prova, novità di nuovo nuove, aggiornamento in background), domande al modello
/// (`ModelDebugSection`), BCW Companion (`CompanionDebugSection`) e diagnostica da copiare.
/// Le prove sono in `DebugOverrides`; nella build dell'App Store questo file non viene compilato.
struct DebugMenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    @Bindable private var overrides = DebugOverrides.shared

    @State private var onboardingStep = 1
    @State private var gallery: GalleryKind?
    @State private var demoUnit = 60
    @State private var demoStart = DemoStart.soon
    @State private var notificationKind: NewsKind? = .grades
    @State private var activities: [String] = []
    @State private var permission = "…"
    @State private var pendingReminders: Int?
    @State private var installedWidgets: Int?
    @State private var working: String?

    private enum GalleryKind: String, Identifiable {
        case widgets, live
        var id: String { rawValue }
    }

    /// Come parte la prova dell'attività in diretta (`LiveActivityManager.startDemo`).
    private enum DemoStart: Hashable {
        case soon, running, last, scheduled
    }

    var body: some View {
        if overrides.isActive {
            ListGroup(footer: "Alcune prove sono attive: l'app non si comporta come al solito.") {
                ButtonRow("Togli tutte le prove", icon: "x") {
                    let parent = overrides.demoParent
                    withAnimation(Motion.spatial) { overrides.reset() }
                    if parent { model.restartDemo() }
                }
            }
        }
        plusSection
        screensSection
        interfaceSection
        networkSection
        demoSection
        widgetsSection
        liveActivitySection
        notificationsSection
        ModelDebugSection()
        if SettingsPane.showsCompanion { CompanionDebugSection() }
        diagnosticsSection
            .task { await refreshStatus() }
            .fullScreenCover(item: $gallery) { kind in
                WidgetGalleryView(liveOnly: kind == .live)
                    .environment(model)
                    .appTheme()
            }
    }

    // MARK: BCW+

    private var plusSection: some View {
        ListGroup("BCW+", footer: "Come la build dell'App Store: senza BCW+ orario, funzioni intelligenti, widget e attività in diretta sono bloccati, con BCW+ ci sono l'emblema in Tu e il grazie. L'acquisto è finto e riesce subito. La scelta resta anche riaprendo BCW.") {
            SelectRow("Build", icon: "workspacePremium", selection: $overrides.plus,
                      options: DebugOverrides.PlusState.allCases.map { ($0, $0.title, nil) })
            ButtonRow("Schermata di BCW+", icon: "sparkles") {
                PlusStore.shared.debugPresentPaywall(thanks: false)
            }
            ButtonRow("Grazie dopo l'acquisto", icon: "favorite") {
                PlusStore.shared.debugPresentPaywall(thanks: true)
            }
            ButtonRow("Acquisto promosso dall'App Store", icon: "download") {
                Task { await PlusStore.shared.debugPromotedPurchase() }
            }
        }
    }

    // MARK: Schermate

    private static let onboardingSteps: [(Int, String)] = [
        (0, "Benvenuto"), (1, "Colori"), (2, "Interfaccia"), (3, "Dashboard"), (4, "Funzioni"),
        (5, "Notifiche"), (6, "Funzioni intelligenti"), (7, "Modello"), (8, "Classeviva"), (9, "Account BCW"), (10, "Orario"), (11, "Fine"),
    ]

    private var screensSection: some View {
        ListGroup("Schermate", footer: "L'introduzione si chiude con \"Salta\" senza cambiare nulla. L'errore compare in cima a Dashboard e Voti fino al prossimo aggiornamento.") {
            SelectRow("Introduzione da", icon: "school", selection: $onboardingStep,
                      options: Self.onboardingSteps.map { ($0.0, $0.1, nil) })
            ButtonRow("Apri l'introduzione", icon: "presentation") {
                Onboarding.shared.present(fromStep: onboardingStep)
            }
            ButtonRow("Note di rilascio", icon: "newReleases", subtitle: working == "notes" ? "Caricamento…" : nil) {
                presentRelease(update: false)
            }
            ButtonRow("Avviso di versione nuova", icon: "systemUpdate", subtitle: working == "update" ? "Caricamento…" : nil) {
                presentRelease(update: true)
            }
            ButtonRow("Errore in cima alla pagina", icon: "alertTriangle") {
                model.lastError = "Errore di prova dal menu di debug."
                host?.showToast("Errore mostrato in Dashboard e Voti", icon: "alertTriangle")
            }
            ButtonRow("Attività in diretta chiusa da iOS", icon: "octagonAlert") {
                model.liveActivities.failure = "iOS ha chiuso l'attività in diretta appena avviata. Riprova più tardi."
            }
        }
    }

    private func presentRelease(update: Bool) {
        working = update ? "update" : "notes"
        Task {
            let shown = await UpdateChecker.shared.debugPresent(update: update)
            working = nil
            if !shown { host?.showToast("GitHub non risponde", icon: "wifiOff") }
        }
    }

    // MARK: Interfaccia

    private var interfaceSection: some View {
        ListGroup("Interfaccia", footer: "L'ora simulata vale per l'orario (evento in corso, card \"Adesso\") e per la galleria dei widget, non per i widget veri. Queste prove valgono finché BCW resta aperta.") {
            ToggleRow("Ora simulata", subtitle: overrides.nowMinute.map { "L'orario fa come se fossero le \(TimeOfDay.string($0))" }
                      ?? "Ora vera nell'orario", icon: "schedule",
                      isOn: Binding(get: { overrides.nowMinute != nil }, set: { on in
                          withAnimation(Motion.spatial) {
                              overrides.nowMinute = on ? TimeOfDay.minutes(of: Date()) : nil
                          }
                      }))
            if let minute = overrides.nowMinute {
                ListRow("Ora") {
                    FormIcon("clock")
                } trailing: {
                    TimeField(minutes: Binding(get: { minute }, set: { overrides.nowMinute = $0 }))
                }
            }
            ToggleRow("Animazioni lente", subtitle: "Cinque volte più lente, anche quelle di sistema", icon: "motion",
                      isOn: $overrides.slowAnimations)
            if WindowClass.isPad {
                SelectRow("Finestra", subtitle: "Layout dell'iPad", icon: "sidebar", selection: $overrides.windowClass,
                          options: DebugOverrides.WindowOverride.allCases.map { ($0, $0.title, nil) })
            }
        }
    }

    // MARK: Rete e dati

    private var networkSection: some View {
        ListGroup("Rete e dati", footer: "La rete simulata vale per le richieste a Classeviva, anche nella demo: lenta per vedere i caricamenti, assente per i dati salvati e gli errori.") {
            SelectRow("Rete", icon: "wifiOff", selection: $overrides.network,
                      options: DebugOverrides.Network.allCases.map { ($0, $0.title, nil) })
            ButtonRow("Aggiorna tutto", icon: "refresh") {
                Task { await model.refreshAll() }
            }
            ButtonRow("Svuota la cache e aggiorna", icon: "trash") {
                model.client?.cache.clear()
                Task { await model.refreshAll() }
                host?.showToast("Cache svuotata", icon: "trash")
            }
            ValueRow("Compiti da", value: homeworkRoute, icon: "listUnchecked")
        }
    }

    private var homeworkRoute: String {
        switch model.client?.homeworkRouteName {
        case "app": "API dell'app"
        case "siteToken": "Sito con il token"
        case "siteSession": "Sito con la sessione"
        default: model.isDemo ? "Demo" : "Nessuna risposta"
        }
    }

    // MARK: Demo

    /// La demo come account genitore (4.1.2, richiesta dell'utente, come Android): nelle Assenze compaiono
    /// le giustificazioni online di assenze, ritardi e uscite.
    private var demoSection: some View {
        ListGroup("Demo", footer: "Con l'account genitore la demo ha la tessera di un genitore e nelle Assenze si possono giustificare assenze, ritardi e uscite. Cambiandolo la demo si riapre. Le giustificazioni restano nella demo: non arriva niente a Classeviva.") {
            ToggleRow("Demo come account genitore",
                      subtitle: overrides.demoParent ? "Account genitore" : "Account studente", icon: "users",
                      isOn: Binding(get: { overrides.demoParent }, set: { on in
                          overrides.demoParent = on
                          model.restartDemo()
                      }))
            if !model.isDemo {
                ButtonRow("Apri la demo", icon: "school") {
                    model.startDemo()
                }
            }
        }
    }

    // MARK: Widget

    private var widgetsSection: some View {
        ListGroup("Widget", footer: "La galleria mostra i widget veri alle misure dell'iPhone, chiari o scuri, colorati o nella schermata di blocco, con i dati dell'app, d'esempio o vuoti.") {
            ButtonRow("Galleria dei widget", icon: "widgets", subtitle: "Tutti i widget dentro l'app") {
                gallery = .widgets
            }
            ToggleRow("Lezione in corso nei widget", subtitle: "La prima lezione di oggi è iniziata da 20 minuti",
                      icon: "timer", isOn: $overrides.widgetNowLesson)
            ButtonRow("Ricarica i widget", icon: "refresh") {
                model.widgets.export()
                WidgetCenter.shared.reloadAllTimelines()
                host?.showToast("Widget ricaricati", icon: "widgets")
                Task { await refreshStatus() }
            }
            ValueRow("Widget aggiunti", value: installedWidgets.map(String.init) ?? "…", icon: "dashboard")
            ValueRow("Istantanea", value: model.widgets.current.map { snapshotDescription($0) } ?? "Nessuna", icon: "history")
            ValueRow("App Group", value: AppGroup.isAvailable ? AppGroup.identifier : "Nessuno", icon: "folder", monospaced: true)
        }
    }

    private func snapshotDescription(_ snapshot: WidgetSnapshot) -> String {
        let time = snapshot.generatedAt.formatted(date: .omitted, time: .standard)
        if snapshot.isLocked { return "\(time) · bloccata" }
        return snapshot.signedIn ? time : "\(time) · senza account"
    }

    // MARK: Attività in diretta

    private var liveActivitySection: some View {
        let live = model.liveActivities
        return ListGroup("Attività in diretta", footer: "La prova usa un orario finto attorno a adesso, anche senza account né lezioni, e resta finché non finisce, anche riaprendo BCW. Con la scheda Orario nascosta o BCW+ bloccata non parte.") {
            ValueRow("Permesse da iOS", value: live.areActivitiesEnabled ? "Sì" : "No", icon: "lockClock")
            if activities.isEmpty {
                ValueRow("Attività", value: "Nessuna", icon: "timeline")
            } else {
                ForEach(activities, id: \.self) { description in
                    ValueRow("Attività", value: description, icon: "timeline")
                }
            }
            StepperRow(title: "Durata delle fasi", icon: "timer", value: $demoUnit, range: 30...600, step: 30) { "\($0) s" }
            SelectRow("Inizio", icon: "schedule", selection: $demoStart, options: [
                (DemoStart.soon, "Tra una fase", nil), (.running, "Lezione in corso", nil),
                (.last, "Ultima lezione", nil), (.scheduled, "Programmata tra 30 s", nil),
            ])
            if live.isDemoRunning {
                ButtonRow("Ferma la prova", icon: "x") {
                    live.stopDemo()
                    refreshActivities()
                }
            } else {
                ButtonRow("Avvia la prova", icon: "add") {
                    switch demoStart {
                    case .soon: live.startDemo(unit: demoUnit)
                    case .running: live.startDemo(unit: demoUnit, lessonLeft: demoUnit)
                    case .last: live.startDemo(unit: demoUnit, lastLeft: demoUnit)
                    case .scheduled: live.startDemo(unit: demoUnit, delay: 30)
                    }
                    refreshActivities()
                }
            }
            ButtonRow("Tutte le fasi", icon: "viewAgenda", subtitle: "Schermata di blocco e Dynamic Island") {
                gallery = .live
            }
            ButtonRow("Chiudi tutte le attività", icon: "trash", destructive: true) {
                Task {
                    await live.endAllActivities()
                    refreshActivities()
                    host?.showToast("Attività chiuse: oggi non ripartono da sole", icon: "checkCircle")
                }
            }
        }
    }

    private func refreshActivities() {
        activities = model.liveActivities.activityDescriptions
        // ActivityKit risponde con un po' di ritardo alle richieste appena fatte.
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            activities = model.liveActivities.activityDescriptions
        }
    }

    // MARK: Notifiche

    private var notificationsSection: some View {
        ListGroup("Notifiche", footer: "Le notifiche di prova arrivano anche con BCW aperta. \"Rendi nuove le ultime novità\" dimentica l'ultimo elemento visto di ogni tipo: al prossimo aggiornamento torna come novità (non nella demo).") {
            ValueRow("Permesso", value: permission, icon: "bellActive")
            ValueRow("Promemoria in programma", value: pendingReminders.map(String.init) ?? "…", icon: "calendarClock")
            SelectRow("Notifica di prova", icon: "bell", selection: $notificationKind, options: notificationOptions)
            ButtonRow("Invia tra 5 secondi", icon: "send") {
                Task {
                    let sent = await NewsNotifications.sendTest(notificationKind,
                                                               hidingDetails: model.preferences.notificationsHideDetails)
                    host?.showToast(sent ? "La notifica arriva tra 5 secondi" : "Le notifiche di BCW sono spente",
                                    icon: sent ? "bellActive" : "alertTriangle")
                }
            }
            ButtonRow("Rendi nuove le ultime novità", icon: "history") {
                let count = NewsNotifications.forgetLatest(model: model)
                guard count > 0 else {
                    host?.showToast("Niente da rendere nuovo (serve un account vero)", icon: "info")
                    return
                }
                host?.showToast("Aggiornamento in corso: arrivano le notifiche dei tipi attivi", inProgress: true)
                Task { await model.refreshAll() }
            }
            ButtonRow("Ripianifica i promemoria", icon: "repeat") {
                Task {
                    await model.rescheduleReminders()
                    await refreshStatus()
                    host?.showToast("Promemoria ripianificati", icon: "calendarClock")
                }
            }
            ButtonRow("Aggiornamento in background", icon: "update", subtitle: working == "background" ? "In corso…" : "Come lo esegue iOS: novità, widget e attività") {
                working = "background"
                Task {
                    await BackgroundRefresh.run(model: model)
                    working = nil
                    await refreshStatus()
                    host?.showToast("Aggiornamento in background eseguito", icon: "checkCircle")
                }
            }
        }
    }

    private var notificationOptions: [(value: NewsKind?, title: String, icon: String?)] {
        NewsKind.allCases.map { (value: Optional($0), title: $0.title, icon: Optional($0.icon)) }
            + [(value: nil, title: "Promemoria", icon: "bell")]
    }

    // MARK: Diagnostica

    private var diagnosticsSection: some View {
        ListGroup("Diagnostica", footer: "La diagnostica copiata non contiene nomi, credenziali né dati di Classeviva: si può incollare in una segnalazione su GitHub.") {
            ValueRow("Versione", value: "\(AppVersion.installed) (\(Self.buildNumber))", icon: "info", monospaced: true)
            ValueRow("Build compilata", value: BuildVariant.compiled.title, icon: "github")
            ValueRow("Sistema", value: "iOS \(UIDevice.current.systemVersion) · \(Self.deviceModel)", icon: "ios", monospaced: true)
            ValueRow("Accesso", value: accountKind, icon: "userCircle")
            ButtonRow("Copia la diagnostica", icon: "copy") {
                Task {
                    Platform.copy(await diagnostics())
                    host?.showToast("Diagnostica copiata", icon: "copy")
                }
            }
            ButtonRow("Ricontrolla gli aggiornamenti", icon: "systemUpdate",
                      subtitle: "Dimentica \"Più tardi\": all'apertura si controlla di nuovo") {
                UpdateChecker.shared.debugResetChecks()
                host?.showToast("Al prossimo avvio BCW controlla le versioni nuove", icon: "systemUpdate")
            }
        }
    }

    private var accountKind: String {
        if model.isDemo { return "Demo" }
        if model.isCloud { return "Account BCW · \(model.accounts.count) Classeviva" }
        return model.accounts.isEmpty ? "Nessuno" : "Classeviva · \(model.accounts.count)"
    }

    private static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    /// Identificativo del modello (es. `iPhone16,1`; sul simulatore quello simulato).
    private static var deviceModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated + " (sim)" }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Testo per le segnalazioni: versioni, build, stato di widget, attività e notifiche, impostazioni che
    /// cambiano l'aspetto. Niente nomi, credenziali o dati del registro.
    private func diagnostics() async -> String {
        let notifications = await UNUserNotificationCenter.current().notificationSettings()
        let theme = ThemeStore.shared
        let live = model.liveActivities
        let lines = [
            "BCW \(AppVersion.installed) (\(Self.buildNumber)), build \(BuildVariant.compiled.title)"
                + (overrides.simulatesAppStore ? ", simulata: \(overrides.plus.title)" : ""),
            "iOS \(UIDevice.current.systemVersion), \(Self.deviceModel), \(WindowClass.isPad ? "iPad" : "iPhone")",
            "Accesso: \(accountKind)",
            "Compiti da: \(homeworkRoute)",
            "Aspetto: \(theme.liquidGlass ? "Liquid Glass" : "Material 3"), scheda Orario \(model.preferences.showsTimetableTab ? "sì" : "no")",
            "Widget: App Group \(AppGroup.isAvailable ? AppGroup.identifier : "nessuno"), condiviso \(AppGroup.sharesWithWidgets ? "sì" : "no"), aggiunti \(installedWidgets.map(String.init) ?? "?")",
            "Attività in diretta: permesse \(live.areActivitiesEnabled ? "sì" : "no"), automatiche \(model.preferences.liveActivities ? "sì" : "no"), \(live.activityDescriptions.count) attive o in attesa",
            "Notifiche: permesso \(Self.describe(notifications.authorizationStatus)), novità \(model.preferences.newsNotifications.count) tipi, aggiornamento in background \(BackgroundRefresh.isUnavailable ? "spento" : "disponibile")",
        ]
        return lines.joined(separator: "\n")
    }

    private static func describe(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized: "concesso"
        case .denied: "negato"
        case .notDetermined: "non chiesto"
        case .provisional: "provvisorio"
        case .ephemeral: "temporaneo"
        @unknown default: "?"
        }
    }

    /// Permesso delle notifiche, promemoria in programma, widget aggiunti e attività.
    private func refreshStatus() async {
        let center = UNUserNotificationCenter.current()
        let status = Self.describe(await center.notificationSettings().authorizationStatus)
        permission = status.prefix(1).uppercased() + status.dropFirst()
        pendingReminders = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("bcw.agenda.") }.count
        installedWidgets = (try? await WidgetCenter.shared.currentConfigurations())?.count
        activities = model.liveActivities.activityDescriptions
    }
}
#endif
