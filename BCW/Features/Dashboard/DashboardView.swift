import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.tabChrome) private var tabChrome
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape
    @Environment(\.appNavigation) private var navigation
    /// Cambia quando si tocca di nuovo la scheda Dashboard (iOS): si torna in cima alla
    /// pagina o, se si è già in cima, alla giornata di domani.
    var reselection = 0
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var isAtTop = true
    /// Cambio di giorno con la transizione ad asse condiviso (anche scorrendo di lato).
    @State private var swipe = DaySwipe()
    /// Si apre sul giorno dopo, come richiesto: è quello per cui servono i compiti.
    @State private var selectedDay = Date().adding(days: DashboardView.initialOffset).startOfDay
    /// Larghezza della barra di navigazione, per capire se il titolo esteso ci sta.
    @State private var barWidth: CGFloat = 0
    /// Ultima larghezza misurata, non osservata: sull'iPad largo il titolo non si abbrevia, quindi
    /// ridimensionando la finestra la pagina non si ricalcola a ogni passo.
    @State private var measuredWidth = UnobservedValue<CGFloat>(0)
    /// "Domani" nella barra (vedi `onChange` del giorno scelto).
    @State private var showsTomorrow = false
    /// Ricerca aperta dalla barra in alto (senza Liquid Glass).
    @State private var searching = false
    @State private var searchQuery = ""
    @FocusState private var searchFocused: Bool
    @State private var switchingAccount = false
    @State private var pickingDate = false
    /// iPad largo con la pagina larga almeno 792 punti: giorno e calendario affiancati.
    @State private var isSplit = false
    /// La Dashboard è in vista (non coperta da un'altra scheda): un giorno chiesto da fuori (widget,
    /// "Mostra in Dashboard" dell'Orario) cambia con la transizione solo se si vede.
    @State private var isOnScreen = false
    /// Scorrimento del giorno e dei risultati della ricerca, per lo sfondo della barra di ricerca e della
    /// settimana senza Liquid Glass (con la barra superiore di `pageChrome` lo stato è il suo).
    @State private var dayScroll = PageScrollState()
    @State private var searchScroll = PageScrollState()

    /// Layout desktop (iPad largo, iPhone in orizzontale) o mobile: dalla 4.1.2 ognuno ha la sua vista
    /// (richiesta dell'utente, come Android).
    private var isDesktopLayout: Bool { windowClass == .regular || phoneLandscape }
    private var mode: DashboardMode { model.preferences.dashboardMode(desktop: isDesktopLayout) }

    private static var initialOffset: Int {
        #if DEBUG
        // Per gli screenshot di sviluppo: `-BCWDaysAgo 1` apre su ieri.
        if UserDefaults.standard.object(forKey: "BCWDaysAgo") != nil {
            return -UserDefaults.standard.integer(forKey: "BCWDaysAgo")
        }
        #endif
        return 1
    }

    /// Titolo della barra con Liquid Glass: "Giovedì 1 ottobre" oppure, se non entra (o se
    /// l'utente lo preferisce), la forma breve "Gio 1 ott".
    private var title: String {
        switch model.preferences.titleAbbreviation {
        case .never: selectedDay.relativeDayName
        case .always: selectedDay.relativeShortDayName
        case .automatic: titleFits(selectedDay.relativeDayName) ? selectedDay.relativeDayName : selectedDay.relativeShortDayName
        }
    }

    private func titleFits(_ text: String) -> Bool {
        guard barWidth > 0 else { return true }
        let titleFont = Typography.platformFont(size: 34, weight: 500, rounded: true)
        let titleWidth = (text as NSString).size(withAttributes: [.font: titleFont]).width
        // Margini laterali, pulsante del menu e spazio dal titolo.
        var reserved: CGFloat = 16 + 16 + 44 + 16
        if !selectedDay.isTomorrow {
            let buttonText = ("Domani" as NSString).size(withAttributes: [.font: Typography.platformFont(size: 14, weight: 600)]).width
            reserved += buttonText + 32 + 12
        }
        return titleWidth <= barWidth - reserved
    }

    var body: some View {
        PlatformNavigationStack {
            ZStack {
                content
                if searching {
                    // Vista di ricerca di Material 3: i risultati prendono il posto della pagina
                    // (dissolvenza incrociata), la barra resta sospesa in alto.
                    SearchView(query: $searchQuery, embedded: true)
                        .environment(\.pageScroll, searchScroll)
                        .transition(.fadeThrough)
                        .zIndex(1)
                }
            }
            // Per abbreviare il titolo quando non entra (solo con il layout del telefono: sull'iPad
            // largo il titolo è "Dashboard").
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                measuredWidth.value = width
                if windowClass == .compact { barWidth = width }
            }
            .onChange(of: windowClass) { _, windowClass in
                if windowClass == .compact { barWidth = measuredWidth.value }
            }
            .onChange(of: selectedDay, initial: true) { _, day in
                guard showsTomorrow == day.isTomorrow else { return }
                withAnimation(Motion.spatial) { showsTomorrow = !day.isTomorrow }
            }
            .onChange(of: searching) { _, searching in
                tabChrome?.hidesBar = searching
                if searching {
                    searchFocused = true
                } else {
                    searchFocused = false
                    searchQuery = ""
                }
            }
            .onDisappear { if searching { tabChrome?.hidesBar = false } }
            // Sull'iPad largo la ricerca è nella barra superiore della finestra.
            .onChange(of: windowClass) { _, windowClass in
                if windowClass == .regular && searching { searching = false }
            }
            .modifier(DashboardChrome(title: windowClass == .regular ? "Dashboard" : title, regular: windowClass == .regular,
                                      query: $searchQuery, searching: $searching, focus: $searchFocused,
                                      scroll: dayScroll, searchScroll: searchScroll, jump: tomorrowJump) {
                let glass = ThemeStore.shared.liquidGlass
                let regular = windowClass == .regular
                viewMenu
                // L'avatar: nella barra di ricerca (Material sul telefono) e, sull'iPad largo con
                // Liquid Glass, tra le azioni (senza Liquid Glass è nella barra superiore della finestra).
                if !glass && !regular {
                    AccountAvatarButton { switchingAccount = true }
                } else if glass && regular {
                    // Sull'iPad lo stesso menu dell'account della barra superiore (e del web).
                    AccountAvatarMenu(openSettings: {
                                          navigation?.openSettings = true
                                          navigation?.openYou = true
                                      },
                                      openAccount: {
                                          navigation?.openAccount = true
                                          navigation?.openYou = true
                                      })
                }
            })
            .sheet(isPresented: $switchingAccount) {
                AccountSwitcherSheet()
            }
            .sheet(isPresented: $pickingDate) {
                M3DatePickerSheet(selection: selectedDay) { select($0.startOfDay) }
            }
        }
    }

    /// Con Liquid Glass sul telefono il giorno è il titolo della barra e "Domani" sta accanto, in un vetro
    /// suo (`PageJump`); altrimenti "Domani" è accanto al giorno in grande.
    private var tomorrowJump: PageJump? {
        guard showsTomorrow, ThemeStore.shared.liquidGlass, windowClass == .compact else { return nil }
        return PageJump(title: "Domani", help: "Vai a domani") { select(Date().adding(days: 1).startOfDay) }
    }

    /// Vista (lista o calendario) e filtri.
    private var viewMenu: some View {
        BarMenu(icon: mode == .list ? "viewAgenda" : "calendarMonth", label: "Vista e filtri") {
            MenuPicker(title: "Vista", selection: Binding(get: { mode }, set: { new in
                model.preferences.setDashboardMode(new, desktop: isDesktopLayout)
            }), options: DashboardMode.allCases.map { ($0, $0.title, $0.icon) })
            MenuDivider()
            MenuItem("Vai a oggi", icon: "sun") {
                select(Date().startOfDay)
            }
            // Lo stesso giorno nella scheda Orario (anche dalla vista Calendario). Con la scheda
            // nascosta non c'è; senza BCW+ sì: la scheda bloccata invita all'acquisto.
            if model.preferences.showsTimetableTab {
                MenuItem("Mostra in Orario", icon: "timetable") {
                    model.openedLink = .timetable(selectedDay)
                }
            }
            MenuItem("Nascondi compiti fatti", icon: "checkCircle", checked: model.preferences.hideCompletedHomework) {
                model.preferences.hideCompletedHomework.toggle()
            }
            if mode == .list || windowClass == .regular || phoneLandscape {
                MenuItem("Mostra i prossimi giorni", icon: "timeline", checked: model.preferences.showUpcomingDays) {
                    model.preferences.showUpcomingDays.toggle()
                }
            }
        }
    }

    /// Cambia il giorno scelto con la transizione ad asse condiviso, nel verso giusto.
    private func select(_ day: Date) {
        let day = day.startOfDay
        guard !day.isSameDay(as: selectedDay) else { return }
        swipe.go(day > selectedDay ? 1 : -1) { selectedDay = day }
    }

    /// Un giorno chiesto da fuori (widget, "Mostra in Dashboard" dell'Orario): con la Dashboard in vista
    /// con la transizione; altrimenti (o alla prima comparsa) senza animazioni, così la scheda compare
    /// già su quel giorno.
    private func open(_ day: Date, animated: Bool) {
        guard !(animated && isOnScreen) else { return select(day) }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedDay = day.startOfDay
            // Il giorno nuovo parte in cima (la pagina di prima poteva essere scorsa).
            scrollPosition.scrollTo(edge: .top)
        }
    }

    private var daySelection: Binding<Date> {
        Binding { selectedDay } set: { select($0) }
    }

    /// Vista Calendario: sempre il mese; vista Lista: sempre la settimana.
    private var showsMonth: Bool { mode == .calendar }

    /// "Nei prossimi giorni": sul telefono solo nella vista Lista; sull'iPad largo e sull'iPhone in
    /// orizzontale, dove c'è spazio accanto al giorno, anche con il mese (come la versione web sugli
    /// schermi larghi).
    private var showsUpcoming: Bool {
        model.preferences.showUpcomingDays && (mode == .list || windowClass == .regular || phoneLandscape)
    }

    @ViewBuilder
    private var content: some View {
        ZStack {
            if isSplit {
                splitContent
            } else {
                columnContent
            }
        }
        // Sull'iPad largo, da 792 punti di pagina: settimana (o mese) e prossimi giorni a sinistra,
        // il giorno a destra. Il giorno scelto e lo scorrimento stanno qui, sopra il ramo.
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .onAppear {
            swipe.onSwipe = { direction in
                select(selectedDay.adding(days: direction))
            }
        }
        // Un widget (o "Mostra in Dashboard" dell'Orario) ha aperto la Dashboard su un giorno.
        // Alla prima comparsa (`initial`, vecchio e nuovo valore uguali) mai con la transizione: l'ordine
        // rispetto a `onAppear` non è garantito.
        .onChange(of: model.openedLink, initial: true) { old, link in
            guard case let .dashboard(day) = link else { return }
            model.openedLink = nil
            if searching { searching = false }
            if let day { open(day, animated: old != link) }
        }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .onChange(of: reselection) {
            if !isAtTop {
                withAnimation(Motion.spatialSlow) { scrollPosition.scrollTo(edge: .top) }
            } else {
                select(Date().adding(days: 1).startOfDay)
            }
        }
        #if DEBUG
        // Script di prova (`-BCWScript`): giorno dopo o prima, scorrimento del giorno.
        .debugAction("next") { select(selectedDay.adding(days: 1)) }
        .debugAction("prev") { select(selectedDay.adding(days: -1)) }
        // "Mostra in Orario" del menu.
        .debugAction("totimetable") {
            if model.preferences.showsTimetableTab { model.openedLink = .timetable(selectedDay) }
        }
        .debugAction("scroll") { withAnimation(Motion.spatialSlow) { scrollPosition.scrollTo(y: 600) } }
        .debugAction("top") { withAnimation(Motion.spatialSlow) { scrollPosition.scrollTo(edge: .top) } }
        #endif
        .themedBackground()
    }

    /// Telefono (e iPad stretto): in alto la settimana (o il mese), ferma; sotto il giorno, che scorre
    /// anche sotto la settimana (`pinnedHeader`: con Liquid Glass sfocato dal sistema, senza la settimana
    /// passa su `surface-container` insieme alla barra di ricerca).
    private var columnContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                banner
                dayPage(includingUpcoming: showsUpcoming)
            }
            .pagePadding()
            .padding(.top, 4)
            .padding(.bottom, 32)
            .background { DaySwipeGesture(swipe: swipe) }
        }
        .modifier(dayScrolling)
        .tracksPageScroll()
        .pinnedHeader {
            CalendarBar(selectedDay: daySelection, showsMonth: showsMonth,
                        pickDate: { pickingDate = true })
        }
    }

    /// iPad largo, come la Dashboard della versione web: a sinistra la settimana (o il mese),
    /// ferma, e sotto "Nei prossimi giorni", che scorre per conto suo; a destra il giorno.
    /// Sull'iPhone in orizzontale (colonna laterale stretta, schermo basso) il mese scorre insieme ai
    /// prossimi giorni: fermo in cima avrebbe occupato quasi tutta l'altezza.
    private var splitContent: some View {
        let monthScrolls = phoneLandscape && showsMonth
        return HStack(alignment: .top, spacing: 0) {
            SplitSide(width: 380) {
                if !monthScrolls {
                    CalendarBar(selectedDay: daySelection, showsMonth: showsMonth, horizontalPadding: 0,
                                pickDate: { pickingDate = true })
                        .padding(.top, SplitMetrics.sideTop)
                }
            } content: {
                VStack(alignment: .leading, spacing: 8) {
                    if monthScrolls {
                        CalendarBar(selectedDay: daySelection, showsMonth: true, horizontalPadding: 0,
                                    pickDate: { pickingDate = true })
                    }
                    if showsUpcoming {
                        UpcomingDays(after: selectedDay) { select($0) }
                            .equatable()
                    }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    banner
                    dayPage(includingUpcoming: false)
                }
                .splitMainPadding(maxWidth: 760)
                .background { DaySwipeGesture(swipe: swipe) }
            }
            .modifier(dayScrolling)
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let error = model.lastError {
            StatusBanner(message: error, icon: model.isOffline ? "wifiOff" : "alertTriangle")
        }
    }

    /// Il giorno scelto (con "Nei prossimi giorni" sotto, se richiesto), con il cambio ad asse condiviso.
    private func dayPage(includingUpcoming: Bool) -> some View {
        DayPage(swipe: swipe, day: selectedDay) { day in
            VStack(alignment: .leading, spacing: 20) {
                DayDetail(day: day, jump: day.isTomorrow ? nil : ("Domani", {
                    select(Date().adding(days: 1).startOfDay)
                }))
                if includingUpcoming {
                    UpcomingDays(after: day) { select($0) }
                        .equatable()
                }
            }
        }
    }

    /// Aggiornamento tirando verso il basso e ritorno in cima dello scorrimento del giorno.
    private var dayScrolling: DayScrolling {
        DayScrolling(position: $scrollPosition, isAtTop: $isAtTop) { await model.refreshAll() }
    }
}

/// Aggiornamento tirando verso il basso, posizione e "in cima" dello scorrimento del giorno.
private struct DayScrolling: ViewModifier {
    @Binding var position: ScrollPosition
    @Binding var isAtTop: Bool
    let refresh: () async -> Void

    func body(content: Content) -> some View {
        content
            .refreshable { await refresh() }
            .scrollPosition($position)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top <= 1
            } action: { _, atTop in
                isAtTop = atTop
            }
    }
}

// MARK: - Giorni successivi

private struct UpcomingDays: View {
    @Environment(AppModel.self) private var model
    let after: Date
    let onSelect: (Date) -> Void

    /// I 20 giorni dopo `after` che hanno qualcosa, dall'indice per giorno (prima si filtrava e
    /// raggruppava l'intera agenda a ogni cambio di giorno).
    static func days(after: Date, model: AppModel) -> [(Date, [AgendaEvent])] {
        let preferences = model.preferences
        let start = after.startOfDay
        return (1...20).compactMap { offset in
            let day = start.adding(days: offset)
            let events = model.events(on: day)
                .filter { !(preferences.hideCompletedHomework && preferences.isCompleted($0)) }
            guard !events.isEmpty else { return nil }
            return (day, events.sorted { ($0.kind == .test ? 0 : 1) < ($1.kind == .test ? 0 : 1) })
        }
    }

    private var isCollapsed: Bool { model.preferences.isCollapsed(.upcoming) }

    var body: some View {
        // Calcolati una volta per aggiornamento e passati all'elenco.
        let days = Self.days(after: after, model: model)
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(Motion.spatial) { model.preferences.toggleCollapsed(.upcoming) }
                } label: {
                    SectionHeader(title: "Nei prossimi giorni") {
                        Chevron(collapsed: isCollapsed)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(HeaderButtonStyle())
                .sensoryFeedback(.selection, trigger: isCollapsed)

                CollapsibleContent(isExpanded: !isCollapsed, spacing: 12) {
                    upcomingList(days)
                }
            }
        }
    }

    private func upcomingList(_ days: [(Date, [AgendaEvent])]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(days, id: \.0) { day, events in
                UpcomingDayCard(day: day, events: events) { onSelect(day) }
                    .equatable()
            }
        }
    }
}

/// Si ricalcolano solo se cambiano i giorni (`.equatable()`): i dati letti dal modello li
/// aggiornano comunque. La chiusura cambia a ogni aggiornamento della Dashboard ma fa sempre la
/// stessa cosa, e confrontandola la sezione (con tutte le righe) si ricalcolava a ogni fotogramma
/// in cui cambiava qualcosa della pagina, es. scorrendo di lato.
extension UpcomingDays: Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.after == rhs.after }
}

/// Un giorno in "Nei prossimi giorni", come nella vista Programma di Google Calendar: a sinistra
/// la data in un riquadro (solo toccandola si va a quel giorno), a destra il nome del giorno, che
/// comprime gli elementi, e gli elementi in una lista segmentata, con i loro tocchi (casella del
/// compito, testo che si apre, menu). Lo stato compresso resta finché la Dashboard è aperta.
private struct UpcomingDayCard: View {
    let day: Date
    let events: [AgendaEvent]
    let onSelect: () -> Void
    @State private var isCollapsed = false

    var body: some View {
        LeadingColumnLayout(spacing: 12) {
            Button(action: onSelect) {
                DateBadge(day: day, highlighted: events.contains(where: \.isActiveTest))
            }
            .buttonStyle(.pressable(radius: Theme.radii.l, pressed: Theme.radii.m))
            .accessibilityLabel("Vai a \(day.relativeDayName)")

            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(Motion.spatial) { isCollapsed.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(day.relativeDayName)
                                .font(.m3(16, weight: 600))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text(summary)
                                .font(.m3(13))
                                .foregroundStyle(Theme.secondaryInk)
                                .contentTransition(.opacity)
                        }
                        Spacer()
                        Chevron(collapsed: isCollapsed)
                    }
                    .frame(minHeight: 58)
                    .contentShape(.rect)
                }
                .buttonStyle(HeaderButtonStyle())
                .sensoryFeedback(.selection, trigger: isCollapsed)
                .accessibilityHint(isCollapsed ? "Mostra gli elementi" : "Nasconde gli elementi")

                CollapsibleContent(isExpanded: !isCollapsed, spacing: 0) {
                    ListGroup {
                        ForEach(events) { event in
                            SegmentCell(padding: 14) {
                                AgendaEventRow(event: event)
                                    .equatable()
                            }
                        }
                    }
                }
            }
        }
    }

    private var summary: String {
        let tests = events.filter { $0.kind == .test }.count
        let homework = events.filter { $0.kind == .homework }.count
        let other = events.count - tests - homework
        var parts: [String] = []
        if tests > 0 { parts.append(tests == 1 ? "1 verifica" : "\(tests) verifiche") }
        if homework > 0 { parts.append(homework == 1 ? "1 compito" : "\(homework) compiti") }
        if other > 0 { parts.append(other == 1 ? "1 evento" : "\(other) eventi") }
        return parts.joined(separator: " · ")
    }
}

/// Come `UpcomingDays`: si ricalcola solo se cambiano il giorno o i suoi elementi.
extension UpcomingDayCard: Equatable {
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.day == rhs.day && lhs.events == rhs.events }
}

/// Barra della Dashboard. Con Liquid Glass è quella di sistema con il giorno come titolo (la ricerca
/// ha la sua scheda); altrimenti la barra di ricerca di M3 Expressive, sospesa, con la vista e
/// l'avatar dell'account a destra: toccandola diventa il campo di ricerca (con la freccia per
/// tornare indietro) e i risultati prendono il posto della pagina.
private struct DashboardChrome<Actions: View>: ViewModifier {
    let title: String
    /// iPad con la finestra largo: titolo "Dashboard" (la ricerca è nella barra della finestra).
    let regular: Bool
    @Binding var query: String
    @Binding var searching: Bool
    var focus: FocusState<Bool>.Binding
    /// Scorrimento del giorno e dei risultati (solo con la barra di ricerca): la barra e la settimana
    /// passano su `surface-container` quando sotto scorre la pagina in vista.
    let scroll: PageScrollState
    let searchScroll: PageScrollState
    /// "Domani" nella barra (solo con Liquid Glass sul telefono).
    var jump: PageJump?
    @ViewBuilder let actions: () -> Actions
    @Environment(\.bottomBarInset) private var bottomBarInset

    func body(content: Content) -> some View {
        if ThemeStore.shared.liquidGlass || regular {
            content.pageChrome(title, style: .inline, jump: jump, actions: actions)
        } else {
            content
                // Come `pageChrome`, che qui non c'è.
                .opensPages()
                .environment(\.pageScroll, scroll)
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: bottomBarInset) }
                .safeAreaInset(edge: .top, spacing: 0) {
                    SearchAppBar(prompt: "Cerca nel registro", activePrompt: SearchView.prompt, query: $query,
                                 isActive: $searching, focus: focus, trailing: actions)
                        // Lo stato lo legge solo lo sfondo della barra: scorrendo non si rifà la barra.
                        .environment(\.pageScroll, searching ? searchScroll : scroll)
                }
        }
    }
}
