import SwiftUI

// MARK: - Stato dello scorrimento della pagina

/// Scorrimento della pagina aperta: la barra superiore cambia sfondo quando il contenuto
/// scorre sotto di lei e mostra il titolo piccolo quando quello grande è uscito.
@Observable
final class PageScrollState {
    var scrolled = false
    var titleShown = false
    /// Passaggio di ogni scorrimento in vista sotto la barra (`tracksPageScroll`): la barra segue il più
    /// scorso. Con un valore solo, uno scorrimento appena comparso fermo in cima (la comunicazione aperta
    /// accanto all'elenco della Bacheca sull'iPad, un pannello delle Impostazioni) riportava la barra
    /// sulla superficie con l'elenco ancora scorso sotto.
    @ObservationIgnored private var offsets: [UUID: CGFloat] = [:]

    func update(_ tracker: UUID, offset: CGFloat) {
        offsets[tracker] = offset
        apply(offsets.values.max() ?? 0)
    }

    func remove(_ tracker: UUID) {
        guard offsets.removeValue(forKey: tracker) != nil else { return }
        apply(offsets.values.max() ?? 0)
    }

    /// Torna in cima: gli scorrimenti che restano in vista si fanno risentire quando si muovono.
    func reset() {
        offsets.removeAll()
        apply(0)
    }

    private func apply(_ offset: CGFloat) {
        let scrolled = offset > Self.scrolledOffset
        let titleShown = offset > Self.titleOffset
        if scrolled != self.scrolled { withAnimation(Motion.effects) { self.scrolled = scrolled } }
        if titleShown != self.titleShown { withAnimation(Motion.spatial) { self.titleShown = titleShown } }
    }

    private static let scrolledOffset: CGFloat = 1
    private static let titleOffset: CGFloat = 44

    /// Lo scorrimento ridotto ai soli passaggi che contano (`scrolled`, `titleShown`): misurato così,
    /// `onScrollGeometryChange` avvisa solo quando se ne supera uno, non a ogni fotogramma.
    static func stage(offset: CGFloat) -> CGFloat {
        offset > titleOffset ? titleOffset + 1 : (offset > scrolledOffset ? scrolledOffset + 1 : 0)
    }
}

extension EnvironmentValues {
    @Entry var pageScroll: PageScrollState?
    /// Titolo grande della pagina (solo senza Liquid Glass: con Liquid Glass è il sistema a mostrarlo).
    @Entry var pageLargeTitle: String?
    /// Incrementato toccando di nuovo la scheda aperta (barra di Material 3).
    @Entry var tabReselection = 0
    /// Altezza della barra di navigazione di Material 3 in basso, che le pagine lasciano libera.
    @Entry var bottomBarInset: CGFloat = 0
    /// Pagina principale di una pila di navigazione (senza freccia indietro). Le pagine aperte da
    /// un'altra non lo ereditano: prendono l'ambiente della pila, non quello della pagina principale.
    @Entry var isRootPage = false
    /// La pagina sta uscendo (transizione di rimozione, `pageLeaving()`): il suo scorrimento non conta più
    /// per la barra. Se la parte fissa cambia altezza durante il cambio di pagina (introduzione), la
    /// pagina che esce finisce sotto la barra e sembrerebbe scorsa.
    @Entry var pageScrollLeaving = false
}

extension View {
    /// Segue lo scorrimento per la barra superiore della pagina (da mettere sullo `ScrollView`).
    /// `enabled: false` per uno scorrimento che non sta sotto la barra (la settimana dell'iPad in una card).
    func tracksPageScroll(_ enabled: Bool = true) -> some View {
        modifier(PageScrollTracker(requested: enabled))
    }

    /// Parte fissa in cima a uno scorrimento (settimana o mese di Dashboard e Orario, forma e avanzamento
    /// dell'introduzione), con lo sfondo che cambia scorrendo come nelle altre schede (richiesta
    /// dell'utente, 4.1: prima restava sullo sfondo della pagina e il contenuto veniva tagliato di netto).
    /// È una `safeAreaBar`: il contenuto le scorre sotto. Con Liquid Glass è trasparente e iOS mette
    /// l'effetto del bordo sotto la barra di navigazione e sotto questa insieme. Senza, sta sulla superficie
    /// della pagina, che diventa `surface-container` quando la pagina è scorsa: lo stato è quello di
    /// `tracksPageScroll`, lo stesso della barra superiore, quindi le due sono una superficie sola.
    func pinnedHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        modifier(PinnedHeader(header: header()))
    }
}

private struct PageScrollTracker: ViewModifier {
    let requested: Bool
    @Environment(\.pageScroll) private var state
    @Environment(\.pageScrollLeaving) private var leaving
    private var enabled: Bool { requested && !leaving }
    /// Ultimo passaggio dello scorrimento, non osservato. Uno scorrimento avvisa solo quando si muove: comparendo (uno
    /// nuovo, es. passando dalla vista Giorno alla Lista dell'Orario o a un altro passaggio
    /// dell'introduzione, o lo stesso tornando sulla pagina) riporta qui dove si trova, altrimenti la
    /// barra restava com'era con lo scorrimento di prima.
    @State private var last = UnobservedValue<CGFloat>(0)
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                PageScrollState.stage(offset: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                last.value = offset
                guard enabled else { return }
                state?.update(id, offset: offset)
            }
            .onAppear {
                guard enabled else { return }
                state?.update(id, offset: last.value)
            }
            .onDisappear { state?.remove(id) }
            .onChange(of: enabled) { _, enabled in
                if enabled { state?.update(id, offset: last.value) } else { state?.remove(id) }
            }
    }
}

private struct PinnedHeader<Header: View>: ViewModifier {
    let header: Header

    func body(content: Content) -> some View {
        // Un ramo solo: con due rami (`safeAreaBar` o `safeAreaInset`) cambiando Liquid Glass il contenuto
        // si rifaceva da capo (nell'introduzione la pagina dello stile ripartiva con le comparse). Senza
        // Liquid Glass la barra è opaca e l'effetto del bordo, che sotto si sfumerebbe un po', è spento.
        let glass = ThemeStore.shared.liquidGlass
        content
            .scrollEdgeEffectHidden(!glass, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                header.background {
                    if !glass { PageBarBackground() }
                }
            }
    }
}

/// Sfondo della barra superiore di Material 3 (`TopAppBar`, parti fisse di `pinnedHeader`): la superficie
/// della pagina, `surface-container` quando il contenuto le scorre sotto, con la stessa animazione.
/// Legge lo stato da solo: cambiando, si ridisegna solo lo sfondo.
struct PageBarBackground: View {
    var scrolled: Bool?
    @Environment(\.pageScroll) private var scroll

    var body: some View {
        // Anche ai lati: sull'iPhone in orizzontale la zona non sicura dalla parte opposta alla barra di
        // navigazione restava del colore della pagina sotto la barra colorata.
        ((scrolled ?? scroll?.scrolled ?? false) ? Theme.surfaceContainer : Theme.surface)
            .ignoresSafeArea(edges: [.top, .horizontal])
    }
}

/// Titolo grande in cima al contenuto della pagina (come le barre "flessibili" di M3
/// Expressive): scorrendo esce e compare quello piccolo nella barra.
struct PageLargeTitle: View {
    @Environment(\.pageLargeTitle) private var title

    var body: some View {
        if let title {
            Text(title)
                .font(.m3(36, weight: 500, rounded: true))
                .tracking(-0.2)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 4)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

// MARK: - Barra superiore

enum PageTitleStyle {
    /// Titolo grande nel contenuto, piccolo nella barra scorrendo.
    case large
    /// Titolo sempre nella barra (pagine aperte da un'altra, Dashboard e Orario).
    case inline
}

/// Pulsante del giorno predefinito ("Domani" nella Dashboard, "Oggi", "Lunedì"… nell'Orario) nella barra.
/// Con Liquid Glass ha un vetro tutto suo, staccato dagli altri pulsanti della barra (richiesta
/// dell'utente, 4.1: prima stava nello stesso gruppo di vetro); senza, è un pulsante tonale accanto agli
/// altri.
struct PageJump {
    let title: String
    let help: String
    var shortcut: KeyEquivalent?
    let action: () -> Void
}

extension View {
    /// Titolo e pulsanti della pagina. Con Liquid Glass sono la barra di navigazione di
    /// sistema; altrimenti la barra superiore di Material 3 (piccola, 64 punti, con il titolo
    /// grande nel contenuto e lo sfondo che cambia scorrendo).
    func pageChrome<Actions: View>(_ title: String, subtitle: String? = nil, style: PageTitleStyle = .large,
                                   showsBack: Bool? = nil, jump: PageJump? = nil,
                                   @ViewBuilder actions: @escaping () -> Actions) -> some View {
        modifier(PageChrome(title: title, subtitle: subtitle, style: style, showsBack: showsBack, jump: jump, actions: actions))
    }

    func pageChrome(_ title: String, subtitle: String? = nil, style: PageTitleStyle = .large,
                    showsBack: Bool? = nil) -> some View {
        modifier(PageChrome(title: title, subtitle: subtitle, style: style, showsBack: showsBack, jump: nil,
                            actions: { EmptyView() }))
    }
}

private struct PageChrome<Actions: View>: ViewModifier {
    let title: String
    let subtitle: String?
    let style: PageTitleStyle
    let showsBack: Bool?
    let jump: PageJump?
    @ViewBuilder let actions: () -> Actions

    @State private var scroll = PageScrollState()
    @Environment(\.isRootPage) private var isRootPage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.bottomBarInset) private var bottomBarInset
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape

    func body(content: Content) -> some View {
        chrome(content).opensPages()
    }

    @ViewBuilder
    private func chrome(_ content: Content) -> some View {
        if ThemeStore.shared.liquidGlass {
            // Le pagine principali delle schede hanno il titolo grande nella riga dei pulsanti
            // (`.inlineLarge`): solo così toccando di nuovo la scheda il sistema torna in cima con il
            // titolo per intero. Le pagine aperte da un'altra hanno il titolo piccolo al centro.
            let pushed = showsBack ?? !isRootPage
            if windowClass == .regular && !pushed {
                // Sull'iPad largo, con la barra delle schede in alto, né il titolo grande nella riga
                // dei pulsanti né quello piccolo al centro compaiono (al centro c'è la barra delle
                // schede), e quello grande su una riga a parte restava compresso dopo aver acceso
                // Liquid Glass dalle Impostazioni (verificato). Il titolo grande è quindi fermo sotto
                // la barra, come quello della barra di Material sull'iPad largo.
                content
                    .navigationTitle(title)
                    .toolbarTitleDisplayMode(.inline)
                    .toolbar(removing: .title)
                    .toolbar { glassItems }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        GlassPageTitle(title: title, subtitle: subtitle)
                    }
            } else {
                // Sull'iPhone in orizzontale il titolo piccolo al centro anche per le pagine principali:
                // quello grande nella riga dei pulsanti toglieva altezza a uno schermo basso.
                content
                    .navigationTitle(title)
                    .toolbarTitleDisplayMode(pushed || phoneLandscape ? .inline : .inlineLarge)
                    .toolbar { glassItems }
            }
        } else {
            let back = showsBack ?? !isRootPage
            // Le pagine principali delle schede hanno il titolo grande nella riga dei pulsanti, come
            // con Liquid Glass (`.inlineLarge`); le altre il titolo grande nel contenuto (o piccolo).
            // Sull'iPhone in orizzontale sempre il titolo piccolo nella barra, più bassa (`compact`).
            content
                .environment(\.pageScroll, scroll)
                .environment(\.pageLargeTitle, style == .large && back && !phoneLandscape ? title : nil)
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: bottomBarInset)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    TopAppBar(title: title, subtitle: subtitle,
                              titleShown: style == .inline || !back || scroll.titleShown || phoneLandscape,
                              scrolled: scroll.scrolled,
                              large: !back && !phoneLandscape,
                              compact: phoneLandscape,
                              back: back ? { dismiss() } : nil) {
                        if let jump {
                            BarTextButton(title: jump.title, action: jump.action)
                                .modifier(JumpShortcut(key: jump.shortcut))
                                .help(jump.help)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                        actions()
                    }
                }
        }
    }

    /// Pulsanti della barra di sistema: il giorno predefinito in un vetro suo, staccato dagli altri con
    /// uno spazio fisso (iOS anima da sé la comparsa del vetro), poi gli altri pulsanti in un gruppo.
    @ToolbarContentBuilder
    private var glassItems: some ToolbarContent {
        if let jump {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: jump.action) { Text(jump.title) }
                    .modifier(JumpShortcut(key: jump.shortcut))
                    .help(jump.help)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItemGroup(placement: .topBarTrailing) { actions() }
    }
}

/// Scorciatoia da tastiera del pulsante del giorno predefinito (⌘T nell'Orario).
private struct JumpShortcut: ViewModifier {
    let key: KeyEquivalent?

    func body(content: Content) -> some View {
        if let key {
            content.keyboardShortcut(key)
        } else {
            content
        }
    }
}

/// Titolo grande delle pagine principali con Liquid Glass sull'iPad largo: fermo sotto la barra di
/// sistema (con la barra delle schede in alto), sullo sfondo della pagina fino in cima, così il
/// contenuto che scorre non passa dietro il titolo.
private struct GlassPageTitle: View {
    let title: String
    let subtitle: String?
    @Environment(\.pageGutter) private var gutter

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.m3(34, weight: 550, rounded: true))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let subtitle {
                Text(subtitle)
                    .font(.m3(12))
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, gutter)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .bottomLeading)
        .background(Theme.background.ignoresSafeArea(edges: .top))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Barra superiore di Material 3: pulsante indietro, titolo e pulsanti a icona.
struct TopAppBar<Actions: View>: View {
    let title: String
    var subtitle: String?
    var titleShown = true
    var scrolled = false
    /// Titolo grande (34 punti) nella riga dei pulsanti, per le pagine principali delle schede.
    var large = false
    /// Barra bassa (52 punti invece di 64), per l'iPhone in orizzontale.
    var compact = false
    var back: (() -> Void)?
    @ViewBuilder let actions: () -> Actions
    @Environment(\.pageGutter) private var gutter

    var body: some View {
        HStack(spacing: 4) {
            if let back {
                IconButton("arrowBack", label: "Indietro", action: back)
                    .keyboardShortcut("[", modifiers: .command)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.m3(large ? 34 : 22, weight: large ? 550 : 500, rounded: true))
                    .tracking(large ? -0.3 : 0)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                if let subtitle, titleShown {
                    Text(subtitle)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            // Il titolo si allinea al contenuto (margine della pagina meno i 4 punti della barra).
            .padding(.leading, back == nil ? gutter - 4 : 4)
            .opacity(titleShown ? 1 : 0)
            .offset(y: titleShown ? 0 : 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 4) {
                actions()
            }
            .buttonStyle(.m3Icon())
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .menuIndicator(.hidden)
        }
        .padding(.horizontal, 4)
        .frame(height: compact ? 52 : 64)
        // In una finestra piccola dell'iPad la barra sta nell'angolo dei controlli della finestra.
        // Sulla barra intera: iPadOS riconosce l'angolo solo per le viste che partono dal bordo
        // dello spazio sicuro (la riga interna, centrata, inizia 10 punti più in basso: verificato).
        .avoidsWindowControls()
        .frame(maxWidth: .infinity)
        .background { PageBarBackground(scrolled: scrolled) }
    }
}

/// Pulsante di una barra superiore con icona di Material Symbols.
struct BarButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    init(_ label: String, icon: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label { Text(label) } icon: { Icon(icon) }
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Pulsante con testo per le barre (tonale, o pieno se `prominent`).
struct BarTextButton: View {
    let title: String
    var icon: String?
    var prominent = false
    let action: () -> Void

    var body: some View {
        if ThemeStore.shared.liquidGlass {
            Button(action: action) {
                if let icon {
                    Label { Text(title) } icon: { Image.m(icon) }
                        .labelStyle(.titleAndIcon)
                } else {
                    Text(title)
                }
            }
        } else {
            Button(action: action) {
                if let icon {
                    Label { Text(title) } icon: { Icon(icon) }
                } else {
                    Text(title)
                }
            }
            .buttonStyle(.m3(prominent ? .filled : .tonal, size: .xs))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 4)
        }
    }
}

/// Menu di una barra superiore con l'icona "altro" o un'altra icona.
struct BarMenu<Content: View>: View {
    var icon: String = "more"
    var label: String = "Altro"
    @ViewBuilder let content: () -> Content

    var body: some View {
        AppMenu(content: content) {
            Label { Text(label) } icon: { ThemeStore.shared.liquidGlass ? AnyView(Image.m(icon)) : AnyView(Icon(icon)) }
        }
        .help(label)
        // Il pulsante mostra solo l'icona: senza, VoiceOver non lo nominava.
        .accessibilityLabel(label)
    }
}

// MARK: - Fogli

/// Pulsante della barra di un foglio.
struct SheetAction {
    enum Role { case cancel, close, confirm, destructive, plain }
    let title: String
    var icon: String?
    var role: Role = .plain
    var disabled = false
    var action: () -> Void

    static func close(_ action: @escaping () -> Void) -> SheetAction {
        SheetAction(title: "Chiudi", icon: "x", role: .close, action: action)
    }

    static func cancel(_ title: String = "Annulla", action: @escaping () -> Void) -> SheetAction {
        SheetAction(title: title, icon: "x", role: .cancel, action: action)
    }

    static func confirm(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> SheetAction {
        SheetAction(title: title, role: .confirm, disabled: disabled, action: action)
    }

    fileprivate var toolbarID: String { "\(title)-\(disabled)" }
}

extension View {
    /// Barra di un foglio: con Liquid Glass quella di sistema (dentro una `NavigationStack`),
    /// altrimenti quella di Material 3 (chiudi a sinistra, titolo al centro, azioni a destra).
    func sheetChrome(_ title: String, leading: SheetAction? = nil, trailing: [SheetAction] = []) -> some View {
        modifier(SheetChrome(title: title, leading: leading, trailing: trailing))
    }

    /// Aspetto dei fogli di Material 3: sfondo `surface-container-low`, angoli del sistema (in basso
    /// seguono quelli dello schermo). Sull'iPad il foglio è centrato, della misura indicata.
    /// `dragIndicator: false` toglie la maniglia anche sull'iPhone (il foglio si chiude comunque
    /// trascinandolo in basso): la usa BCW+, con la card in alto alla stessa distanza dal bordo e dai lati.
    func m3Sheet(size: M3SheetSize = .form, dragIndicator: Bool = true) -> some View {
        modifier(M3SheetPresentation(size: size, dragIndicator: dragIndicator))
    }

    /// Misura di un foglio sull'iPad (sull'iPhone non cambia nulla: il foglio sale dal basso).
    func m3SheetSizing(_ size: M3SheetSize) -> some View {
        modifier(M3SheetSizing(size: size))
    }

    /// Rilevamenti di un foglio, solo sull'iPhone: sull'iPad il foglio è centrato con la sua misura
    /// (`m3Sheet(size:)`) e un rilevamento medio lo accorciava lasciandolo in basso.
    func m3Detents(_ detents: Set<PresentationDetent>) -> some View {
        modifier(M3Detents(detents: detents))
    }
}

/// Misura dei fogli sull'iPad.
enum M3SheetSize {
    /// Modulo centrato (editor, accesso, account).
    case form
    /// Quasi tutta la finestra (generatore dell'orario, verifiche nascoste, palette, pagine web).
    case page
}

private struct M3SheetSizing: ViewModifier {
    let size: M3SheetSize

    func body(content: Content) -> some View {
        if WindowClass.isPad {
            switch size {
            case .form: content.presentationSizing(.form)
            case .page: content.presentationSizing(.page)
            }
        } else {
            content
        }
    }
}

private struct M3Detents: ViewModifier {
    let detents: Set<PresentationDetent>

    func body(content: Content) -> some View {
        if WindowClass.isPad {
            content
        } else {
            content.presentationDetents(detents)
        }
    }
}

private struct SheetChrome: ViewModifier {
    let title: String
    let leading: SheetAction?
    let trailing: [SheetAction]
    /// Nuovo a ogni aggiornamento della pagina. SwiftUI considerava uguali due barre con le stesse
    /// scritte e teneva le azioni di prima, con i valori di allora: "Sposta gli orari" spostava dei
    /// minuti scelti prima (+5 invece di +15) e l'importazione da Class Timetable perdeva gli intervalli
    /// appena aggiunti (visto sul simulatore, 4.1). Così il corpo si rifà sempre e aggiorna `actions`.
    private let revision = UUID()
    /// Le azioni di quest'ultimo aggiornamento: i pulsanti le chiamano da qui, quindi valgono anche se la
    /// barra (o un pulsante della barra di sistema) è rimasta quella di prima.
    @State private var actions = SheetActionBox()

    func body(content: Content) -> some View {
        let _ = actions.update(leading: self.leading, trailing: self.trailing)
        let leading = self.leading.map { actions.bound($0, slot: -1) }
        let trailing = self.trailing.enumerated().map { actions.bound($1, slot: $0) }
        if ThemeStore.shared.liquidGlass {
            content
                .navigationTitle(title)
                .inlineTitleDisplay()
                .toolbar {
                    if let leading {
                        ToolbarItem(placement: .cancellationAction) {
                            button(leading)
                        }
                    }
                    // Con la barra di sistema un pulsante già nella barra non si riattiva più cambiando
                    // `disabled` (verificato con "Salva" nell'editor, iOS 27): l'identità dipende anche da
                    // `disabled`, così il sistema lo rifà.
                    ForEach(Array(trailing.enumerated()), id: \.element.toolbarID) { _, action in
                        ToolbarItem(placement: action.role == .confirm ? .confirmationAction : .primaryAction) {
                            button(action)
                        }
                    }
                }
        } else {
            content
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) {
                    SheetBar(title: title, leading: leading, trailing: trailing)
                }
        }
    }

    @ViewBuilder private func button(_ action: SheetAction) -> some View {
        switch action.role {
        case .close:
            Button(role: .close, action: action.action)
        case .cancel:
            Button(role: .cancel, action: action.action) { Text(action.title) }
        case .confirm:
            Button(role: .confirm, action: action.action) { Text(action.title) }
                .disabled(action.disabled)
        case .destructive:
            Button(role: .destructive, action: action.action) {
                if let icon = action.icon { Label { Text(action.title) } icon: { Image.m(icon) } } else { Text(action.title) }
            }
            .disabled(action.disabled)
        case .plain:
            Button(action: action.action) {
                if let icon = action.icon { Label { Text(action.title) } icon: { Image.m(icon) } } else { Text(action.title) }
            }
            .disabled(action.disabled)
        }
    }
}

/// Le azioni più recenti dei pulsanti di un foglio (`SheetChrome`), per posizione: -1 quella a sinistra.
private final class SheetActionBox {
    private var latest: [Int: () -> Void] = [:]

    func update(leading: SheetAction?, trailing: [SheetAction]) {
        latest = [:]
        if let leading { latest[-1] = leading.action }
        for (index, action) in trailing.enumerated() { latest[index] = action.action }
    }

    /// La stessa azione, che però al tocco esegue quella dell'ultimo aggiornamento.
    func bound(_ action: SheetAction, slot: Int) -> SheetAction {
        var copy = action
        copy.action = { [weak self] in (self?.latest[slot] ?? action.action)() }
        return copy
    }
}

/// Barra di un foglio di Material 3.
struct SheetBar: View {
    let title: String
    var leading: SheetAction?
    var trailing: [SheetAction] = []

    var body: some View {
        ZStack {
            Text(title)
                .font(.m3(20, weight: 500, rounded: true))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 100)
            HStack(spacing: 8) {
                if let leading {
                    button(leading)
                }
                Spacer(minLength: 0)
                ForEach(Array(trailing.enumerated()), id: \.offset) { _, action in
                    button(action)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 64)
        .padding(.top, 10)
        .background(Theme.surfaceContainerLow)
    }

    @ViewBuilder private func button(_ action: SheetAction) -> some View {
        switch action.role {
        case .close, .cancel:
            if action.role == .cancel, action.icon == nil {
                Button(action.title, action: action.action)
                    .buttonStyle(.m3(.text, size: .xs))
                    .keyboardShortcut(.cancelAction)
            } else {
                IconButton(action.icon ?? "x", label: action.title, action: action.action)
                    .keyboardShortcut(.cancelAction)
            }
        case .confirm:
            Button(action.title, action: action.action)
                .buttonStyle(.m3(.filled, size: .xs))
                .disabled(action.disabled)
                .keyboardShortcut(.defaultAction)
        case .destructive:
            if let icon = action.icon {
                IconButton(icon, label: action.title, kind: .danger, action: action.action)
                    .disabled(action.disabled)
            } else {
                Button(action.title, action: action.action)
                    .buttonStyle(.m3(.dangerText, size: .xs))
                    .disabled(action.disabled)
            }
        case .plain:
            if let icon = action.icon {
                IconButton(icon, label: action.title, action: action.action)
                    .disabled(action.disabled)
            } else {
                Button(action.title, action: action.action)
                    .buttonStyle(.m3(.tonal, size: .xs))
                    .disabled(action.disabled)
            }
        }
    }
}

private struct M3SheetPresentation: ViewModifier {
    let size: M3SheetSize
    var dragIndicator = true

    func body(content: Content) -> some View {
        content
            .background(Theme.surfaceContainerLow.ignoresSafeArea())
            .environment(\.bottomBarInset, 0)
            // Dentro un foglio si usa il layout del telefono, anche sull'iPad.
            .environment(\.windowClass, .compact)
            .environment(\.phoneLandscape, false)
            .environment(\.pageGutter, 16)
            .overlayHost()
            .presentationBackground(Theme.surfaceContainerLow)
            // Angoli del sistema: un raggio fisso varrebbe anche per quelli in basso, che così non
            // seguirebbero più la curva dello schermo.
            // Sull'iPad il foglio è centrato e non si trascina: niente maniglia.
            .presentationDragIndicator(WindowClass.isPad || !dragIndicator ? .hidden : .visible)
            .m3SheetSizing(size)
    }
}

// MARK: - Indietro con lo scorrimento

import UIKit

/// Senza la barra di navigazione di sistema (Material 3) UIKit disattiva i gesti per tornare
/// indietro: quello dal bordo sinistro e quello che parte da qualsiasi punto del contenuto
/// (iOS 26). Il primo si riattiva con il delegato; il secondo resta spento anche così, quindi
/// con la barra nascosta lo sostituisce un gesto uguale (`ContentPopGesture`) che guida la
/// stessa transizione interattiva di sistema.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
        ContentPopGesture.install(on: self)
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

/// Scorrimento verso destra da qualsiasi punto della pagina per tornare indietro, attivo solo
/// con la barra di navigazione nascosta (con Liquid Glass c'è già quello di sistema).
private final class ContentPopGesture: NSObject, UIGestureRecognizerDelegate {
    nonisolated(unsafe) private static var key: UInt8 = 0
    private weak var navigation: UINavigationController?

    private init(navigation: UINavigationController) {
        self.navigation = navigation
    }

    static func install(on navigation: UINavigationController) {
        // Il gesto di sistema ha come bersaglio l'oggetto che gestisce la transizione, che è
        // anche il suo delegato.
        guard let system = navigation.interactiveContentPopGestureRecognizer ?? navigation.interactivePopGestureRecognizer,
              let transition = system.delegate else { return }
        let action = NSSelectorFromString("handleNavigationTransition:")
        guard transition.responds(to: action) else { return }
        let handler = ContentPopGesture(navigation: navigation)
        objc_setAssociatedObject(navigation, &key, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        let pan = UIPanGestureRecognizer(target: transition, action: action)
        pan.name = "BCW.contentPop"
        pan.delegate = handler
        navigation.view.addGestureRecognizer(pan)
    }

    private var isActive: Bool {
        guard let navigation else { return false }
        return navigation.isNavigationBarHidden && navigation.viewControllers.count > 1
            && navigation.transitionCoordinator == nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        isActive
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard isActive, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: pan.view)
        guard velocity.x > 0, abs(velocity.x) > abs(velocity.y) * 1.5 else { return false }
        // Precedenza agli scorrimenti orizzontali che possono ancora andare verso sinistra.
        let location = pan.location(in: pan.view)
        var view = pan.view?.hitTest(location, with: nil)
        while let current = view {
            if let scroll = current as? UIScrollView, scroll.isScrollEnabled,
               scroll.contentSize.width > scroll.bounds.width + 1,
               scroll.contentOffset.x > -scroll.adjustedContentInset.left + 1 {
                return false
            }
            view = current.superview
        }
        return true
    }

    /// Gli scorrimenti orizzontali aspettano che questo gesto rinunci (subito, se non può
    /// cominciare), così non partono entrambi.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer else { return false }
        return scroll.contentSize.width > scroll.bounds.width + 1
    }
}

// MARK: - Ritorno in cima

extension View {
    /// Senza Liquid Glass: toccando di nuovo la scheda aperta la pagina torna in cima (con Liquid
    /// Glass lo fa già il sistema). Da mettere sullo `ScrollView` principale della pagina.
    func scrollsToTopOnReselect() -> some View {
        modifier(ScrollToTopOnReselect())
    }
}

private struct ScrollToTopOnReselect: ViewModifier {
    @Environment(\.tabReselection) private var reselection
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: reselection) {
                // Con Liquid Glass in cima ci porta il sistema.
                guard !ThemeStore.shared.liquidGlass else { return }
                withAnimation(Motion.spatialSlow) { position.scrollTo(edge: .top) }
            }
    }
}

// MARK: - Nuovo tocco in una pila di navigazione

extension View {
    /// Senza Liquid Glass, scheda Tu (richiesta dell'utente): il nuovo tocco sulla scheda aperta porta in
    /// cima la pagina in vista, anche una aperta dentro la pila (Bacheca, Impostazioni…); il successivo,
    /// già in cima, torna alla pagina principale. Da mettere fuori dalla pila di navigazione della scheda.
    /// Con Liquid Glass fa tutto il sistema (prima torna alla pagina principale, poi in cima).
    func reselectsThroughStack() -> some View {
        modifier(StackReselection())
    }
}

private struct StackReselection: ViewModifier {
    @Environment(\.tabReselection) private var reselection
    @State private var anchor = StackAnchor()

    func body(content: Content) -> some View {
        content
            .background { StackAnchorView(anchor: anchor).allowsHitTesting(false).accessibilityHidden(true) }
            .onChange(of: reselection) {
                // Con Liquid Glass ci pensa il sistema (prima alla pagina principale, poi in cima).
                guard !ThemeStore.shared.liquidGlass else { return }
                anchor.reselect()
            }
    }
}

/// Le pagine di Tu sono scritte in SwiftUI senza un percorso comune, quindi in cima e indietro si va con
/// UIKit: dalla vista accanto alla pila si risale al controller della scheda e si scende alla pila in
/// vista (SwiftUI segue il ritorno alla pagina principale come con il gesto indietro). Prima la vista
/// stava nella pagina principale, che con una pagina aperta all'avvio non entrava mai nella finestra.
final class StackAnchor {
    weak var view: UIView?

    /// Al giro dopo: nello stesso giro SwiftUI aggiorna la pagina per il tocco (cambia `tabReselection`) e
    /// interrompeva lo scorrimento di UIKit dopo pochi punti (visto sul simulatore).
    func reselect() {
        DispatchQueue.main.async { [weak self] in self?.perform() }
    }

    private func perform() {
        guard let view, view.window != nil,
              let host = sequence(first: view as UIResponder, next: { $0.next })
                .lazy.compactMap({ $0 as? UIViewController }).first,
              let navigation = Self.visibleNavigation(under: host),
              let page = navigation.topViewController?.view else { return }
        if let scroll = Self.mainScrollView(in: page), !Self.isAtTop(scroll) {
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: true)
        } else if navigation.viewControllers.count > 1 {
            navigation.popToRootViewController(animated: true)
        }
    }

    /// La pila di navigazione in vista sotto il controller della scheda.
    private static func visibleNavigation(under root: UIViewController) -> UINavigationController? {
        var queue = [root]
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let navigation = controller as? UINavigationController, navigation.view.window != nil {
                return navigation
            }
            queue.append(contentsOf: controller.children)
        }
        return nil
    }

    /// Lo scorrimento principale della pagina: il più grande in vista (gli altri sono file di chip o simili).
    private static func mainScrollView(in root: UIView) -> UIScrollView? {
        var best: UIScrollView?
        var bestArea: CGFloat = 0
        var queue = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scroll = view as? UIScrollView, !(scroll is UITextView), !scroll.isHidden, scroll.isScrollEnabled,
               scroll.window != nil {
                let area = scroll.bounds.width * scroll.bounds.height
                if area > bestArea {
                    best = scroll
                    bestArea = area
                }
            }
            queue.append(contentsOf: view.subviews)
        }
        return best
    }

    private static func isAtTop(_ scroll: UIScrollView) -> Bool {
        scroll.contentOffset.y <= -scroll.adjustedContentInset.top + 1
    }
}

private struct StackAnchorView: UIViewRepresentable {
    let anchor: StackAnchor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        anchor.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        anchor.view = view
    }
}

// MARK: - Ricerca nelle pagine

/// Ricerca dentro una singola pagina (Bacheca, Agenda, Materiale): con Liquid Glass è il campo di
/// sistema nella barra; altrimenti la pagina mostra la barra di ricerca di Material 3 nel contenuto.
/// Sull'iPad largo il campo sta sempre nel contenuto (in cima all'elenco, come la versione web).
struct GlassLocalSearch: ViewModifier {
    @Binding var text: String
    let prompt: String
    @Environment(\.windowClass) private var windowClass

    func body(content: Content) -> some View {
        if ThemeStore.shared.liquidGlass && windowClass == .compact {
            content.searchable(text: $text, prompt: prompt)
        } else {
            content
        }
    }
}

/// Barra di ricerca della pagina su iPhone senza Liquid Glass (con Liquid Glass è nella barra) e
/// sempre sull'iPad largo.
struct PageSearchBar: View {
    @Binding var text: String
    let prompt: String
    @Environment(\.windowClass) private var windowClass

    var body: some View {
        if !ThemeStore.shared.liquidGlass || windowClass == .regular {
            M3SearchBar(text: $text, prompt: prompt)
        }
    }
}
