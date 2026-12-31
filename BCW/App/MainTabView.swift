import SwiftUI

/// Schede dell'app su iPhone e iPad. Con Liquid Glass è la `TabView` di sistema (con la scheda
/// Cerca); altrimenti una barra di navigazione flottante di Material 3 Expressive con quattro
/// destinazioni (`M3NavigationBar`) e la ricerca nella barra in cima alla Dashboard.
///
/// Sull'iPad con la finestra larga (`WindowClass.regular`) le sezioni di Tu sono destinazioni a
/// sé: senza Liquid Glass nella barra di navigazione laterale (`NavigationRail`), con la barra
/// superiore della ricerca e la pagina in un pannello (`WideShell.swift`); con Liquid Glass nella
/// barra laterale di sistema (`.sidebarAdaptable`).
/// La `TabView` è una sola e sta sempre nella stessa posizione: barra superiore e barra laterale
/// sono elementi facoltativi accanto a lei, così ruotando, ridimensionando la finestra o
/// cambiando Liquid Glass pile di navigazione, giorni scelti e pagine aperte restano.
struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.windowClass) private var windowClass
    @Environment(\.railExpands) private var railExpands
    @Environment(\.phoneLandscape) private var phoneLandscape
    /// iPhone in orizzontale: la Dynamic Island è a sinistra (`IslandSideReader`).
    @State private var islandOnLeading = true
    @State private var selection: AppTab = MainTabView.initialTab
    /// Ultima scheda prima della ricerca (iPad largo senza Liquid Glass): la X della ricerca ci torna.
    @State private var lastSelection: AppTab = .dashboard
    @State private var searchQuery = MainTabView.initialQuery
    @FocusState private var searchFocused: Bool
    /// Incrementato toccando di nuovo la scheda già aperta.
    @State private var reselections: [AppTab: Int] = [:]
    @State private var switchingAccount = false
    /// Una pagina può nascondere la barra delle schede (es. la modifica dell'orario).
    @State private var chrome = TabChrome()
    @State private var navigation = AppNavigation()
    /// Barra di navigazione ridotta dall'utente (solo dove può restare espansa, da 1100 punti).
    @AppStorage("railCollapsed") private var railCollapsed = false
    /// Barra di navigazione espansa aperta sopra il pannello (finestre sotto i 1100 punti).
    @State private var railOverlayOpen = false
    #if DEBUG
    @State private var consumedDebugSection = false
    #endif
    /// Zone non sicure attorno alla `TabView` (barra di stato, indicatore della Home): sull'iPad il
    /// ritaglio senza pannello le copre esattamente (`PanelShape`). Cambiano di rado.
    @State private var unsafeArea = EdgeInsets()
    /// Barra laterale di sistema aperta (iPad con Liquid Glass): Tu esce dall'elenco, perché lì c'è
    /// l'account in cima (`SidebarAccountHeader`), e resta nella barra delle schede in alto.
    @State private var sidebarShown = false

    enum AppTab: Hashable {
        case dashboard, timetable, grades, you, search
        /// Sezione di Tu come destinazione a sé (solo sull'iPad).
        case section(AppSection)

        /// Le quattro destinazioni principali (tre con la scheda Orario nascosta, Impostazioni › Orario).
        static func mainTabs(timetable: Bool) -> [AppTab] {
            timetable ? [.dashboard, .timetable, .grades, .you] : [.dashboard, .grades, .you]
        }

        /// Schede della barra di sistema, nell'ordine (per le icone piene e la pressione su Tu).
        static func barTabs(timetable: Bool) -> [AppTab] {
            mainTabs(timetable: timetable) + [.search]
        }

        var title: String {
            switch self {
            case .dashboard: "Dashboard"
            case .timetable: "Orario"
            case .grades: "Voti"
            case .you: "Tu"
            case .search: "Cerca"
            case let .section(section): section.title
            }
        }

        /// Etichetta della barra di navigazione ridotta.
        var shortTitle: String {
            if case let .section(section) = self { return section.shortTitle }
            return title
        }

        var icon: String {
            switch self {
            case .dashboard: "dashboard"
            case .timetable: "timetable"
            case .grades: "grades"
            case .you: "you"
            case .search: "search"
            case let .section(section): section.icon
            }
        }

        var selectedIcon: String {
            switch self {
            case .dashboard: "dashboardFill"
            case .timetable: "timetableFill"
            case .grades: "gradesFill"
            case .you: "youFill"
            case .search: "search"
            case let .section(section): section.icon
            }
        }
    }

    private static var initialTab: AppTab {
        #if DEBUG
        // Per le prove di sviluppo: `-BCWTab timetable` apre l'Orario (anche grades, you, search).
        switch UserDefaults.standard.string(forKey: "BCWTab") {
        case "timetable": return .timetable
        case "grades": return .grades
        case "you": return .you
        case "search": return .search
        default: break
        }
        #endif
        return .dashboard
    }

    /// Per le prove di sviluppo: `-BCWSearchQuery testo` apre la ricerca con quel testo (con `-BCWTab search`).
    private static var initialQuery: String {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "BCWSearchQuery") ?? ""
        #else
        return ""
        #endif
    }

    private var isRegular: Bool { windowClass == .regular }

    /// La barra di navigazione resta espansa accanto al pannello.
    private var railPinned: Bool { railExpands && !railCollapsed }

    var body: some View {
        let glass = ThemeStore.shared.liquidGlass
        let wide = isRegular && !glass
        let showsTimetable = model.preferences.showsTimetableTab
        shell
        .environment(\.tabChrome, chrome)
        .environment(\.appNavigation, navigation)
        .environment(\.pageGutter, isRegular ? 24 : 16)
        // La barra sta sopra le schede: lo spazio che occupa lo riserva ogni pagina (`pageChrome`),
        // perché né la `TabView` né le pile di navigazione passano il margine di un `safeAreaInset`.
        .overlay(alignment: .bottom) {
            // Sull'iPhone in orizzontale c'è la barra laterale (`PhoneLandscapeRail`).
            if !glass && !isRegular && !phoneLandscape && !chrome.hidesBar {
                M3NavigationBar(tabs: AppTab.mainTabs(timetable: showsTimetable), selection: selection,
                                badge: model.unreadNoticesCount) { tab in
                    tabSelection.wrappedValue = tab
                } longPress: { tab in
                    if tab == .you { switchingAccount = true }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .ignoresSafeArea(.keyboard)
            }
        }
        .animation(Motion.spatial, value: chrome.hidesBar)
        // Tenendo premuta la scheda Tu si cambia account al volo.
        .background {
            if glass && !isRegular {
                // Tu è la quarta scheda, la terza con l'Orario nascosto (le schede nascoste non sono
                // nella barra di sistema).
                TabBarItemLongPress(index: AppTab.barTabs(timetable: showsTimetable).firstIndex(of: .you) ?? 3) {
                    switchingAccount = true
                }
                TabBarSelectedImages(names: AppTab.barTabs(timetable: showsTimetable).map(\.selectedIcon))
            }
        }
        .sheet(isPresented: $switchingAccount) {
            AccountSwitcherSheet()
        }
        // Collegamenti dei widget: la scheda; il giorno lo sceglie la scheda stessa. Con la scheda
        // Orario nascosta l'orario di un giorno apre la Dashboard su quel giorno.
        .onChange(of: model.openedLink, initial: true) { _, link in
            switch link {
            case .dashboard: selection = .dashboard
            case let .timetable(day) where !showsTimetable:
                selection = .dashboard
                model.openedLink = .dashboard(day)
            case let .timetableEvent(day, _) where !showsTimetable:
                selection = .dashboard
                model.openedLink = .dashboard(day)
            // Il giorno (e il dettaglio dell'evento) li apre `TimetableView`.
            case .timetable, .timetableEvent:
                selection = .timetable
                // Senza BCW+ la scheda mostra l'invito all'acquisto: il giorno non serve (e non deve
                // restare in attesa fino all'acquisto).
                if !PlusStore.shared.isUnlocked { model.openedLink = nil }
            case .app: model.openedLink = nil
            case .grades:
                selection = .grades
                model.openedLink = nil
            case .plus:
                model.openedLink = nil
                PlusStore.shared.presentPaywall()
            // La pagina Modello, nella pila di Tu.
            case .model:
                model.openedLink = nil
                navigation.openModel = true
                if railOverlayOpen { setRailOverlay(false) }
                selection = .you
            case nil: break
            }
        }
        // Scheda Orario nascosta mentre è aperta: si torna alla Dashboard.
        .onChange(of: showsTimetable, initial: true) { _, shows in
            if !shows && selection == .timetable { selection = .dashboard }
        }
        // Senza Liquid Glass la scheda Cerca non è nella barra in basso: si torna alla Dashboard.
        .onChange(of: glass, initial: true) { old, glass in
            if old != glass && !glass && !isRegular && selection == .search { selection = .dashboard }
            railOverlayOpen = false
            // La barra laterale di sistema aperta con Liquid Glass resterebbe sopra il pannello.
            if WindowClass.isPad { applySidebarMode(glass: glass) }
        }
        .onChange(of: windowClass, initial: true) { old, new in
            windowClassChanged(from: old, to: new)
        }
        .onChange(of: selection) { old, new in
            // Scegliendo un'altra destinazione la ricerca generale si chiude.
            if old == .search && new != .search && wide {
                searchQuery = ""
                searchFocused = false
            }
        }
        .onChange(of: searchFocused) { _, focused in
            // Il campo della barra superiore apre la scheda Cerca.
            if focused && wide && selection != .search {
                lastSelection = selection
                selection = .search
            }
        }
        .onChange(of: navigation.requestedSection) { _, section in
            guard let section else { return }
            navigation.requestedSection = nil
            tabSelection.wrappedValue = .section(section)
        }
        .onChange(of: navigation.openYou) { _, open in
            guard open else { return }
            navigation.openYou = false
            if railOverlayOpen { setRailOverlay(false) }
            selection = .you
        }
        #if DEBUG
        .onChange(of: DebugScript.shared.tab) { _, name in
            guard let name else { return }
            DebugScript.shared.tab = nil
            switch name {
            case "dashboard": tabSelection.wrappedValue = .dashboard
            case "timetable" where showsTimetable: tabSelection.wrappedValue = .timetable
            case "grades": tabSelection.wrappedValue = .grades
            case "you": tabSelection.wrappedValue = .you
            case "search": tabSelection.wrappedValue = .search
            default: if let section = AppSection(debugKey: name) { tabSelection.wrappedValue = .section(section) }
            }
        }
        .debugAction("settings") { openSettings() }
        .debugAction("rail") { toggleRail() }
        .debugAction("search") { searchFocused = true }
        #endif
    }

    /// Sull'iPhone la `TabView` da sola, come sempre. Sull'iPad (costante: la struttura non cambia mai
    /// a finestra aperta) la `TabView` con accanto, sulla finestra larga senza Liquid Glass, la barra
    /// superiore e la barra di navigazione, e la pagina in un pannello con angoli ampi.
    @ViewBuilder
    private var shell: some View {
        if WindowClass.isPad {
            let wide = isRegular && !ThemeStore.shared.liquidGlass
            let railWidth = railPinned ? WideShellMetrics.railExpanded : WideShellMetrics.railCollapsed
            VStack(spacing: 0) {
                if wide {
                    WideTopBar(railWidth: railWidth, railCollapsed: !railPinned && !railOverlayOpen,
                               query: $searchQuery, focus: $searchFocused, isSearching: selection == .search,
                               toggleRail: toggleRail, closeSearch: closeSearch,
                               openSettings: openSettings, openAccount: openAccount)
                }
                HStack(spacing: 0) {
                    if wide {
                        NavigationRail(expanded: railPinned, selection: selection, select: selectFromRail,
                                       longPressYou: { switchingAccount = true })
                    }
                    // Sempre qui, mai dentro rami diversi: cambiando shell la `TabView` resta la stessa.
                    tabs
                        .background {
                            Color.clear
                                .ignoresSafeArea()
                                .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { unsafeArea = $0 }
                        }
                        .clipShape(PanelShape(radius: Theme.radii.xl, clips: wide, outset: unsafeArea))
                        .padding(.trailing, wide ? WideShellMetrics.panelInset : 0)
                        .padding(.bottom, wide ? WideShellMetrics.panelInset : 0)
                }
                .overlay(alignment: .leading) {
                    if wide && railOverlayOpen && !railPinned {
                        railOverlay
                    }
                }
            }
            // Il pannello arriva fino a 12 punti dal fondo dello schermo, anche sotto l'indicatore della Home.
            .ignoresSafeArea(.container, edges: wide ? .bottom : [])
            .background((wide ? Theme.surfaceContainer : Theme.background).ignoresSafeArea())
        } else {
            // iPhone: in orizzontale senza Liquid Glass la barra di navigazione laterale prende il posto
            // di quella in basso. La `TabView` resta sempre la stessa (anche in verticale sta in questo
            // `HStack`, da sola): ruotando pile di navigazione e pagine aperte restano.
            let rail = phoneLandscape && !ThemeStore.shared.liquidGlass
            HStack(spacing: 0) {
                if rail {
                    PhoneLandscapeRail(tabs: AppTab.mainTabs(timetable: model.preferences.showsTimetableTab),
                                       selection: selection, badge: model.unreadNoticesCount,
                                       select: { tabSelection.wrappedValue = $0 },
                                       longPressYou: { switchingAccount = true })
                }
                tabs
            }
            // Con l'isola a destra la barra prende la zona non sicura a sinistra, vuota: le pagine
            // cominciano subito dopo la barra (la loro zona sicura a sinistra diventa 0).
            .ignoresSafeArea(.container, edges: rail && !islandOnLeading ? .leading : [])
            .background {
                if rail { Theme.background.ignoresSafeArea() }
                IslandSideReader { islandOnLeading = $0 }
            }
        }
    }

    /// La `TabView` con tutte le schede. Sull'iPad (costante: la struttura non cambia mai a finestra
    /// aperta) ha lo stile con la barra laterale e le sezioni di Tu, solo nella barra laterale.
    @ViewBuilder
    private var tabs: some View {
        if WindowClass.isPad {
            tabView
                .tabViewStyle(.sidebarAdaptable)
                .tabViewSidebarHeader {
                    SidebarAccountHeader(model: model, selected: selection == .you,
                                         openYou: {
                                             // Come le voci di sistema: la barra si chiude solo se sta
                                             // sopra il contenuto; accanto resta aperta.
                                             let overlay = TabSidebar.isOverlay
                                             tabSelection.wrappedValue = .you
                                             if overlay { TabSidebar.close() }
                                         },
                                         switchAccount: { switchingAccount = true })
                        .appTheme()
                }
                .tabViewSidebarBottomBar {
                    SidebarBottomActions(model: model, openSettings: openSettings)
                        .appTheme()
                }
        } else {
            tabView
        }
    }

    private var tabView: some View {
        let glass = ThemeStore.shared.liquidGlass
        // Una sola `TabView` per entrambi gli aspetti: cambiando Liquid Glass nelle Impostazioni
        // le schede (e le pagine aperte) restano dove sono, cambia solo la barra.
        return TabView(selection: tabSelection) {
            Tab(value: AppTab.dashboard) {
                DashboardView(reselection: reselections[.dashboard, default: 0])
                    .modifier(MaterialTab(reselection: reselections[.dashboard, default: 0]))
            } label: {
                tabLabel(.dashboard)
            }
            Tab(value: AppTab.timetable) {
                Group {
                    // Build dell'App Store senza BCW+: al posto dell'orario l'invito a sbloccarlo (dopo
                    // l'acquisto l'orario compare subito: `isUnlocked` è osservabile).
                    if PlusStore.shared.isUnlocked {
                        TimetableView(reselection: reselections[.timetable, default: 0])
                    } else {
                        TimetableLockedView()
                    }
                }
                .modifier(MaterialTab(reselection: reselections[.timetable, default: 0]))
            } label: {
                tabLabel(.timetable)
            }
            // Impostazioni › Orario › Mostra la scheda Orario. Se è la scheda aperta si nasconde solo dopo
            // il passaggio alla Dashboard (`onChange(of: showsTimetable)`): nascosta mentre era selezionata,
            // UIKit lanciava un'eccezione ("Attempt to select tab … that is not in the current tabs") e
            // l'app si chiudeva, per esempio con "Nascondi la scheda" della scheda bloccata.
            .hidden(!model.preferences.showsTimetableTab && selection != .timetable)
            Tab(value: AppTab.grades) {
                GradesView(reselection: reselections[.grades, default: 0])
                    .modifier(MaterialTab(reselection: reselections[.grades, default: 0]))
            } label: {
                tabLabel(.grades)
            }
            Tab(value: AppTab.you) {
                YouView()
                    .modifier(MaterialTab(reselection: reselections[.you, default: 0]))
            } label: {
                tabLabel(.you)
            }
            .badge(glass ? model.unreadNoticesCount : 0)
            // Nella barra laterale (solo con Liquid Glass sull'iPad) Tu è l'account in cima
            // (`SidebarAccountHeader`, richiesta dell'utente, 4.1). UIKit non ha schede solo nella barra
            // in alto (`defaultVisibility(.hidden, for: .sidebar)` fisso la toglieva anche da lì): si
            // nasconde mentre la barra laterale è aperta, quando la barra in alto non c'è.
            .defaultVisibility(WindowClass.isPad && glass && sidebarShown ? .hidden : .automatic, for: .sidebar)
            Tab(value: AppTab.search, role: .search) {
                SearchView(query: $searchQuery)
                    .modifier(MaterialTab(reselection: reselections[.search, default: 0]))
            } label: {
                tabLabel(.search)
            }
            // Dopo Cerca, così le schede della barra in basso restano ai loro indici.
            if WindowClass.isPad {
                ForEach(AppSection.Group.allCases) { group in
                    TabSection(group.title) {
                        ForEach(group.sections) { section in
                            Tab(value: AppTab.section(section)) {
                                PlatformNavigationStack { section.destination }
                                    .modifier(MaterialTab(reselection: reselections[.section(section), default: 0]))
                            } label: {
                                tabLabel(.section(section))
                            }
                            .tabPlacement(.sidebarOnly)
                            .badge(section.badge(model))
                            // Nella finestra stretta le sezioni stanno in Tu: con più di 5 schede
                            // la barra in basso di sistema (Liquid Glass) metteva "Altro" al posto
                            // di Cerca, anche con le sezioni solo nella barra laterale (verificato).
                            // Una sezione spenta mentre è aperta (dall'account BCW) resta finché non se ne
                            // sceglie un'altra: UIKit non accetta di nascondere la scheda aperta.
                            .hidden(!isRegular || (!section.isAvailable(model) && selection != .section(section)))
                        }
                    }
                    // Anche il gruppo: altrimenti la barra delle schede in alto lo mostrava (freccia ›).
                    .tabPlacement(.sidebarOnly)
                }
            }
        }
        .modifier(SeparateSearchTab())
        .tabBarMinimizeBehavior(glass ? .onScrollDown : .never)
        .environment(\.sidebarShownSink) { shown in
            guard shown != sidebarShown else { return }
            sidebarShown = shown
        }
    }

    /// Barra di navigazione espansa sopra il pannello, con il velo (finestre sotto i 1100 punti).
    private var railOverlay: some View {
        ZStack(alignment: .leading) {
            Theme.scrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { setRailOverlay(false) }
                .accessibilityHidden(true)
            NavigationRail(expanded: true, selection: selection, select: selectFromRail,
                           longPressYou: { switchingAccount = true })
                .background {
                    UnevenRoundedRectangle(bottomTrailingRadius: Theme.radii.l, topTrailingRadius: Theme.radii.l,
                                           style: .continuous)
                        .fill(Theme.surfaceContainer)
                        .shadow(color: Theme.shadow.opacity(0.2), radius: 12, y: 4)
                        .ignoresSafeArea(edges: .bottom)
                }
                .transition(.move(edge: .leading))
        }
        .transition(.opacity)
    }

    /// Etichetta della scheda per la barra di sistema: sempre l'icona vuota; quella piena (la scheda
    /// aperta, come sul web) è la `selectedImage` dell'elemento, che segue la bolla
    /// (`TabBarSelectedImages`).
    private func tabLabel(_ tab: AppTab) -> some View {
        Label {
            Text(tab.title)
        } icon: {
            Image("m." + tab.icon)
        }
    }

    /// Selezione delle schede che riconosce un nuovo tocco sulla scheda già aperta.
    private var tabSelection: Binding<AppTab> {
        Binding {
            selection
        } set: { tab in
            if tab == selection { reselections[tab, default: 0] += 1 }
            selection = tab
        }
    }

    // MARK: Shell larga

    private func selectFromRail(_ tab: AppTab) {
        tabSelection.wrappedValue = tab
        if railOverlayOpen { setRailOverlay(false) }
    }

    /// Pulsante del menu: riduce o espande la barra (da 1100 punti, ricordato), altrimenti apre la
    /// barra espansa sopra il pannello.
    private func toggleRail() {
        if railExpands {
            withAnimation(Motion.spatial) { railCollapsed.toggle() }
        } else {
            setRailOverlay(!railOverlayOpen)
        }
    }

    /// Barra laterale di sistema solo con Liquid Glass (`TabSidebar`). La `TabView` può non esistere
    /// ancora all'avvio: si riprova al giro dopo e dopo un attimo.
    private func applySidebarMode(glass: Bool) {
        TabSidebar.setAvailable(glass)
        DispatchQueue.main.async { TabSidebar.setAvailable(ThemeStore.shared.liquidGlass) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { TabSidebar.setAvailable(ThemeStore.shared.liquidGlass) }
    }

    private func setRailOverlay(_ open: Bool) {
        withAnimation(Motion.spatial) { railOverlayOpen = open }
    }

    private func closeSearch() {
        searchQuery = ""
        searchFocused = false
        if selection == .search { selection = lastSelection == .search ? .dashboard : lastSelection }
    }

    private func openSettings() {
        if railOverlayOpen { setRailOverlay(false) }
        selection = .you
        navigation.openSettings = true
    }

    /// "Gestisci account" del menu dell'avatar sull'iPad: Tu con la pagina Account.
    private func openAccount() {
        if railOverlayOpen { setRailOverlay(false) }
        selection = .you
        navigation.openAccount = true
    }

    /// Passando alla finestra stretta le sezioni tornano dentro Tu (la sezione aperta sopra il menu
    /// di Tu) e senza Liquid Glass la ricerca torna nella barra della Dashboard.
    private func windowClassChanged(from old: WindowClass, to new: WindowClass) {
        navigation.sectionsAreDestinations = new == .regular && WindowClass.isPad
        railOverlayOpen = false
        // Solo passando davvero dalla finestra larga a quella stretta (non all'avvio sull'iPhone).
        if new == .compact && old != new {
            if case let .section(section) = selection {
                selection = .you
                navigation.pendingSection = section
            }
            if selection == .search && !ThemeStore.shared.liquidGlass {
                selection = lastSelection == .search ? .dashboard : lastSelection
                searchQuery = ""
            }
            searchFocused = false
        }
        #if DEBUG
        // `-BCWOpenPage <sezione>` sull'iPad largo sceglie la sezione nella barra di navigazione.
        if new == .regular, !consumedDebugSection, let key = UserDefaults.standard.string(forKey: "BCWOpenPage"),
           let section = AppSection(debugKey: key) {
            consumedDebugSection = true
            selection = .section(section)
        }
        #endif
    }
}

/// Ritaglio del pannello della pagina: angoli ampi sulla finestra larga senza Liquid Glass; altrove
/// la `TabView` più le zone non sicure attorno, cioè l'intera finestra, che quindi non ritaglia
/// nulla (la barra delle schede di sistema e gli sfondi delle pagine escono dai bordi della
/// `TabView`, nella zona sicura: ritagliati, l'indicatore della Home restava su una fascia vuota).
/// Non un rettangolo enorme: il contenitore del ritaglio sarebbe uscito dalla finestra e UIKit non
/// avrebbe più visto l'angolo dei controlli della finestra di iPadOS 26, così con Liquid Glass la
/// freccia indietro finiva sotto i tre pallini (verificato). Una forma sola per i due casi, così
/// la `TabView` non cambia identità.
private struct PanelShape: Shape {
    var radius: CGFloat
    var clips: Bool
    var outset: EdgeInsets

    func path(in rect: CGRect) -> Path {
        if clips { return Path(roundedRect: rect, cornerRadius: radius, style: .continuous) }
        return Path(CGRect(x: rect.minX - outset.leading, y: rect.minY - outset.top,
                           width: rect.width + outset.leading + outset.trailing,
                           height: rect.height + outset.top + outset.bottom))
    }
}

/// Senza Liquid Glass la barra delle schede di sistema è nascosta (c'è quella di Material 3) e le
/// pagine ricevono il nuovo tocco sulla scheda aperta per tornare in cima.
private struct MaterialTab: ViewModifier {
    let reselection: Int
    @Environment(\.tabChrome) private var chrome
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape

    /// Dove sono le schede: con `.sidebar` la barra laterale dell'iPad è aperta.
    @Environment(\.tabBarPlacement) private var placement
    @Environment(\.sidebarShownSink) private var sidebarShown

    func body(content: Content) -> some View {
        let glass = ThemeStore.shared.liquidGlass
        // Barra di navigazione laterale (iPad largo, iPhone in orizzontale senza Liquid Glass): niente
        // spazio in fondo e resta anche in modifica.
        let regular = windowClass == .regular || (phoneLandscape && !glass)
        // Sull'iPad largo la barra di navigazione (laterale o in alto) resta anche in modifica: M3
        // vieta la barra degli strumenti insieme alla barra in basso, non insieme a quella laterale.
        let hidden = (chrome?.hidesBar ?? false) && !regular
        content
            // Sempre il numero dei tocchi, anche con Liquid Glass (dove lo ignora chi lo legge: ci pensa il
            // sistema). Prima con Liquid Glass valeva 0: cambiando Liquid Glass il valore saltava (0 ↔ N),
            // sembrava un nuovo tocco sulla scheda e Tu tornava alla pagina principale (segnalato
            // dall'utente, 4.1: dopo aver ritoccato Tu, l'interruttore in Aspetto riportava indietro).
            .environment(\.tabReselection, reselection)
            .toolbarVisibility(glass && !hidden ? .automatic : .hidden, for: .tabBar)
            // Le pagine (dentro le loro pile di navigazione) lasciano lo spazio della barra.
            .environment(\.bottomBarInset, glass || hidden || regular ? 0 : M3NavigationBar.height)
            .onChange(of: placement == .sidebar, initial: true) { _, shown in sidebarShown(shown) }
    }
}

private extension EnvironmentValues {
    /// Riceve se le schede sono nella barra laterale aperta (iPad con Liquid Glass) o nella barra in alto.
    @Entry var sidebarShownSink: (Bool) -> Void = { _ in }
}

/// Barra di navigazione flottante di Material 3 Expressive: una pillola sospesa sul contenuto con i
/// nomi delle schede; quella aperta è piena nel colore primario con l'icona.
///
/// Animazione come la versione Android (richiesta dell'utente, 4.0; `FloatingNavBar` in `Shell.kt`):
/// cambiando scheda la disposizione nuova vale subito, le schede scivolano dal posto di prima al
/// nuovo, e **una sola** pillola va dalla scheda di prima a quella nuova cambiando posizione e
/// larghezza con la stessa molla spaziale; l'icona della scheda aperta compare ingrandendosi da 0,4
/// (con il piccolo rimbalzo della molla espressiva), quella della scheda lasciata sparisce subito.
/// Prima la pillola era un `matchedGeometryEffect` tra due forme, una che usciva e una che entrava:
/// a metà animazione si vedevano due pillole semitrasparenti sovrapposte (verificato registrando il
/// simulatore), mentre su Android resta piena per tutto il movimento.
private struct M3NavigationBar: View {
    /// Spazio che le pagine lasciano libero sopra il bordo dello spazio sicuro.
    static let height: CGFloat = 64
    private static let barHeight: CGFloat = 56
    /// Distanza dal bordo dello schermo senza l'indicatore della Home.
    private static let minimumMargin: CGFloat = 14
    /// Con l'indicatore della Home la barra scende un po' dentro lo spazio sicuro.
    private static let safeAreaOverlap: CGFloat = 10

    let tabs: [MainTabView.AppTab]
    let selection: MainTabView.AppTab
    let badge: Int
    let select: (MainTabView.AppTab) -> Void
    let longPress: (MainTabView.AppTab) -> Void
    @State private var safeBottom: CGFloat = 0

    var body: some View {
        HStack(spacing: 2) {
            // La ricerca sta nella barra in cima alla Dashboard, come nelle app Google.
            ForEach(tabs, id: \.self) { tab in
                NavigationBarItem(tab: tab, selected: tab == selection, badge: tab == .you ? badge : 0,
                                  select: { select(tab) }, longPress: { longPress(tab) })
            }
        }
        // La pillola della scheda aperta: una forma sola, sotto le schede, nella posizione e nella
        // larghezza della scheda scelta (letta con le ancore nello stesso passaggio di impaginazione,
        // quindi anima con la stessa molla delle schede).
        .backgroundPreferenceValue(NavigationBarItemBounds.self) { bounds in
            GeometryReader { proxy in
                if let anchor = bounds[selection] {
                    let rect = proxy[anchor]
                    Capsule(style: .continuous)
                        .fill(Theme.primary)
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                }
            }
        }
        .padding(6)
        .frame(height: Self.barHeight)
        .background {
            Capsule(style: .continuous)
                .fill(Theme.surfaceContainerHigh)
                .shadow(color: Theme.shadow.opacity(0.2), radius: 3, y: 1)
                .shadow(color: Theme.shadow.opacity(0.14), radius: 14, y: 6)
        }
        .frame(maxWidth: .infinity)
        .offset(y: safeBottom > Self.minimumMargin + Self.safeAreaOverlap ? Self.safeAreaOverlap : -Self.minimumMargin)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .animation(Motion.spatial, value: selection)
        .animation(Motion.spatial, value: badge)
        .animation(Motion.spatial, value: tabs)
    }
}

/// Posizione di ogni scheda nella barra, per la pillola della scheda aperta.
private struct NavigationBarItemBounds: PreferenceKey {
    static let defaultValue: [MainTabView.AppTab: Anchor<CGRect>] = [:]

    static func reduce(value: inout [MainTabView.AppTab: Anchor<CGRect>],
                       nextValue: () -> [MainTabView.AppTab: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct NavigationBarItem: View {
    let tab: MainTabView.AppTab
    let selected: Bool
    let badge: Int
    let select: () -> Void
    let longPress: () -> Void
    @State private var pressed = false
    /// La pressione prolungata ha già agito: il tocco che finisce dopo non seleziona la scheda.
    @State private var longPressed = false

    var body: some View {
        Button {
            if longPressed {
                longPressed = false
                return
            }
            Haptics.selection()
            select()
        } label: {
            HStack(spacing: 6) {
                if selected {
                    // Occupa subito il suo posto e compare ingrandendosi; lasciando la scheda sparisce
                    // quasi subito, come su Android (dove sparisce di colpo).
                    Icon(tab.selectedIcon, size: 20)
                        .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity),
                                                removal: .opacity.animation(Motion.effectsFast)))
                }
                Text(tab.title)
                    .font(.m3(14, weight: selected ? 650 : 550))
                    .lineLimit(1)
                    .fixedSize()
                if badge > 0 {
                    CountBadge(count: badge)
                }
            }
            // Il colore cambia con la molla degli effetti, senza rimbalzo (come su Android).
            .animation(Motion.effects) {
                $0.foregroundStyle(selected ? Theme.onPrimary : Theme.onSurfaceVariant)
            }
            .padding(.horizontal, selected ? 16 : 13)
            .frame(maxHeight: .infinity)
            .anchorPreference(key: NavigationBarItemBounds.self, value: .bounds) { [tab: $0] }
            .background {
                // Velo della pressione sulle schede non aperte (la pillola sta sotto, nella barra).
                Capsule(style: .continuous)
                    .fill(Theme.onSurfaceVariant.opacity(pressed && !selected ? 0.12 : 0))
            }
            .contentShape(.capsule)
            .scaleEffect(pressed ? 0.95 : 1)
        }
        .buttonStyle(PressReportingStyle(pressed: $pressed))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                guard tab == .you else { return }
                longPressed = true
                Haptics.soft()
                longPress()
            }
        )
        .animation(Motion.spatialFast, value: pressed)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(badge > 0 ? "\(badge) da leggere" : "")
    }
}

/// Con l'SDK di iOS 27 la scheda Cerca finisce dentro la barra delle schede e il campo va in
/// alto. Legando l'attivazione della ricerca alla selezione della scheda torna come su iOS 26:
/// un pulsante separato, con il campo che prende il posto della barra.
/// Su iOS 26 il comportamento è già quello, quindi resta com'è.
private struct SeparateSearchTab: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.tabViewSearchActivation(.searchTabSelection)
        } else {
            content
        }
    }
}
