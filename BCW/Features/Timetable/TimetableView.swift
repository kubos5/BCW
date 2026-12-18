import SwiftUI

/// Scheda Orario: l'orario settimanale dell'utente, in tre viste.
/// - Lista: in alto la settimana (come la vista Lista della Dashboard), sotto gli eventi del giorno.
/// - Calendario: in alto il mese (come la vista Calendario della Dashboard), sotto gli eventi del giorno.
/// - Giorno: le ore della giornata, come in Calendario.
/// La parte superiore resta ferma mentre gli eventi scorrono.
/// "Modifica orario" (nel menu) apre la modalità di modifica grafica, sempre nella vista Giorno:
/// gli eventi si spostano e si ridimensionano seguendo l'allineamento scelto lì.
struct TimetableView: View {
    @Environment(AppModel.self) private var model
    /// Per nascondere la barra delle schede durante la modifica (al suo posto la barra degli strumenti).
    @Environment(\.tabChrome) private var tabChrome
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape
    @Environment(\.pageGutter) private var gutter
    /// Cambia quando si tocca di nuovo la scheda Orario (richiesta dell'utente): il primo tocco porta in
    /// cima la Lista, il successivo (già in cima) al giorno con il prossimo evento (`defaultDay`). Nella
    /// vista Giorno, che parte già scorsa alla prima ora, subito al giorno.
    var reselection = 0
    /// Lo scorrimento della Lista e se è in cima (solo un `Bool`: cambia di rado).
    @State private var listScroll = ScrollPosition(edge: .top)
    @State private var listAtTop = true

    @State private var selectedDay = Date().startOfDay
    @State private var adjustedInitialDay = false
    /// Il pulsante che torna al giorno predefinito ("Oggi", "Domani"…) nella barra: segue il giorno
    /// scelto sempre con un'animazione, anche quando il giorno cambia senza (scorrendo di lato, dove
    /// il contenuto si scambia di colpo).
    @State private var showsJump = false
    /// Cambia quando finisce l'ultimo evento di oggi: il giorno predefinito passa al successivo.
    @State private var defaultDayTick = 0
    @State private var editor: TimetableEditorRequest?
    @State private var detail: TimetableDetailRequest?
    @State private var paletteWeekday: PaletteWeekday?
    /// Spostamento degli orari (Modifica orario), aperto sul giorno scelto.
    @State private var shiftingWeekday: ShiftRequest?
    @State private var showingGenerator = false
    @State private var showingHiddenTests = false
    @State private var deleting: TimetableEntry?
    /// Modalità di modifica grafica: vista Giorno con eventi trascinabili.
    @State private var isEditing = false
    /// Cambio di giorno con la transizione ad asse condiviso (anche scorrendo di lato).
    @State private var swipe = DaySwipe()
    @State private var pickingDate = false
    /// iPad largo: vista Lista con la settimana a sinistra (pagina da 792 punti).
    @State private var isSplit = false
    /// iPad largo: la vista Giorno diventa la settimana (pagina da 700 punti)…
    @State private var showsWeek = false
    /// …con il mese e il riepilogo a sinistra (pagina da 1000 punti).
    @State private var weekSide = false
    /// L'orario è in vista (non coperto da un'altra scheda): un giorno chiesto da fuori (widget,
    /// "Mostra in Orario" della Dashboard) cambia con la transizione solo se si vede.
    @State private var isOnScreen = false
    /// Dettaglio chiesto dall'attività in diretta, aperto appena si può (`presentPendingDetail`).
    @State private var pendingDetail: TimetableDetailRequest?
    /// Il dettaglio aperto ha qualcosa da non perdere: un collegamento non lo chiude.
    @State private var detailHasPendingChanges = false
    @Environment(\.appIsBlocked) private var appIsBlocked

    struct PaletteWeekday: Identifiable {
        let weekday: Int
        var id: Int { weekday }
    }

    struct ShiftRequest: Identifiable {
        let weekday: Int
        var id: Int { weekday }
    }

    private var store: TimetableStore { model.timetable }
    /// In modifica si usa sempre la vista Giorno; uscendo si torna a quella scelta. Su iPhone la
    /// vista Calendario non c'è (resta nella Dashboard): al suo posto la Lista.
    private var mode: TimetableMode {
        if isEditing { return .day }
        let chosen = model.preferences.timetableMode
        return TimetableMode.available.contains(chosen) ? chosen : .list
    }

    private var actions: TimetableActions {
        TimetableActions(
            open: { entry, day in detail = TimetableDetailRequest(entryID: entry.id, day: day) },
            edit: { entry in editor = TimetableEditorRequest(entry: entry) },
            duplicate: { entry in withAnimation(Motion.spatial) { _ = store.duplicate(entry) } },
            delete: { entry in deleting = entry },
            colorDay: { weekday in paletteWeekday = PaletteWeekday(weekday: weekday) },
            create: { weekday, start in editor = TimetableEditorRequest(weekday: weekday, start: start) },
            generate: { showingGenerator = true }
        )
    }

    var body: some View {
        PlatformNavigationStack {
            content
                .overlay {
                    if isEditing {
                        // Modalità temporanea: la barra degli strumenti vivace prende il posto
                        // della barra delle schede.
                        TimetableEditToolbar {
                            shiftingWeekday = ShiftRequest(weekday: selectedDay.timetableWeekday)
                        } addBreak: {
                            editor = TimetableEditorRequest(weekday: selectedDay.timetableWeekday, kind: .breakTime)
                        } done: {
                            setEditing(false)
                        }
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if store.draft != nil {
                        // Anche l'anteprima è una modalità temporanea, con la sua barra degli strumenti.
                        TimetableDraftToolbar { showingGenerator = true }
                            .padding(.bottom, 16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        // Le azioni per creare e modificare: il menu del pulsante d'azione flottante.
                        FABMenu(icon: "plus", label: "Aggiungi o modifica", items: fabItems)
                            .transition(.scale(scale: 0.4, anchor: .bottomTrailing).combined(with: .opacity))
                    }
                }
                .pageChrome(isEditing ? "Modifica orario" : "Orario",
                            subtitle: nil, style: .inline, jump: barJump) {
                    barActions
                }
                .sheet(item: $editor) { request in
                    TimetableEntryEditor(request: request)
                }
                .sheet(item: $detail) { request in
                    TimetableEntryDetail(request: request, hasPendingChanges: $detailHasPendingChanges) { entry in
                        // Il dettaglio si chiude e si apre l'editor.
                        Task {
                            try? await Task.sleep(for: .milliseconds(450))
                            editor = TimetableEditorRequest(entry: entry)
                        }
                    }
                }
                .sheet(item: $paletteWeekday) { request in
                    PaletteSeriesSheet(weekday: request.weekday)
                }
                .sheet(item: $shiftingWeekday) { request in
                    TimetableShiftSheet(startWeekday: request.weekday)
                }
                .sheet(isPresented: $showingGenerator) {
                    TimetableGeneratorSheet()
                }
                .sheet(isPresented: $showingHiddenTests) {
                    TimetableHiddenTestsView()
                }
                .sheet(isPresented: $pickingDate) {
                    M3DatePickerSheet(selection: selectedDay) { select($0) }
                }
                .m3Dialog("Eliminare «\(deleting?.displayTitle ?? "")»?",
                          isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                          stacked: true) {
                    guard let entry = deleting else { return [] }
                    var actions = [DialogAction(title: "Elimina solo questo", style: .destructive) {
                        withAnimation(Motion.spatial) { store.delete([entry.id]) }
                    }]
                    let others = store.sameNameEntries(as: entry)
                    if !others.isEmpty {
                        actions.append(DialogAction(title: "Elimina tutti gli eventi «\(entry.displayTitle)» (\(others.count + 1))",
                                                    style: .destructive) {
                            withAnimation(Motion.spatial) { store.delete(Set([entry.id] + others.map(\.id))) }
                        })
                    }
                    actions.append(.cancel())
                    return actions
                }
                .onAppear(perform: adjustInitialDay)
                .onChange(of: jumpVisible, initial: true) { _, visible in
                    guard showsJump != visible else { return }
                    withAnimation(Motion.spatial) { showsJump = visible }
                }
                .onChange(of: reselection) {
                    if mode != .day && !listAtTop {
                        // Con Liquid Glass in cima ci porta il sistema.
                        guard !ThemeStore.shared.liquidGlass else { return }
                        withAnimation(Motion.spatialSlow) { listScroll.scrollTo(edge: .top) }
                    } else {
                        select(defaultDay)
                    }
                }
                // Finito l'ultimo evento di oggi il giorno predefinito diventa il successivo.
                .task(id: defaultDayTick) { await waitForDefaultDayChange() }
                // Un widget ha aperto l'orario su un giorno.
                .onChange(of: model.openedLink) { consumeLink() }
                // Con una bozza in anteprima non si modifica l'orario.
                .onChange(of: store.draft == nil) { _, noDraft in if !noDraft { setEditing(false) } }
                .onChange(of: isEditing || store.draft != nil, initial: true) { _, hides in tabChrome?.hidesBar = hides }
                .onAppear {
                    isOnScreen = true
                    tabChrome?.hidesBar = isEditing || store.draft != nil
                    // La scheda è comparsa dopo il collegamento (cambio di scheda lento).
                    if pendingDetail != nil { schedulePendingDetail() }
                }
                .onDisappear {
                    isOnScreen = false
                    tabChrome?.hidesBar = false
                    pendingDetail = nil
                }
                // Sbloccata l'app (Face ID) o chiusa l'introduzione: il dettaglio in attesa.
                .onChange(of: appIsBlocked) { _, blocked in
                    if !blocked, pendingDetail != nil { schedulePendingDetail() }
                }
                #if DEBUG
                .task { await DebugTimetable.prepareIfRequested(model: model) }
                // Script di prova (`-BCWScript`): giorno dopo o prima, settimana dopo, modifica, vista.
                .debugAction("next") { select(selectedDay.adding(days: 1)) }
                .debugAction("prev") { select(selectedDay.adding(days: -1)) }
                // "Mostra in Dashboard" del menu.
                .debugAction("todashboard") { model.openedLink = .dashboard(selectedDay) }
                .debugAction("nextweek") { select(selectedDay.adding(days: 7)) }
                .debugAction("editing") { setEditing(!isEditing) }
                // Lista scorsa sotto la settimana e di nuovo in cima (sfondo della parte ferma, 4.1).
                .debugAction("scroll") { withAnimation(Motion.spatialSlow) { listScroll.scrollTo(y: 300) } }
                .debugAction("top") { withAnimation(Motion.spatialSlow) { listScroll.scrollTo(edge: .top) } }
                .debugAction("mode") {
                    withAnimation(Motion.spatial) { model.preferences.timetableMode = mode == .day ? .list : .day }
                }
                #endif
        }
    }

    /// All'apertura l'orario sceglie da solo il giorno (`defaultDay`), o quello chiesto da un widget.
    /// Dopo non lo cambia più da solo: se finisce l'ultimo evento mentre lo si guarda resta su oggi.
    private func adjustInitialDay() {
        guard !adjustedInitialDay else { return }
        adjustedInitialDay = true
        #if DEBUG
        // Per gli screenshot di sviluppo: `-BCWTimetableEditing YES` apre la modalità di modifica.
        if UserDefaults.standard.bool(forKey: "BCWTimetableEditing") { isEditing = true }
        // `-BCWTimetableSheet generator|hidden|date|editor|detail` apre il generatore, le verifiche
        // nascoste, il selettore della data, l'editor di un evento nuovo o il dettaglio del primo evento.
        switch UserDefaults.standard.string(forKey: "BCWTimetableSheet") {
        case "generator": showingGenerator = true
        case "shift": isEditing = true; shiftingWeekday = ShiftRequest(weekday: Date().timetableWeekday)
        case "hidden": showingHiddenTests = true
        case "date": pickingDate = true
        case "editor": editor = TimetableEditorRequest(weekday: Date().timetableWeekday)
        case "detail":
            let day = Date().adding(days: UserDefaults.standard.integer(forKey: "BCWTimetableDay")).startOfDay
            if let entry = store.entries(on: day).first(where: { !$0.isBreak }) {
                detail = TimetableDetailRequest(entryID: entry.id, day: day)
            }
        default: break
        }
        // `-BCWTimetableDay N` apre l'orario N giorni dopo oggi (come argomento solo valori positivi).
        if UserDefaults.standard.object(forKey: "BCWTimetableDay") != nil {
            selectedDay = Date().adding(days: UserDefaults.standard.integer(forKey: "BCWTimetableDay")).startOfDay
            return
        }
        #endif
        selectedDay = defaultDay
        if let link = model.openedLink, link.timetableDay.isTimetable {
            model.openedLink = nil
            selectedDay = (link.timetableDay.day ?? defaultDay).startOfDay
            openEventDetail(link)
        }
    }

    /// Il giorno predefinito dell'orario: oggi finché c'è un evento non ancora finito, poi il primo
    /// giorno successivo con eventi (`TimetableDefaultDay`, la stessa regola dei widget e della
    /// versione web). È il giorno di apertura e quello a cui riportano il pulsante accanto al giorno
    /// in grande (o nella barra) e un nuovo tocco sulla scheda Orario.
    private var defaultDay: Date {
        _ = defaultDayTick
        let now = Date()
        return TimetableDefaultDay.day(now: now, nowMinute: TimeOfDay.nowMinutes(of: now)) { day in
            store.entries(weekday: day.timetableWeekday, includingDraft: false)
                .filter { !$0.isBreak }
                .map { TimetableDefaultDay.Span(start: $0.start, end: $0.end) }
        }
    }

    /// Il pulsante che riporta al giorno predefinito si vede se il giorno scelto è un altro.
    private var jumpVisible: Bool {
        !selectedDay.isSameDay(as: defaultDay)
    }

    /// Nome del giorno predefinito sul pulsante che ci riporta: "Oggi", "Domani" o il giorno della
    /// settimana ("Lunedì").
    private func jumpTitle(_ day: Date) -> String {
        day.isToday || day.isTomorrow ? day.relativeDayName : day.it("EEEE").capitalizedFirst
    }

    /// Aspetta la fine dell'ultimo evento di oggi (se non è ancora finito), poi fa ricalcolare il
    /// giorno predefinito.
    private func waitForDefaultDayChange() async {
        let now = Date()
        let minute = TimeOfDay.nowMinutes(of: now)
        let ends = store.entries(weekday: now.timetableWeekday, includingDraft: false)
            .filter { !$0.isBreak && $0.end > minute }
            .map(\.end)
        guard let end = ends.max() else { return }
        try? await Task.sleep(for: .seconds(Double(end - minute) * 60 + 1))
        guard !Task.isCancelled else { return }
        defaultDayTick += 1
    }

    /// Apre il giorno chiesto da un widget (`bcw://orario?giorno=…`), dall'attività in diretta (anche il
    /// dettaglio dell'evento, `&evento=…`) o da "Mostra in Orario" della Dashboard; senza giorno quello
    /// predefinito. Con l'orario in vista cambia con la transizione, altrimenti senza animazioni: la scheda
    /// compare già sul giorno.
    private func consumeLink() {
        // Prima della prima comparsa il collegamento lo prende `adjustInitialDay`, che altrimenti
        // rimetterebbe il giorno predefinito.
        guard adjustedInitialDay, let link = model.openedLink, link.timetableDay.isTimetable else { return }
        model.openedLink = nil
        let target = (link.timetableDay.day ?? defaultDay).startOfDay
        if isOnScreen {
            if isEditing { setEditing(false) }
            select(target)
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isEditing = false
                selectedDay = target
                // Il giorno nuovo parte in cima (la Lista di prima poteva essere scorsa).
                listScroll.scrollTo(edge: .top)
            }
        }
        openEventDetail(link)
    }

    /// Il dettaglio dell'evento di `bcw://orario?giorno=…&evento=…` (tocco sull'attività in diretta con
    /// "Mostra l'evento"). Se l'evento non c'è più (eliminato, o di un altro account) resta solo il giorno.
    /// Un foglio dell'orario senza nulla in sospeso (selettore della data, verifiche nascoste, un altro
    /// dettaglio) lascia il posto al dettaglio; uno con qualcosa da non perdere (editor, generatore,
    /// "Sposta gli orari", colori, dettaglio con modifiche da applicare agli altri eventi) resta aperto e si
    /// apre solo il giorno.
    private func openEventDetail(_ link: DeepLink) {
        guard case let .timetableEvent(day, event) = link, let id = UUID(uuidString: event),
              let entry = store.entry(id: id) else { return }
        // L'attività unisce le ore uguali di seguito e porta l'evento della prima: oggi, se è in corso
        // un'ora successiva dello stesso gruppo, si apre quella.
        var shown = entry
        if !entry.isBreak, day.isToday {
            let now = TimeOfDay.nowMinutes(of: Date())
            if !(entry.start..<entry.end).contains(now),
               let current = store.entries(on: day).first(where: {
                   !$0.isBreak && $0.start > entry.start && $0.start <= now && now < $0.end
                       && $0.displayTitle == entry.displayTitle && $0.room == entry.room
               }) {
                shown = current
            }
        }
        let request = TimetableDetailRequest(entryID: shown.id, day: day.startOfDay)
        if editor != nil || paletteWeekday != nil || shiftingWeekday != nil || showingGenerator
            || (detail != nil && detailHasPendingChanges) {
            pendingDetail = nil
            return
        }
        showingHiddenTests = false
        pickingDate = false
        detail = nil
        pendingDetail = request
        schedulePendingDetail()
    }

    /// Sempre dopo un attimo: la scheda può essere appena diventata quella scelta (un foglio presentato
    /// nello stesso aggiornamento partirebbe da un controller non ancora nella finestra) e un foglio
    /// dell'orario appena chiuso deve finire di scendere.
    private func schedulePendingDetail(attempt: Int = 0) {
        let request = pendingDetail
        Task {
            try? await Task.sleep(for: .milliseconds(attempt == 0 ? 450 : 250))
            guard let request, pendingDetail?.id == request.id else { return }
            presentPendingDetail(attempt: attempt)
        }
    }

    /// Apre il dettaglio in attesa se si può: non sotto il blocco con Face ID o l'introduzione (lo apre lo
    /// sblocco), solo con l'orario in vista. Con un foglio di un'altra parte dell'app (cambio account, note
    /// di rilascio, BCW+, un foglio della Dashboard) iOS non presenterebbe il dettaglio: resta il giorno.
    private func presentPendingDetail(attempt: Int) {
        guard let request = pendingDetail, !appIsBlocked, isOnScreen else { return }
        switch PresentedSheet.state {
        case .closing where attempt < 4:
            // Un foglio sta ancora scendendo: si riprova tra poco.
            schedulePendingDetail(attempt: attempt + 1)
        case .none where detail == nil:
            pendingDetail = nil
            detail = request
        default:
            pendingDetail = nil
        }
    }

    private func setEditing(_ editing: Bool) {
        guard editing != isEditing else { return }
        withAnimation(Motion.spatial) { isEditing = editing }
    }

    /// Cambia il giorno scelto con la transizione ad asse condiviso, nel verso giusto.
    private func select(_ day: Date) {
        let day = day.startOfDay
        guard !day.isSameDay(as: selectedDay) else { return }
        swipe.go(day > selectedDay ? 1 : -1) { selectedDay = day }
    }

    private var daySelection: Binding<Date> {
        Binding { selectedDay } set: { select($0) }
    }

    // MARK: Barra

    /// Il pulsante del giorno predefinito ("Oggi", "Domani"…) c'è solo se il giorno scelto è un altro, come
    /// "Domani" nella Dashboard. Senza Liquid Glass (e sull'iPad largo) sta accanto al giorno in grande,
    /// come nella Dashboard; nella settimana dell'iPad, che non ha il giorno in grande, sta nella barra.
    /// Con Liquid Glass ha un vetro suo (`PageJump`).
    private var barJump: PageJump? {
        let regular = windowClass == .regular
        // La settimana (iPad largo, iPhone in orizzontale) non ha il giorno in grande.
        let week = (regular || phoneLandscape) && mode == .day
        guard showsJump && ((ThemeStore.shared.liquidGlass && !regular) || isEditing || week) else {
            return nil
        }
        let target = defaultDay
        return PageJump(title: jumpTitle(target), help: "Vai a \(jumpTitle(target).lowercased())", shortcut: "t") {
            select(target)
        }
    }

    @ViewBuilder
    private var barActions: some View {
        let wide = windowClass == .regular || phoneLandscape
        if !isEditing {
            // Passa all'altra vista: l'icona è quella della vista in cui si va.
            // Sull'iPad largo la vista Giorno mostra la settimana intera.
            let other: TimetableMode = mode == .day ? .list : .day
            let week = wide && showsWeek
            BarButton(other == .day ? (week ? "Vista Settimana" : "Vista Giorno") : "Vista Lista",
                      icon: other == .day ? (week ? "weekView" : "dayView") : "viewAgenda") {
                withAnimation(Motion.spatial) { model.preferences.timetableMode = other }
            }
            optionsMenu
                .help("Dashboard, verifiche e colori")
        }
    }

    /// Voci del menu del pulsante d'azione flottante.
    private var fabItems: [FABMenuItem] {
        [
            FABMenuItem(title: "Genera dalle lezioni", icon: "wand") { showingGenerator = true },
            FABMenuItem(title: "Modifica orario", icon: "edit") { setEditing(true) },
            FABMenuItem(title: "Nuovo intervallo", icon: "coffee") {
                editor = TimetableEditorRequest(weekday: selectedDay.timetableWeekday, kind: .breakTime)
            },
            FABMenuItem(title: "Nuovo evento", icon: "add") {
                editor = TimetableEditorRequest(weekday: selectedDay.timetableWeekday)
            },
        ]
    }

    private var optionsMenu: some View {
        BarMenu(icon: "moreH", label: "Opzioni dell'orario") {
            // Lo stesso giorno nella Dashboard (nella settimana dell'iPad il giorno scelto).
            MenuItem("Mostra in Dashboard", icon: "dashboard") {
                model.openedLink = .dashboard(selectedDay)
            }
            // La bozza in anteprima è una modalità temporanea: si esce con Applica o Scarta.
            .disabled(store.draft != nil)
            MenuDivider()
            // Cambia ciò che mostra la lista: sta con la scelta della vista.
            MenuItem("Mostra le verifiche", icon: "test", checked: model.preferences.timetableShowsTests) {
                model.preferences.timetableShowsTests.toggle()
            }
            MenuItem("Verifiche nascoste…", icon: "eyeOff") { showingHiddenTests = true }
            MenuDivider()
            MenuItem("Colora una giornata…", icon: "palette") {
                paletteWeekday = PaletteWeekday(weekday: selectedDay.timetableWeekday)
            }
            .disabled(store.timetable.isEmpty || store.draft != nil)
        }
    }

    // MARK: Contenuto

    @ViewBuilder
    private var content: some View {
        ZStack {
            if usesWideLayout {
                wideContent
                    .transition(.fadeThrough)
            } else {
                columnContent
                    .transition(.fadeThrough)
            }
        }
        // Sull'iPad largo: Lista affiancata alla settimana da 792 punti, settimana intera nella vista
        // Giorno da 700 (con il mese a lato da 1000). Il giorno scelto resta qui, sopra i rami.
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .widthAtLeast(700, isOn: $showsWeek)
        .widthAtLeast(1000, isOn: $weekSide)
        .animation(Motion.spatial, value: isEditing)
        .animation(Motion.spatial, value: store.draft == nil)
        .themedBackground()
        .onAppear {
            // Scorrendo di lato si passa al giorno prima o dopo (non durante la modifica).
            swipe.onSwipe = { direction in
                select(selectedDay.adding(days: direction))
            }
            swipe.isEnabled = !isEditing
        }
        .onChange(of: isEditing) { _, editing in swipe.isEnabled = !editing }
    }

    /// iPad largo: la Lista affiancata alla settimana o la settimana intera della vista Giorno.
    private var usesWideLayout: Bool {
        mode == .day ? showsWeek : isSplit
    }

    /// Telefono (e iPad stretto): in alto la settimana, ferma, con sotto bozza, modifica e avvisi;
    /// poi il giorno, che scorre anche sotto la parte ferma (`pinnedHeader`: con Liquid Glass sfocato dal
    /// sistema, senza la parte ferma passa su `surface-container` insieme alla barra superiore).
    private var columnContent: some View {
        ZStack {
            switch mode {
            case .list, .calendar:
                ScrollView {
                    dayList
                        .pagePadding()
                        .padding(.top, 4)
                        // Spazio per il pulsante d'azione flottante.
                        .padding(.bottom, Theme.bottomInset + 56)
                        .background { DaySwipeGesture(swipe: swipe) }
                }
                .modifier(ListScrollTracking(position: $listScroll, isAtTop: $listAtTop))
                .tracksPageScroll()
                .scrollDismissesKeyboard(.immediately)
                .transition(.fadeThrough)
            case .day:
                TimetableTimeline(days: [selectedDay], selectedDay: selectedDay, actions: actions, isEditing: isEditing,
                                  swipe: swipe)
                    .transition(.fadeThrough)
            }
        }
        .pinnedHeader {
            VStack(spacing: 0) {
                // Nella parte fissa: sotto, accanto alla timeline, la barra di sistema prendeva comunque quella.
                if ThemeStore.shared.liquidGlass && mode == .day {
                    stillScroll
                }
                // Alla stessa altezza della Dashboard: lì la barra di ricerca (Material, sul telefono) è
                // 4 punti più alta del titolo grande.
                CalendarBar(selectedDay: daySelection, pickDate: { pickingDate = true })
                    .padding(.top, ThemeStore.shared.liquidGlass || windowClass == .regular ? 0 : 4)
                floatingExtras(showsUnmatched: mode == .day)
            }
        }
    }

    /// Il giorno scelto nella Lista, con il cambio ad asse condiviso.
    private var dayList: some View {
        let target = defaultDay
        return DayPage(swipe: swipe, day: selectedDay) { day in
            TimetableDayList(content: TimetableDayContent(day: day, model: model), actions: actions,
                             jumpTitle: day.isSameDay(as: target) ? nil : jumpTitle(target),
                             jump: { select(target) })
                .equatable()
        }
    }

    /// Con Liquid Glass la barra di sistema segue il primo scorrimento che trova: questo, fermo, la
    /// tiene con il titolo grande (la vista Giorno parte già scorsa alla prima ora).
    private var stillScroll: some View {
        ScrollView { Color.clear.frame(height: 1) }
            .frame(height: 0)
            .scrollDisabled(true)
            .accessibilityHidden(true)
    }

    /// iPad largo, come l'Orario della versione web sugli schermi larghi.
    @ViewBuilder
    private var wideContent: some View {
        if mode == .day {
            weekContent
        } else {
            // Lista: a sinistra la settimana, ferma, e il riepilogo della settimana; a destra il giorno.
            HStack(alignment: .top, spacing: 0) {
                SplitSide(width: 380) {
                    CalendarBar(selectedDay: daySelection, horizontalPadding: 0, pickDate: { pickingDate = true })
                        .padding(.top, SplitMetrics.sideTop)
                } content: {
                    TimetableWeekOverview(selectedDay: selectedDay) { select($0) }
                        .equatable()
                }
                VStack(spacing: 0) {
                    floatingExtras(showsUnmatched: false, split: true)
                    ScrollView {
                        dayList
                            .splitMainPadding(maxWidth: 760, bottom: Theme.bottomInset + 56)
                            .background { DaySwipeGesture(swipe: swipe) }
                    }
                    .modifier(ListScrollTracking(position: $listScroll, isAtTop: $listAtTop))
                    .scrollDismissesKeyboard(.immediately)
                }
            }
        }
    }

    /// Vista Giorno sull'iPad largo: la settimana intera in una card, come un calendario Material
    /// sugli schermi larghi. Da 1000 punti a sinistra il mese e il riepilogo della settimana,
    /// altrimenti la settimana ferma in alto. La settimana cambia con le frecce, scorrendo sulla
    /// barra, dal mese, dal riepilogo o con "Oggi" (niente scorrimento di lato sulla griglia).
    @ViewBuilder
    private var weekContent: some View {
        if weekSide {
            HStack(alignment: .top, spacing: 0) {
                SplitSide(width: 320) {
                    CalendarBar(selectedDay: daySelection, showsMonth: true, horizontalPadding: 0,
                                pickDate: { pickingDate = true })
                        .padding(.top, SplitMetrics.sideTop)
                } content: {
                    TimetableWeekOverview(selectedDay: selectedDay) { select($0) }
                        .equatable()
                }
                VStack(spacing: 0) {
                    floatingExtras(showsUnmatched: false, split: true)
                    weekTimeline
                        .padding(.leading, SplitMetrics.mainLeading)
                        .padding(.trailing, gutter)
                        .padding(.top, store.draft == nil && !isEditing ? SplitMetrics.sideTop : 0)
                        .padding(.bottom, 12)
                }
            }
        } else {
            // Sull'iPhone in orizzontale, così basso, della settimana restano il periodo e le frecce: i
            // giorni si scelgono dalle intestazioni delle colonne.
            VStack(spacing: 0) {
                CalendarBar(selectedDay: daySelection, showsDays: !phoneLandscape, pickDate: { pickingDate = true })
                floatingExtras(showsUnmatched: false)
                weekTimeline
                    .padding(.horizontal, gutter)
                    .padding(.bottom, phoneLandscape ? 8 : 12)
            }
        }
    }

    /// Le colonne dei giorni della settimana scelta (le verifiche senza lezione le mostra la griglia).
    private var weekTimeline: some View {
        // Con Liquid Glass il titolo della pagina è fermo sull'iPad largo (`pageChrome`): non serve
        // lo scorrimento fermo della vista Giorno del telefono.
        let days = weekDays
        return DayPage(swipe: swipe, day: selectedDay.startOfWeek) { _ in
            TimetableTimeline(days: days, selectedDay: selectedDay, onSelectDay: { select($0) }, actions: actions,
                              isEditing: isEditing, hourHeight: phoneLandscape ? PhoneLandscape.hourHeight : 52)
        }
        .padding(.top, 4)
        .background(Theme.surfaceContainerLow, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .clipShape(.rect(cornerRadius: Theme.radii.xl, style: .continuous))
    }

    /// Lunedì–venerdì della settimana scelta, più sabato e domenica se scelti o con eventi (come la
    /// versione web).
    private var weekDays: [Date] {
        let monday = selectedDay.startOfWeek
        return (0..<7).compactMap { offset in
            let day = monday.adding(days: offset)
            let keep = offset < 5 || day.isSameDay(as: selectedDay) || !store.entries(on: day).isEmpty
            return keep ? day : nil
        }
    }

    /// Sotto la settimana: bozza in anteprima, modifica dell'orario e, nella vista Giorno del
    /// telefono, le verifiche senza lezione in orario (nella settimana dell'iPad le mostra la griglia).
    /// `split`: nella colonna principale di una pagina affiancata.
    @ViewBuilder
    private func floatingExtras(showsUnmatched: Bool, split: Bool = false) -> some View {
        let unmatched = showsUnmatched ? TimetableDayContent(day: selectedDay, model: model).unmatchedTests : []
        if store.draft != nil || isEditing || !unmatched.isEmpty {
            VStack(spacing: 10) {
                if store.draft != nil {
                    TimetableDraftHeader()
                }
                if isEditing {
                    TimetableEditBar(multipleDays: (windowClass == .regular || phoneLandscape) && showsWeek)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if !unmatched.isEmpty {
                    HStack(spacing: 8) {
                        Icon("alertTriangle", size: 18)
                        Text(unmatched.count == 1 ? "1 verifica senza lezione in orario: \(unmatched[0].title)"
                             : "\(unmatched.count) verifiche senza lezione in orario")
                            .font(.m3(13, weight: 550))
                            .lineLimit(2)
                    }
                    .foregroundStyle(Theme.onFairContainer)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.fairContainer, in: .rect(cornerRadius: 20, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, split ? SplitMetrics.mainLeading : gutter)
            .padding(.trailing, gutter)
            .padding(.top, split ? SplitMetrics.sideTop : 0)
            .padding(.bottom, 12)
        }
    }

}

#if DEBUG
/// Per gli screenshot di sviluppo: `-BCWTimetableDemo YES` crea l'orario della demo dalle
/// lezioni (se è vuoto), con un intervallo, note, una verifica e una palette;
/// `-BCWTimetableDraft YES` mostra invece la bozza generata in anteprima.
enum DebugTimetable {
    static func prepareIfRequested(model: AppModel) async {
        await prepareTable(model: model)
        fillTodayIfRequested(model: model)
        // Le verifiche arrivano con l'agenda, che può non essere ancora pronta.
        for _ in 0..<20 where model.agenda.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
        hideTestsIfRequested(model: model)
    }

    private static func hideTestsIfRequested(model: AppModel) {
        let defaults = UserDefaults.standard
        let store = model.timetable
        // `-BCWHideTests YES`: una regola (il docente della prima verifica) e una verifica nascosta a mano.
        if model.isDemo, defaults.bool(forKey: "BCWHideTests") {
            let tests = model.agenda.filter { $0.kind == .test }.sorted { $0.begin < $1.begin }
            var rules = TestHidingRules()
            if let teacher = tests.first(where: { !$0.authorName.isEmpty })?.authorName { rules.teachers = [teacher] }
            store.setTestRules(rules)
            if let other = tests.first(where: { store.hiddenReason(for: $0, unmatched: false) == nil && $0.begin > Date() }) {
                store.setTestHidden(true, test: other)
            }
        }
    }

    private static func prepareTable(model: AppModel) async {
        let defaults = UserDefaults.standard
        let wantsTable = defaults.bool(forKey: "BCWTimetableDemo")
        let wantsDraft = defaults.bool(forKey: "BCWTimetableDraft")
        guard model.isDemo, wantsTable || wantsDraft else { return }
        let store = model.timetable
        guard store.timetable.isEmpty, store.draft == nil else { return }
        var settings = GenerationSettings()
        settings.breaks = [.init(start: 10 * 60 + 50, duration: 10)]
        let range = TimetableGenerator.range(for: settings)
        guard let lessons = try? await model.fetchLessons(from: range.from, to: range.to) else { return }
        let result = TimetableGenerator.generate(from: lessons, settings: settings)
        store.draft = TimetableDraft(entries: store.alignment == .automatic
                                        ? result.entries.flatMap { $0.alignedPieces() } : result.entries, settings: settings, analyzedDays: result.analyzedDays,
                                     from: range.from, to: range.to)
        guard wantsTable else { return }
        store.applyDraft(replacing: true)
        // Un po' di varietà: due eventi contemporanei, una nota, una verifica a mano, una palette.
        if let first = store.entries(weekday: 1).first(where: { !$0.isBreak }) {
            store.setNote("Portare il libro di testo", for: first, scope: .everyWeek)
            var parallel = TimetableEntry(weekday: 1, start: first.start + 30, end: first.start + 90,
                                          title: "Sportello di fisica", room: "Lab 2")
            parallel.color = .pastel(5)
            store.add([parallel])
        }
        if let wednesday = store.entries(weekday: 3).filter({ !$0.isBreak }).last {
            store.setTest(true, for: wednesday, scope: .everyWeek)
        }
        let thursday = store.entries(weekday: 4).filter { !$0.isBreak }.map(\.id)
        store.applyPalette("builtin.lagoon", to: thursday)
    }

    /// `-BCWTimetableToday YES` (demo): se oggi non ha eventi (fine settimana) prende quelli del
    /// lunedì, per provare la giornata in corso e la card "Adesso" a qualsiasi giorno.
    private static func fillTodayIfRequested(model: AppModel) {
        let store = model.timetable
        let today = Date().timetableWeekday
        guard model.isDemo, UserDefaults.standard.bool(forKey: "BCWTimetableToday"),
              store.draft == nil, store.entries(weekday: today, includingDraft: false).isEmpty else { return }
        for entry in store.entries(weekday: 1, includingDraft: false) where entry.title != "Sportello di fisica" {
            _ = store.duplicate(entry, to: today)
        }
    }
}
#endif

#if DEBUG
/// Autotest del backup (solo sviluppo): `-BCWTimetableSelfTest YES` esporta un orario completo
/// (colori, palette, note, verifiche, file), lo importa su un orario diverso e controlla che il
/// risultato sia identico all'originale, file compresi; controlla anche che i file non validi
/// vengano rifiutati senza toccare l'orario. Stampa `BCW-SELFTEST` con l'esito ed esce.
enum TimetableSelfTest {
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "BCWTimetableSelfTest") else { return }
        var failures: [String] = []
        func check(_ condition: Bool, _ message: String) { if !condition { failures.append(message) } }

        let ownerA = "selftest-a-\(UUID().uuidString)"
        let ownerB = "selftest-b-\(UUID().uuidString)"
        defer {
            TimetableStore.removeData(owner: ownerA)
            TimetableStore.removeData(owner: ownerB)
        }

        // Orario di partenza, con tutto ciò che un backup deve conservare.
        let source = TimetableStore()
        source.load(owner: ownerA)
        let monday = Date().startOfWeek
        var math = TimetableEntry(weekday: 1, start: 8 * 60, end: 9 * 60, title: "Matematica", subjectId: 103,
                                  teacher: "Rossi Giorgio", room: "2B", color: .pastel(3), note: "Calcolatrice")
        let math2 = TimetableEntry(weekday: 1, start: 9 * 60, end: 10 * 60, title: "Matematica", subjectId: 103)
        let pause = TimetableEntry(weekday: 1, start: 9 * 60 + 50, end: 10 * 60, kind: .breakTime, title: "Intervallo",
                                   color: .custom(0x123456))
        let free = TimetableEntry(weekday: 3, start: 8 * 60 + 52, end: 9 * 60 + 47, title: "Inglese", color: .custom(0xABCDEF))
        math.isWeeklyTest = true
        source.add([math, math2, pause, free])
        source.savePalette(ColorPalette(id: "custom-1", name: "Mia", colors: [0x111111, 0x999999, 0xFFFFFF]))
        source.applyPalette("custom-1", to: [math.id, math2.id])
        source.saveCustomColor(0x445566)
        source.setNote("Interrogazione", for: math, scope: .day(monday))
        source.setTest(false, for: math, scope: .day(monday.adding(days: 7)))
        source.setTestHidden(true, eventID: 4242)
        source.setAlignment(.free)
        var generation = GenerationSettings()
        generation.hourLength = 55
        generation.breaks = [.init(start: 10 * 60 + 50, duration: 10)]
        source.setGeneration(generation)
        let weeklyFile = Data("file settimanale".utf8)
        let dayFile = Data((0..<4096).map { UInt8($0 % 251) })
        do {
            try source.attach(data: weeklyFile, name: "appunti.txt", to: source.entry(id: math.id)!, scope: .everyWeek)
            try source.attach(data: dayFile, name: "foto.jpg", to: source.entry(id: math.id)!, scope: .day(monday))
        } catch {
            failures.append("allegati: \(error)")
        }

        // Orario di destinazione diverso, con un suo file: dopo l'importazione deve sparire.
        let target = TimetableStore()
        target.load(owner: ownerB)
        let old = TimetableEntry(weekday: 2, start: 11 * 60, end: 12 * 60, title: "Vecchia")
        target.add([old])
        try? target.attach(data: Data("vecchio".utf8), name: "vecchio.txt", to: old, scope: .everyWeek)
        let oldFiles = (try? FileManager.default.contentsOfDirectory(atPath: target.filesDirectory!.path)) ?? []
        check(oldFiles.count == 1, "il file del vecchio orario non c'è")
        let before = target.timetable

        // File non validi: rifiutati, orario intatto.
        for (data, label) in [(Data("{}".utf8), "json vuoto"), (Data("non json".utf8), "testo"),
                              (Data(#"{"format":"com.bcw.timetable-backup","version":99}"#.utf8), "versione futura")] {
            do {
                _ = try TimetableStore.readBackup(data)
                failures.append("\(label) accettato")
            } catch {}
        }
        check(target.timetable == before, "un file non valido ha cambiato l'orario")

        // Esportazione e importazione.
        do {
            let data = try source.makeBackup()
            let backup = try TimetableStore.readBackup(data)
            check(backup.files.count == 2, "il backup ha \(backup.files.count) file invece di 2")
            try target.restore(backup)
            check(target.timetable == source.timetable, "l'orario importato è diverso dall'originale")
            for attachment in source.timetable.referencedFiles {
                let a = try? Data(contentsOf: source.filesDirectory!.appendingPathComponent(attachment))
                let b = try? Data(contentsOf: target.filesDirectory!.appendingPathComponent(attachment))
                check(a != nil && a == b, "file \(attachment) diverso dopo l'importazione")
            }
            let files = Set((try? FileManager.default.contentsOfDirectory(atPath: target.filesDirectory!.path)) ?? [])
            check(files == source.timetable.referencedFiles, "file in più o in meno dopo l'importazione: \(files)")

            // Rileggendo dal disco (come al prossimo avvio) è ancora tutto uguale.
            let reloaded = TimetableStore()
            reloaded.load(owner: ownerB)
            check(reloaded.timetable == source.timetable, "l'orario salvato su disco è diverso dopo il riavvio")
            check(reloaded.entries(weekday: 1).count == 3, "indice dei giorni non ricostruito")
            check(reloaded.isManualTest(reloaded.entry(id: math.id)!, on: monday), "verifica settimanale persa")
            check(!reloaded.isManualTest(reloaded.entry(id: math.id)!, on: monday.adding(days: 7)), "eccezione del giorno persa")
            check(reloaded.occurrence(math.id, on: monday).note == "Interrogazione", "nota del giorno persa")
            check(reloaded.isTestHidden(4242), "verifica nascosta persa")
            check(reloaded.alignment == .free, "allineamento perso")
            check(reloaded.timetable.generation.hourLength == 55, "impostazioni di generazione perse")
            check(reloaded.entry(id: free.id)?.start == 8 * 60 + 52, "orario libero cambiato")

            // Esportando di nuovo l'orario importato si ottiene lo stesso contenuto.
            let again = try TimetableStore.readBackup(try reloaded.makeBackup())
            check(again.timetable == backup.timetable, "seconda esportazione diversa")
        } catch {
            failures.append("esportazione/importazione: \(error)")
        }

        // Rimuovendo un allegato il file si cancella solo quando nessuno lo usa più.
        if let entry = target.entry(id: math.id), let attachment = entry.attachments.first {
            target.removeAttachment(attachment, from: entry, scope: .everyWeek)
            check(!FileManager.default.fileExists(atPath: target.url(for: attachment)!.path), "file non più usato non cancellato")
        }

        // Modifiche applicate a tutti gli eventi con lo stesso nome.
        let ownerC = "selftest-c-\(UUID().uuidString)"
        defer { TimetableStore.removeData(owner: ownerC) }
        let shared = TimetableStore()
        shared.load(owner: ownerC)
        let a = TimetableEntry(weekday: 1, start: 8 * 60, end: 9 * 60, title: "Fisica")
        let b = TimetableEntry(weekday: 4, start: 10 * 60, end: 11 * 60, title: " fisica ")
        let c = TimetableEntry(weekday: 4, start: 11 * 60, end: 12 * 60, title: "Chimica")
        shared.add([a, b, c])
        shared.setNote("Laboratorio", for: a, scope: .allSameName)
        shared.setTest(true, for: a, scope: .allSameName)
        try? shared.attach(data: Data("x".utf8), name: "x.txt", to: a, scope: .allSameName)
        check(shared.entry(id: b.id)?.note == "Laboratorio" && shared.entry(id: c.id)?.note == "",
              "nota non applicata solo agli eventi con lo stesso nome")
        check(shared.entry(id: b.id)?.isWeeklyTest == true && shared.entry(id: c.id)?.isWeeklyTest == false,
              "verifica non applicata solo agli eventi con lo stesso nome")
        check(shared.entry(id: b.id)?.attachments.count == 1, "file non allegato agli eventi con lo stesso nome")
        if let file = shared.entry(id: a.id)?.attachments.first {
            shared.removeAttachment(file, from: a, scope: .everyWeek)
            check(FileManager.default.fileExists(atPath: shared.url(for: file)!.path), "file condiviso cancellato troppo presto")
            shared.removeAttachment(file, from: shared.entry(id: b.id)!, scope: .allSameName)
            check(!FileManager.default.fileExists(atPath: shared.url(for: file)!.path), "file condiviso non cancellato")
        }
        var renamed = shared.entry(id: a.id)!
        renamed.title = "Fisica e laboratorio"
        renamed.color = .pastel(2)
        shared.save(renamed, propagatingFrom: shared.entry(id: a.id))
        check(shared.entry(id: b.id)?.title == "Fisica e laboratorio" && shared.entry(id: b.id)?.color == .pastel(2),
              "modifica dell'editor non applicata agli altri eventi")
        check(shared.entry(id: c.id)?.title == "Chimica", "modifica applicata a un evento diverso")

        // Generazione: due ore di fila, una supplenza isolata ignorata.
        let lessonsJSON = (0..<4).flatMap { week -> [[String: Any]] in
            let day = CVDate.dayKey(Date().startOfWeek.adding(days: -7 * (week + 1)))
            var lessons: [[String: Any]] = [
                ["evtDate": day, "evtHPos": 1, "evtDuration": 2, "subjectId": 1, "subjectDesc": "MATEMATICA"],
                ["evtDate": day, "evtHPos": 3, "evtDuration": 1, "subjectId": 2, "subjectDesc": "STORIA"],
            ]
            if week == 0 { lessons[1]["subjectId"] = 3; lessons[1]["subjectDesc"] = "SUPPLENZA" }
            return lessons
        }
        if let data = try? JSONSerialization.data(withJSONObject: ["lessons": lessonsJSON]),
           let lessons = try? JSONDecoder().decode(LessonsResponse.self, from: data).lessons {
            let generated = TimetableGenerator.generate(from: lessons, settings: GenerationSettings()).entries
            check(generated.map(\.title) == ["Matematica", "Matematica", "Storia"], "generazione: \(generated.map(\.title))")
            check(generated.map(\.start) == [480, 540, 600] && generated.allSatisfy { $0.weekday == 1 },
                  "generazione: orari \(generated.map(\.start))")
            let layout = TimetableLayout(entries: generated)
            check(layout.clusters.count == 2 && layout.clusters[0].blocks[0].block.entries.count == 2,
                  "le due ore di matematica non formano un gruppo")
        } else {
            failures.append("lezioni di prova non decodificate")
        }

        // Bozza con ore da 50 minuti dalle 8:10: applicandola l'orario passa all'allineamento libero e tiene
        // gli orari esatti; con ore allineate resta automatico.
        if let data = try? JSONSerialization.data(withJSONObject: ["lessons": lessonsJSON]),
           let lessons = try? JSONDecoder().decode(LessonsResponse.self, from: data).lessons {
            var odd = GenerationSettings()
            odd.firstHourStart = 8 * 60 + 10
            odd.hourLength = 50
            for (settings, expectsFree) in [(odd, true), (GenerationSettings(), false)] {
                let ownerG = "selftest-g-\(UUID().uuidString)"
                defer { TimetableStore.removeData(owner: ownerG) }
                let drafting = TimetableStore()
                drafting.load(owner: ownerG)
                check(drafting.alignment == .automatic, "bozza: l'orario nuovo non parte con l'allineamento automatico")
                let entries = TimetableGenerator.generate(from: lessons, settings: settings).entries
                drafting.draft = TimetableDraft(entries: entries, settings: settings, analyzedDays: 1, from: Date(), to: Date())
                check(drafting.draftNeedsFreeAlignment == expectsFree, "bozza: allineamento libero richiesto sbagliato")
                drafting.applyDraft(replacing: true)
                check(drafting.alignment == (expectsFree ? .free : .automatic),
                      "bozza: allineamento dopo l'applicazione \(drafting.alignment)")
                check(drafting.entries(weekday: 1, includingDraft: false).map(\.start) == entries.filter { $0.weekday == 1 }.map(\.start),
                      "bozza: orari cambiati applicandola")
            }
        }

        // Passaggio dall'allineamento libero all'automatico.
        let ownerD = "selftest-d-\(UUID().uuidString)"
        defer { TimetableStore.removeData(owner: ownerD) }
        let align = TimetableStore()
        align.load(owner: ownerD)
        align.setAlignment(.free)
        let long = TimetableEntry(weekday: 2, start: 10 * 60, end: 12 * 60 + 30, title: "Laboratorio", note: "Camice")
        let odd = TimetableEntry(weekday: 2, start: 8 * 60 + 52, end: 9 * 60 + 47, title: "Inglese")
        let chainA = TimetableEntry(weekday: 3, start: 8 * 60, end: 8 * 60 + 50, title: "Arte")
        let chainB = TimetableEntry(weekday: 3, start: 8 * 60 + 50, end: 9 * 60 + 40, title: "Storia")
        let pause2 = TimetableEntry(weekday: 3, start: 9 * 60 + 35, end: 9 * 60 + 45, kind: .breakTime, title: "Intervallo")
        let fine = TimetableEntry(weekday: 4, start: 9 * 60, end: 10 * 60, title: "Fisica")
        align.add([long, odd, chainA, chainB, pause2, fine])
        align.setNote("Interrogazione", for: long, scope: .day(Date().startOfWeek.adding(days: 1)))
        check(Set(align.unalignedEntries.map(\.id)) == [long.id, odd.id, chainA.id, chainB.id],
              "eventi non allineati: \(align.unalignedEntries.map(\.title))")
        align.setAlignment(.automatic)
        let lab = align.entries(weekday: 2, includingDraft: false).filter { $0.title == "Laboratorio" }
        check(lab.map(\.start) == [600, 660, 720] && lab.map(\.end) == [660, 720, 750], "evento lungo non diviso: \(lab.map(\.timeRange))")
        check(lab.first?.id == long.id && lab.first?.note == "Camice" && lab.dropFirst().allSatisfy { $0.note.isEmpty },
              "nota non rimasta sul primo pezzo")
        check(align.occurrence(long.id, on: Date().startOfWeek.adding(days: 1)).note == "Interrogazione",
              "modifica del giorno persa dividendo")
        let aligned = align.entry(id: odd.id)
        check(aligned?.start == 540 && aligned?.end == 600, "evento libero non allineato")
        let arte = align.entry(id: chainA.id), storia = align.entry(id: chainB.id)
        check(arte?.end == storia?.start && arte?.isAutoAligned == true && storia?.isAutoAligned == true,
              "eventi di seguito non più di seguito: \(arte?.timeRange ?? "") \(storia?.timeRange ?? "")")
        check(align.entry(id: pause2.id)?.start == 9 * 60 + 35, "intervallo spostato dall'allineamento")
        check(align.entry(id: fine.id)?.start == 9 * 60, "evento già allineato cambiato")
        check(align.unalignedEntries.isEmpty, "restano eventi non allineati")
        check(TimetableLayout(entries: lab).clusters.first?.blocks.first?.block.entries.count == 3,
              "i pezzi dell'evento lungo non formano un gruppo")

        // Spostare più eventi di alcuni minuti (Modifica orario): ciascuno il suo, stessa durata, dentro la giornata.
        let ownerShift = "selftest-shift-\(UUID().uuidString)"
        defer { TimetableStore.removeData(owner: ownerShift) }
        let moving = TimetableStore()
        moving.load(owner: ownerShift)
        let early = TimetableEntry(weekday: 1, start: 3, end: 63, title: "Presto")
        let late = TimetableEntry(weekday: 2, start: 23 * 60, end: 23 * 60 + 30, title: "Tardi")
        let stay = TimetableEntry(weekday: 2, start: 8 * 60, end: 9 * 60, title: "Ferma")
        let recess = TimetableEntry(weekday: 2, start: 10 * 60, end: 10 * 60 + 10, kind: .breakTime, title: "Intervallo")
        moving.add([early, late, stay, recess])
        moving.setAlignment(.automatic)
        let keepAuto = moving.alignment
        moving.shift([stay.id: 0])
        check(moving.alignment == keepAuto && moving.entry(id: stay.id)?.start == 8 * 60, "spostamento di 0 minuti")
        moving.shift([early.id: -10, late.id: 60, recess.id: 5], freeAlignment: true)
        check(moving.alignment == .free, "spostamento: allineamento libero non impostato")
        check(moving.entry(id: early.id)?.start == 0 && moving.entry(id: early.id)?.duration == 60, "spostamento oltre l'inizio del giorno")
        check(moving.entry(id: late.id)?.end == 24 * 60 && moving.entry(id: late.id)?.duration == 30, "spostamento oltre la fine del giorno")
        check(moving.entry(id: recess.id)?.start == 10 * 60 + 5 && moving.entry(id: recess.id)?.end == 10 * 60 + 15, "intervallo spostato")
        check(moving.entry(id: stay.id)?.start == 8 * 60, "evento non scelto spostato")

        // Simulatore della media: voti ipotetici insieme a quelli veri, nel periodo indicato.
        if let seven = Grade.hypothetical(.init(subjectId: 1, subjectName: "Fisica", value: 7, weight: 1), position: 1, periodName: "Primo"),
           let five = Grade.hypothetical(.init(subjectId: 2, subjectName: "Storia", value: 5, weight: 1), position: 2, periodName: "Secondo") {
            let book = GradeBook(grades: [seven, five], periods: [])
            let tried = [HypotheticalGrade(subjectId: 1, subjectName: "Fisica", value: 9, weight: 1),
                         HypotheticalGrade(subjectId: 3, subjectName: "Arte", value: 10, weight: 1)]
            let simulated = book.adding(tried, position: 2, periodName: "Secondo")
            check(book.average() == 6 && simulated.average() == 7.75, "simulatore: media generale \(simulated.average() ?? 0)")
            check(simulated.average(period: 1) == 7 && simulated.average(period: 2) == 8, "simulatore: media del periodo")
            check(book.grades.count == 2 && simulated.grades.count == 4 && Set(simulated.grades.map(\.id)).count == 4,
                  "simulatore: voti aggiunti al libretto originale o con lo stesso id")
            var averages = book
            averages.mode = .subjectAverages
            // Fisica (7 e 9) 8, Storia 5, Arte 10.
            check(abs((averages.adding(tried, position: 2, periodName: "Secondo").average() ?? 0) - 23.0 / 3) < 0.001,
                  "simulatore: media delle medie per materia")
            // Andamento con la media delle medie (4.1.2): l'ultimo punto è la media delle medie, non quella
            // di tutti i voti (31 / 4).
            let trend = averages.adding(tried, position: 2, periodName: "Secondo").runningAverage()
            check(abs((trend.last?.value ?? 0) - 23.0 / 3) < 0.001, "andamento: media delle medie per materia")
        } else {
            failures.append("simulatore: voti di prova non decodificati")
        }

        // Viste Lista e Calendario: un intervallo tra due eventi uguali di seguito li separa.
        let first = TimetableEntry(weekday: 1, start: 8 * 60, end: 9 * 60, title: "Matematica")
        let second = TimetableEntry(weekday: 1, start: 9 * 60, end: 10 * 60, title: "Matematica")
        let third = TimetableEntry(weekday: 1, start: 10 * 60, end: 11 * 60, title: "Matematica")
        for (pause, label) in [(TimetableEntry(weekday: 1, start: 9 * 60, end: 9 * 60 + 10, kind: .breakTime, title: "Intervallo"), "alle 9:00"),
                               (TimetableEntry(weekday: 1, start: 8 * 60 + 50, end: 9 * 60, kind: .breakTime, title: "Intervallo"), "alle 8:50")] {
            let entries = [first, second, third, pause]
            let order = TimetableLayout(entries: entries, splitAtBreaks: true).listItems.map { item -> String in
                switch item {
                case let .cluster(cluster): cluster.blocks.map { $0.block.entries.map { TimeOfDay.string($0.start) }.joined(separator: "+") }.joined()
                case .pause: "intervallo"
                case .gap: "libero"
                }
            }
            check(order == ["08:00", "intervallo", "09:00+10:00"], "lista con intervallo \(label): \(order)")
            check(TimetableLayout(entries: entries).clusters.first?.blocks.first?.block.entries.count == 3,
                  "vista Giorno: gruppo diviso dall'intervallo \(label)")
        }
        // Un intervallo dentro una lezione (non sul passaggio) non divide il gruppo.
        let inside = TimetableEntry(weekday: 1, start: 9 * 60 + 20, end: 9 * 60 + 30, kind: .breakTime, title: "Intervallo")
        let insideOrder = TimetableLayout(entries: [first, second, inside], splitAtBreaks: true).listItems.count
        check(insideOrder == 2, "intervallo dentro una lezione: \(insideOrder) righe")

        // Verifiche nascoste: a mano, dalle regole, mostrate a mano nonostante le regole.
        let ownerE = "selftest-e-\(UUID().uuidString)"
        defer { TimetableStore.removeData(owner: ownerE) }
        let hiding = TimetableStore()
        hiding.load(owner: ownerE)
        let saturday = Date().startOfWeek.adding(days: 5)
        let testsJSON: [[String: Any]] = [
            ["evtId": 1, "evtCode": "AGNT", "evtDatetimeBegin": CVDate.dayKey(Date().startOfWeek.adding(days: 1)) + "T10:00:00",
             "authorName": "ROSSI GIORGIO", "subjectDesc": "MATEMATICA", "notes": "Verifica scritta"],
            ["evtId": 2, "evtCode": "AGNT", "evtDatetimeBegin": CVDate.dayKey(saturday),
             "authorName": "BIANCHI LAURA", "subjectDesc": "LATINO", "notes": "Verifica di recupero"],
            ["evtId": 3, "evtCode": "AGNT", "evtDatetimeBegin": CVDate.dayKey(Date().startOfWeek.adding(days: 2)) + "T10:00:00",
             "authorName": "VERDI ANDREA", "subjectDesc": "STORIA", "notes": "Interrogazione"],
        ]
        if let data = try? JSONSerialization.data(withJSONObject: testsJSON),
           let tests = try? JSONDecoder().decode([AgendaEvent].self, from: data), tests.count == 3 {
            let (rossi, sabato, verdi) = (tests[0], tests[1], tests[2])
            check(tests.allSatisfy { hiding.hiddenReason(for: $0, unmatched: false) == nil }, "verifiche nascoste senza regole")
            var rules = TestHidingRules()
            rules.teachers = [rossi.authorName]
            rules.weekdays = [6]
            hiding.setTestRules(rules)
            check(hiding.hiddenReason(for: rossi, unmatched: false) == .rule("Docente: \(rossi.authorName)"), "regola del docente")
            check(hiding.hiddenReason(for: sabato, unmatched: false) != nil, "regola del giorno")
            check(hiding.hiddenReason(for: verdi, unmatched: false) == nil, "verifica nascosta da nessuna regola")
            hiding.setTestHidden(false, test: rossi)
            check(hiding.hiddenReason(for: rossi, unmatched: false) == nil, "verifica non mostrata nonostante la regola")
            hiding.setTestHidden(true, test: rossi)
            check(hiding.hiddenReason(for: rossi, unmatched: false) == .rule("Docente: \(rossi.authorName)")
                  && !hiding.isTestHidden(rossi.id), "verifica non restituita alla regola")
            hiding.setTestHidden(true, test: verdi)
            check(hiding.hiddenReason(for: verdi, unmatched: false) == .manual, "verifica nascosta a mano")
            rules.weekdays = []
            rules.keywords = ["recupero"]
            rules.unmatched = true
            hiding.setTestRules(rules)
            check(hiding.hiddenReason(for: sabato, unmatched: false) == .rule("Contiene «recupero»"), "regola delle parole")
            check(hiding.hiddenReason(for: verdi, unmatched: true) == .manual, "a mano prima delle regole")
            if let backup = try? TimetableStore.readBackup(hiding.makeBackup()) {
                check(backup.timetable.testRules == rules, "regole perse nel backup")
            } else {
                failures.append("backup delle regole non riuscito")
            }
        } else {
            failures.append("verifiche di prova non decodificate")
        }

        classTimetableChecks(check: check, failures: &failures)

        print(failures.isEmpty ? "BCW-SELFTEST PASS" : "BCW-SELFTEST FAIL\n- " + failures.joined(separator: "\n- "))
        exit(failures.isEmpty ? 0 : 1)
    }

    /// Orari di Class Timetable (4.1): il file d'esempio dell'utente (ZIP con `Events.xml`), una property
    /// list senza ZIP, un file che non è un orario e l'importazione (con l'allineamento libero se serve).
    private static func classTimetableChecks(check: (Bool, String) -> Void, failures: inout [String]) {
        guard let sample = Data(base64Encoded: classTimetableSample),
              let file = try? ClassTimetableFile.read(sample) else {
            failures.append("file di Class Timetable d'esempio non letto")
            return
        }
        check(file.events.count == 30 && file.weeks == 1, "Class Timetable: lezioni o settimane sbagliate")
        check(file.colors.count == 13, "Class Timetable: colori mancanti")
        check(file.color(for: "Informatica") == 0xEB5049, "Class Timetable: colore di Informatica sbagliato")
        let monday = file.entries(week: 0, includingColors: true).filter { $0.weekday == 1 }
        check(monday.map(\.title) == ["Scienze", "Fisica", "Fisica", "Epica", "Grammatica", "Matematica"]
              && monday.map(\.start) == [480, 540, 600, 660, 720, 780] && monday.allSatisfy { $0.duration == 60 },
              "Class Timetable: lunedì sbagliato")
        let friday = file.entries(week: 0, includingColors: false).filter { $0.weekday == 5 }
        check(friday.last?.title == "Religione" && friday.last?.start == 13 * 60 && friday.allSatisfy { $0.color == nil },
              "Class Timetable: venerdì sbagliato o colori non ignorati")
        check(file.entries(week: 0, includingColors: true).allSatisfy { if case .custom = $0.color { true } else { false } },
              "Class Timetable: colori non importati")

        // Le versioni vecchie salvano la property list senza ZIP, anche con orari non allineati.
        let plain: [String: Any] = [
            "Settings": ["NumberOfWeeks": 2, "ColorSettings": ["Storia": [1.0, 0.5, 0.0]]],
            "WeekEvents": [["dayNum": 5, "weekNum": 1, "time": 8 * 3600 + 600, "endTime": 9 * 3600, "title": "Storia",
                            "info": "Aula 12"]],
        ]
        if let data = try? PropertyListSerialization.data(fromPropertyList: plain, format: .xml, options: 0),
           let old = try? ClassTimetableFile.read(data) {
            let entries = old.entries(week: 1, includingColors: true)
            check(old.weeks == 2 && entries.count == 1 && entries.first?.weekday == 6 && entries.first?.start == 8 * 60 + 10
                  && entries.first?.note == "Aula 12" && entries.first?.color == .custom(0xFF8000),
                  "Class Timetable: property list senza ZIP letta male")
            let owner = "selftest-ct-\(UUID().uuidString)"
            defer { TimetableStore.removeData(owner: owner) }
            let store = TimetableStore()
            store.load(owner: owner)
            store.importEntries(file.entries(week: 0, includingColors: true), replacing: true)
            check(store.timetable.entries.count == 30 && store.alignment == .automatic, "Class Timetable: importazione")
            // Un evento sovrapposto non entra e non cambia l'allineamento; uno libero (sabato, alle 8:10) sì.
            var overlapping = entries[0]
            overlapping.weekday = 1
            store.importEntries([overlapping], replacing: false)
            check(store.timetable.entries.count == 30 && store.alignment == .automatic, "Class Timetable: sovrapposto aggiunto")
            store.importEntries(entries, replacing: false)
            check(store.timetable.entries.count == 31 && store.alignment == .free,
                  "Class Timetable: evento non aggiunto o allineamento non libero")
        } else {
            failures.append("property list di Class Timetable non letta")
        }
        check((try? ClassTimetableFile.read(Data("non è un orario".utf8))) == nil, "Class Timetable: accettato un file qualsiasi")
    }

    /// `Timetable.timetable` esportato da Class Timetable (dall'utente, 4.1): 30 lezioni dal lunedì al venerdì.
    private static let classTimetableSample = "UEsDBBQAAAgIAIcNfV2yE3K3zAMAAD4mAAAKAAAARXZlbnRzLnhtbOVa23LaMBB9Tr6C+j3IF/lCxyFDgXSYSROmkOn00QWFeGJsRlaS0q+vzM0SEcZqK5tJeQJ7rT1nz2p3beNf/ZxHjReE0zCJLzWjqWsNFE+SaRjPLrX78fWFp121z/0Pvbvu+Puw31hEYUoaw/tPN4NuQ7sAoLNYRAiA3rjXGN4MRuMGXQOA/q3W0B4JWXwE4PX1tRlkVs1JMs8MUzDEyQJhsryhi13QC5pTMtWom/XqHBx6dBpOSPv8zH9Cy3aHkGDyOEcxSX2QHaDHA4yDJdhajBAhFH1+enP5+mw3iRK8b5LbbJxggnbnNuuvvp75GAVRW2/qpgttveXpVss0bMdzTB+sTnFWlqO7HrQMyzVt2NKNlsjIza7OV2MX8kHuegWsvwgnQTEyx9VtzzMt22xBw3AdIS4Gd+bZExl5GWCGQBGu6zA9Cszk4+VCkVO4jlPuVoiMoQcpXacI2mcczOcBOQrP5WNiCNFxShm2ILhGEZZB/JDgMmBYcTJnwlgxebWOl8jI3INcKOMgnkUoPZL6EPIZdiCpeSuhjnv5wOfhG3BfAoLKxA5y6Q8dMb4Sant7obMK0SUkwWEhNLETnf8Ileb2IRW8sEYME5QWA8kKAFuVHCEy2+YLkxBZaw9ZYYy+oiic0cJ+JMH2/BpCx39t9AbdaBKi+NdRbAeFyCXla76wAvMFjCZsMTIcEvKMT7PAjv4s8V2+u0Bx4h/epgwOH3At/vZ5/gPhu4dvCD0xLT6MCZohnKHZft1ekVmieNoLlmkHo86EhC95HvgPQZSi1XgB2ElkHKRPXVqTZpQ+OjSMZEb9l4JpJXMtMlh55qeSabCk1JhAb2lYHKO1MaUzDudsNq8iZ9GY62wUs9NEZEjtBIYkYi1TgukYle+cze+d/SslJ4as8yLkApakrNdMeTvwVMfYLM/Y1mE5xtDxSjNez8TV8ZVJarFwAkNTGBgh311Dr44ylKAsZvLW0PTKSzyqnLGEyEqSuvptLKOxirTejfgnSRlaZknK4qJ+Ku1JgrKS9lQDZYn+pERl9vbwJFm/k5ItMXkdqMSlE0LImH2eUx1rozxrJRu6nuyWYK1E6+2jjOoYSxRuJQMJ84ikOtIyMqso3TXMJBJ1W0lmV303JcFXydhZfZ+S2MlKFK6nYkvcUCmZR2q4a5aoXkoocy91qqMtofR/WLTf0RCmS7BWkd813EtKbGklUxjzwqU60jIbWkXDqn7YlslsFUNJ9U//JBgrKdqb/49UR1hiJyuRuKbmLKGzkgL2TzvV7k3r9ogPVv/Tap//BlBLAQIVAxQAAAgIAIcNfV2yE3K3zAMAAD4mAAAKAAAAAAAAAAAAAACkgQAAAABFdmVudHMueG1sUEsFBgAAAAABAAEAOAAAAPQDAAAAAA=="
}
#endif


/// Posizione dello scorrimento della Lista e se è in cima, per il nuovo tocco sulla scheda Orario.
private struct ListScrollTracking: ViewModifier {
    @Binding var position: ScrollPosition
    @Binding var isAtTop: Bool

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top <= 1
            } action: { _, atTop in
                isAtTop = atTop
            }
    }
}
