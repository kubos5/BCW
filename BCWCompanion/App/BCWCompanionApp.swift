import SwiftUI
import UserNotifications
import WatchKit

/// BCW Companion: BCW su Apple Watch. È indipendente dall'iPhone (accede da sé a Classeviva e
/// all'account BCW, entra ed esce dagli account) e si sincronizza con lui quando lo raggiunge
/// (`CompanionLink`). Usa lo stesso modello dell'app per iPhone (`AppModel`).
@main
struct BCWCompanionApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        PlusStore.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(model)
                .task {
                    model.bootstrap()
                    CompanionLink.shared.start(model: model)
                    BackgroundRefresh.schedule(model: model)
                    #if DEBUG
                    // `-demoMode YES -BCWTimetableDemo YES`: l'orario della demo, come nell'app per iPhone.
                    await DebugTimetable.prepareIfRequested(model: model)
                    #endif
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                if model.phase == .signedIn, !model.isRefreshing,
                   Date().timeIntervalSince(model.lastUpdated ?? .distantPast) > 5 * 60 {
                    Task { await model.refreshAll() }
                }
                Task { await model.refreshCloud() }
                CompanionLink.shared.schedulePublish()
                // Notifiche accese dall'iPhone (Impostazioni › Companion): il permesso si chiede qui, con
                // l'app in primo piano (se l'utente ha già risposto non compare niente).
                if !model.preferences.newsNotifications.isEmpty {
                    Task { _ = await Reminders.requestAuthorization() }
                }
            case .background:
                model.widgets.flush()
                CompanionLink.shared.publishNow()
                Task { await model.cloudSync.flush() }
                BackgroundRefresh.schedule(model: model)
            default:
                break
            }
        }
        // Aggiornamento in background di watchOS: novità, notifiche e complicazioni.
        .backgroundTask(.appRefresh) { _ in
            await BackgroundRefresh.run(model: model)
        }
    }
}

/// Schermata principale: accesso, BCW+ (build dell'App Store) o le pagine dell'app.
struct WatchRootView: View {
    @Environment(AppModel.self) private var model
    @State private var page = WatchPage.now

    var body: some View {
        Group {
            if !PlusStore.shared.isUnlocked {
                PlusLockedView()
            } else {
                switch model.phase {
                case .launching:
                    ProgressView()
                        .tint(Theme.primary)
                        .watchBackground()
                case .signedOut:
                    NavigationStack { WatchLoginView() }
                case .signedIn:
                    if model.isCloud && model.accounts.isEmpty && !model.isDemo {
                        // Account BCW senza account Classeviva abbinati: si abbina il primo.
                        NavigationStack { ClassevivaLoginForm(mode: .linkFirst) }
                    } else {
                        WatchMainView(page: $page)
                            .opacity(model.isChangingSession ? 0 : 1)
                    }
                }
            }
        }
        .tint(Theme.primary)
        #if DEBUG
        .modifier(WatchLaunchScroll())
        #endif
        // Qui e non in `WatchMainView`: toccando una complicazione con l'app chiusa il collegamento può
        // arrivare durante l'avvio, prima che ci siano le pagine.
        .onOpenURL { url in
            guard let link = DeepLink(url: url) else { return }
            switch link {
            case .timetable, .timetableEvent: show(.now)
            case .grades: show(.grades)
            case .dashboard: show(.agenda)
            case .app, .plus, .model: break
            }
        }
        .onChange(of: model.phase) { _, phase in
            if phase == .signedOut { page = .now }
        }
    }

    /// Apre una pagina da un collegamento. All'avvio la `TabView` è appena comparsa e, subito dopo, riscrive
    /// la sua pagina iniziale (misurato: 10 ms dopo): se succede, la pagina chiesta si rimette.
    private func show(_ target: WatchPage) {
        page = target
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            if page != target { page = target }
        }
    }
}

/// Le pagine dell'app in una `TabView` verticale: Adesso, Orario, Compiti e verifiche, Voti, Altro.
struct WatchMainView: View {
    @Environment(AppModel.self) private var model
    @Binding var page: WatchPage

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                NowPage().tag(WatchPage.now)
                TimetablePage().tag(WatchPage.timetable)
                AgendaPage().tag(WatchPage.agenda)
                GradesPage().tag(WatchPage.grades)
                MorePage().tag(WatchPage.more)
            }
            .tabViewStyle(.verticalPage)
            #if DEBUG
            .modifier(WatchLaunchPage(page: $page))
            #endif
        }
    }
}

#if DEBUG
/// Per gli screenshot: `-BCWScroll 0.4` apre le pagine già scorse (0 in cima, 1 in fondo).
private struct WatchLaunchScroll: ViewModifier {
    func body(content: Content) -> some View {
        let position = UserDefaults.standard.double(forKey: "BCWScroll")
        content.defaultScrollAnchor(position > 0 ? UnitPoint(x: 0.5, y: position) : nil)
    }
}

/// Per gli screenshot: `-BCWPage timetable|agenda|grades|more` sceglie la pagina all'avvio, `-BCWOpenPage
/// account|note|assenze|calendario|impostazioni|debug|accesso|classeviva|accountbcw|lezione|materia|voto|
/// compito|nota` ne apre una sopra. `-BCWFakeCloudUser nome` mostra un account BCW finto in Altro e Account.
private struct WatchLaunchPage: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var page: WatchPage
    @State private var opened: String?
    /// La `task` riparte tornando indietro: senza, la pagina si riaprirebbe ogni volta.
    @State private var didOpen = false

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $opened) { name in
                switch name {
                case "account": WatchAccountsView()
                case "note": NotesView()
                case "assenze": AbsencesView()
                case "calendario": SchoolYearView()
                case "impostazioni": WatchSettingsView()
                case "accesso": WatchLoginView()
                case "classeviva": ClassevivaLoginForm(mode: .add)
                case "accountbcw": CloudLoginForm()
                case "lezione":
                    if let entry = model.timetable.timetable.entries.first(where: { !$0.isBreak }) {
                        WatchEntryDetail(entry: entry, day: BCWShared.calendar.startOfDay(for: .now))
                    }
                case "materia":
                    if let subject = model.gradeBook.subjects().last { SubjectGradesView(subject: subject, period: nil) }
                case "voto": if let grade = model.grades.first { GradeDetail(grade: grade) }
                case "compito": if let event = model.agenda.first { AgendaEventDetail(event: event) }
                case "nota": if let note = model.notes.first { NoteDetail(note: note) }
                #if !APPSTORE
                case "debug": WatchDebugView()
                #endif
                default: EmptyView()
                }
            }
            .task {
                guard !didOpen else { return }
                didOpen = true
                let defaults = UserDefaults.standard
                try? await Task.sleep(for: .milliseconds(600))
                switch defaults.string(forKey: "BCWPage") {
                case "timetable": page = .timetable
                case "agenda": page = .agenda
                case "grades": page = .grades
                case "more": page = .more
                default: break
                }
                guard let name = defaults.string(forKey: "BCWOpenPage") else { return }
                // I dettagli mostrano il primo voto, compito o nota: servono i dati.
                while !Task.isCancelled, model.isDemo, model.lastUpdated == nil { try? await Task.sleep(for: .milliseconds(100)) }
                opened = name
            }
    }
}
#endif

enum WatchPage: Hashable {
    case now, timetable, agenda, grades, more
}

/// Build dell'App Store senza BCW+: BCW Companion è un'esclusiva di BCW+.
struct PlusLockedView: View {
    @State private var store = PlusStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ShapeIcon(icon: "watch", shape: .sunny, fill: Theme.primaryContainer, ink: Theme.onPrimaryContainer, size: 52)
                    Text("BCW Companion richiede BCW+")
                        .font(.watchTitle(17))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, WatchMetrics.inset)
                    Text("Sblocca BCW+ con un acquisto unico: orario, widget, attività in diretta e BCW per Apple Watch, anche su iPhone.")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, WatchMetrics.inset)
                    Button {
                        Task { await store.purchase() }
                    } label: {
                        if store.isWorking { ProgressView() } else { Text("Sblocca · \(store.price)") }
                    }
                    .buttonStyle(.watchFilled)
                    Button("Ripristina acquisti") {
                        Task { await store.restore() }
                    }
                    .buttonStyle(.watchTonal)
                    if let message = store.message {
                        Text(message)
                            .font(.m3(11))
                            .foregroundStyle(Theme.secondaryInk)
                            .multilineTextAlignment(.center)
                    }
                    #if !APPSTORE
                    // Menu di debug: qui il resto dell'app non si raggiunge.
                    if DebugOverrides.shared.simulatesAppStore {
                        Button("Togli la prova") { DebugOverrides.shared.plus = .automatic }
                            .buttonStyle(.watchRow)
                            .font(.m3(13, weight: 600))
                            .foregroundStyle(Theme.primary)
                    }
                    #endif
                }
                .padding(.horizontal, 2)
            }
            .watchBackground()
        }
    }
}
