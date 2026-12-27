import SwiftUI

/// Sottopagine delle Impostazioni.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance
    /// Ciò che BCW ricava dai testi del registro, con le regole o con un modello (5.0).
    case smart
    case grades, dashboard, timetable, notifications, accounts
    /// BCW Companion su Apple Watch (5.0): solo sull'iPhone (`showsCompanion`).
    case companion
    /// Menu di debug: solo nella build GitHub (`showsDebug`).
    case debug
    var id: String { rawValue }

    /// La voce Debug c'è solo nella build GitHub (richiesta dell'utente, 4.1), e solo se l'utente la mostra
    /// (`DebugOverrides.menuVisible`, di serie spenta).
    static var showsDebug: Bool {
        #if APPSTORE
        false
        #else
        DebugOverrides.shared.menuVisible
        #endif
    }

    /// Companion c'è solo sull'iPhone: l'iPad non si abbina a un Apple Watch.
    static var showsCompanion: Bool { !WindowClass.isPad }

    var title: String {
        switch self {
        case .general: "Generale"
        case .appearance: "Aspetto"
        case .smart: "Funzioni intelligenti"
        case .grades: "Voti"
        case .dashboard: "Dashboard"
        case .timetable: "Orario"
        case .notifications: "Notifiche"
        case .accounts: "Account"
        case .companion: "Companion"
        case .debug: "Debug"
        }
    }

    var icon: String {
        switch self {
        case .general: "gear"
        case .appearance: "palette"
        case .smart: "sparkles"
        case .grades: "graduationCap"
        case .dashboard: "dashboard"
        case .timetable: "timetable"
        case .notifications: "bellActive"
        case .accounts: "users"
        case .companion: "watch"
        case .debug: "tune"
        }
    }

    var tint: Color {
        switch self {
        case .general: Theme.secondaryInk
        case .appearance: Theme.tertiary
        case .smart: Theme.subject(4)
        case .grades: Theme.subject(1)
        case .dashboard: Theme.primary
        case .timetable: Theme.subject(3)
        case .notifications: Theme.fair
        case .accounts: Theme.subject(5)
        case .companion: Theme.subject(7)
        case .debug: Theme.error
        }
    }

    /// Contenuto della sottopagina: elenchi segmentati uno sotto l'altro.
    @ViewBuilder
    var content: some View {
        switch self {
        case .general:
            SecuritySettingsSection()
            DataSettingsSection()
            AboutSettingsSection()
            PlusSettingsSection()
            OnboardingSettingsSection()
            LinksSettingsSection()
        case .appearance: AppearanceSettingsSection()
        case .smart: SmartSettingsSection()
        case .grades: GradeSettingsSection()
        case .dashboard: DashboardSettingsSection()
        case .timetable: TimetableSettingsSection()
        case .notifications: NotificationSettingsSection()
        case .accounts: AccountsSettingsPane()
        case .companion: CompanionSettingsSection()
        case .debug:
            #if APPSTORE
            EmptyView()
            #else
            DebugMenuContent()
            #endif
        }
    }
}

/// Impostazioni: un elenco di sottopagine. Sull'iPad largo elenco e pannello scelto sono affiancati
/// (elenco e dettaglio di Material 3, come la versione web).
struct SettingsView: View {
    @Environment(\.appNavigation) private var navigation
    /// iPad largo con la pagina larga almeno 792 punti: elenco a sinistra, pannello a destra.
    @State private var isSplit = false
    /// Pannello mostrato accanto all'elenco (pagina affiancata).
    @State private var pane: SettingsPane = .general
    /// Il pannello è stato scelto (non è quello di serie): tornando in colonna resta aperto.
    @State private var paneChosen = false
    /// Pannello aperto nella pila quando la pagina torna in colonna (es. ruotando l'iPad), come
    /// l'elenco e dettaglio di sistema che si richiude.
    @State private var collapsedPane: SettingsPane?

    var body: some View {
        ZStack {
            if isSplit {
                SplitPage(sideWidth: 320, mainMaxWidth: 640) {
                    VStack(spacing: 24) {
                        PlusBanner()
                        ListGroup {
                            selectable(.general)
                            selectable(.appearance)
                            selectable(.smart)
                        }
                        ListGroup {
                            selectable(.grades)
                            selectable(.dashboard)
                            selectable(.timetable)
                            selectable(.notifications)
                        }
                        ListGroup {
                            selectable(.accounts)
                            if SettingsPane.showsCompanion { selectable(.companion) }
                        }
                        if SettingsPane.showsDebug {
                            ListGroup {
                                selectable(.debug)
                            }
                        }
                    }
                } main: {
                    VStack(spacing: 24) {
                        if pane == .accounts {
                            AccountContent()
                        } else {
                            pane.content
                        }
                    }
                    .id(pane)
                }
            } else {
                ScrollView {
                    VStack(spacing: 24) {
                        // BCW+, il grazie dopo l'acquisto o la build GitHub (`PlusBanner`).
                        PlusBanner()
                        ListGroup {
                            link(.general)
                            link(.appearance)
                            link(.smart)
                        }
                        ListGroup {
                            link(.grades)
                            link(.dashboard)
                            link(.timetable)
                            link(.notifications)
                        }
                        ListGroup {
                            link(.accounts)
                            if SettingsPane.showsCompanion { link(.companion) }
                        }
                        if SettingsPane.showsDebug {
                            ListGroup {
                                link(.debug)
                            }
                        }
                    }
                    .pagePadding()
                    .padding(.bottom, Theme.bottomInset)
                }
                .tracksPageScroll()
            }
        }
        // Sull'iPad largo, da 792 punti di pagina, elenco e pannello affiancati.
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .themedBackground()
        .pageChrome("Impostazioni", style: .inline)
        .navigationDestination(item: $collapsedPane) { pane in
            Group {
                if pane == .accounts { AccountView() } else { SettingsPaneView(pane: pane) }
            }
            .dismissesWhenSplit()
        }
        // Anche ruotando l'iPhone dall'orizzontale al verticale.
        .onChange(of: isSplit) { _, split in
            // Di nuovo affiancata il pannello aperto nella pila si chiude da sé (`dismissesWhenSplit`)
            // e `pane` è ancora quello: ricompare accanto all'elenco.
            if !split && paneChosen {
                collapsedPane = pane
            }
        }
        // Pannello richiesto da chi apre le Impostazioni (es. `-BCWOpenPage impostazioni-appearance`).
        .onChange(of: navigation?.settingsPane, initial: true) { _, requested in
            guard let requested else { return }
            pane = requested
            paneChosen = true
            navigation?.settingsPane = nil
            // In colonna (pagina stretta) il pannello si apre nella pila.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if !isSplit { collapsedPane = requested } }
        }
    }

    /// Voce dell'elenco in colonna: apre il pannello nella pila e lo sceglie, così ruotando l'iPhone (o
    /// allargando la finestra) passa accanto all'elenco quello aperto per ultimo, non una scelta vecchia.
    private func link(_ pane: SettingsPane) -> some View {
        Button {
            self.pane = pane
            paneChosen = true
            collapsedPane = pane
        } label: {
            NavigationRow(pane.title, icon: pane.icon, tint: pane.tint)
        }
        .buttonStyle(.listRow)
    }

    /// Voce dell'elenco affiancato: sceglie il pannello a destra.
    private func selectable(_ pane: SettingsPane) -> some View {
        Button {
            guard self.pane != pane else { return }
            Haptics.selection()
            self.pane = pane
            paneChosen = true
        } label: {
            NavigationRow(pane.title, icon: pane.icon, tint: pane.tint, showsChevron: false)
        }
        .buttonStyle(ListRowButtonStyle(selected: self.pane == pane))
        .accessibilityAddTraits(self.pane == pane ? .isSelected : [])
    }
}

/// Una sottopagina delle Impostazioni su iPhone.
struct SettingsPaneView: View {
    let pane: SettingsPane

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                pane.content
            }
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome(pane.title, style: .inline)
    }
}

// MARK: - Sezioni

struct SecuritySettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ListGroup("Sicurezza", footer: "BCW si blocca all'apertura e quando torni dopo averla lasciata in secondo piano.") {
            ToggleRow("Blocca con \(BiometricLock.biometryName)", icon: "lock",
                      isOn: Bindable(model.preferences).useBiometrics)
        }
    }
}

struct GradeSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences

        ListGroup("Voti", footer: "I voti blu, annullati o \"non fa media\" sono sempre esclusi. I pesi sono quelli impostati dai docenti su Classeviva.") {
            SelectRow("Calcolo della media", selection: $preferences.averageMode,
                      options: AverageMode.allCases.map { ($0, $0.title, nil) })
            ToggleRow("Usa i pesi dei voti", isOn: $preferences.weightedAverage)
            StepperRow(title: "Media obiettivo", value: $preferences.targetAverage, range: 4...10, step: 0.25) {
                GradeFormat.short($0)
            }
        }
    }
}

struct DashboardSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape

    var body: some View {
        @Bindable var preferences = model.preferences
        // Una vista per layout (4.1.2, come Android), sincronizzate a parte: "In uso ora" dice quale si vede.
        let desktop = windowClass == .regular || phoneLandscape

        ListGroup("Dashboard", footer: "Il layout desktop è quello dell'iPad e dell'iPhone in orizzontale; quello mobile dell'iPhone in verticale e delle finestre strette. Il titolo abbreviato mostra la data in forma breve (es. \"Gio 1 ott\"); in automatico solo se il nome completo non entra.") {
            SelectRow("Vista nel layout mobile", subtitle: desktop ? nil : "In uso ora", selection: $preferences.dashboardMode,
                      options: DashboardMode.allCases.map { ($0, $0.title, $0.icon) })
            SelectRow("Vista nel layout desktop", subtitle: desktop ? "In uso ora" : nil, selection: $preferences.dashboardModeDesktop,
                      options: DashboardMode.allCases.map { ($0, $0.title, $0.icon) })
            ToggleRow("Mostra \"Nei prossimi giorni\"", isOn: $preferences.showUpcomingDays)
            // Lo stesso interruttore di Funzioni intelligenti.
            if PlusStore.shared.isUnlocked {
                ToggleRow("Riassunto della giornata", subtitle: "Verifiche, compiti, eventi e voti in poche frasi", isOn: model.isOn(.summary))
            } else {
                Button {
                    PlusStore.shared.presentPaywall()
                } label: {
                    ListRow("Riassunto della giornata", subtitle: "Si sblocca con BCW+") {
                        Icon("lock", size: 20).foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
                .buttonStyle(.listRow)
            }
            SelectRow("Abbrevia il titolo", selection: $preferences.titleAbbreviation,
                      options: TitleAbbreviation.allCases.map { ($0, $0.title, nil) })
        }
    }
}

struct DataSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ListGroup("Dati") {
            ButtonRow("Aggiorna tutto", icon: "refresh") {
                Task { await model.refreshAll() }
            }
            ButtonRow("Azzera compiti segnati come fatti", icon: "listUnchecked") {
                model.preferences.completedHomework = []
            }
        }
    }
}

struct AboutSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    @Environment(\.openURL) private var openURL
    @State private var loadingNotes = false
    #if !APPSTORE
    /// Tocchi di fila su "Versione" (entro 2 secondi l'uno dall'altro).
    @State private var versionTaps = UnobservedValue<(count: Int, last: Date)>((0, .distantPast))
    #endif

    var body: some View {
        ListGroup("Informazioni", footer: model.isCloud
                  ? "BCW (Better ClasseViVa) è un'app non ufficiale, non affiliata a Gruppo Spaggiari Parma S.p.A. Le credenziali sono salvate cifrate nel tuo account BCW e nel Portachiavi."
                  : "BCW (Better ClasseViVa) è un'app non ufficiale, non affiliata a Gruppo Spaggiari Parma S.p.A. Le credenziali restano nel Portachiavi e vanno solo ai server di Classeviva.") {
            ValueRow("Versione", value: AppVersion.installed, monospaced: true)
                #if !APPSTORE
                // Via di riserva per il menu di debug nascosto (richiesta dell'utente, 4.1): 7 tocchi, come
                // le opzioni sviluppatore di Android. Serve quando la voce in "Build GitHub" non c'è (BCW+
                // simulata come nella build dell'App Store).
                .contentShape(.rect)
                .onTapGesture(perform: versionTapped)
                #endif
            ValueRow("Build", value: BuildVariant.current.title, monospaced: true)
            // Senza un App Group in comune con i widget (IPA installati con alcune app, build con un altro
            // team) i widget non ricevono i dati: lo dicono loro e lo dice anche questa voce (4.1).
            if !WidgetExporter.isSharedStorageAvailable {
                ListRow("Widget non disponibili",
                        subtitle: "Questa installazione di BCW non ha un App Group in comune con i widget.") {
                    FormIcon("widgets")
                } trailing: {
                    EmptyView()
                }
            }
            // Le note della release su GitHub (richiesta dell'utente, 4.0), nello stesso foglio che si apre
            // dopo un aggiornamento.
            Button(action: showReleaseNotes) {
                ListRow("Note di rilascio", subtitle: "Le novità dell'ultima versione di BCW") {
                    FormIcon("newReleases")
                } trailing: {
                    if loadingNotes {
                        InlineProgress(tint: Theme.primary, size: 18)
                    } else {
                        Icon("chevronRight", size: 18)
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
            }
            .buttonStyle(.listRow)
            .disabled(loadingNotes)
            Button {
                openURL(URL(string: "https://web.spaggiari.eu")!)
            } label: {
                ListRow("Apri Classeviva sul web") {
                    FormIcon("compass")
                } trailing: {
                    Icon("externalLink", size: 18)
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .buttonStyle(.listRow)
        }
    }

    #if !APPSTORE
    private func versionTapped() {
        let debug = DebugOverrides.shared
        let now = Date()
        let count = now.timeIntervalSince(versionTaps.value.last) < 2 ? versionTaps.value.count + 1 : 1
        versionTaps.value = (count, now)
        guard !debug.menuVisible else {
            if count >= 3 { host?.showToast("Il menu di debug è già attivo", icon: "tune") }
            return
        }
        if count >= 7 {
            versionTaps.value = (0, .distantPast)
            Haptics.success()
            withAnimation(Motion.spatial) { debug.menuVisible = true }
            host?.showToast("Menu di debug attivo: lo trovi in fondo alle Impostazioni", icon: "tune")
        } else if count >= 3 {
            Haptics.selection()
            let left = 7 - count
            host?.showToast(left == 1 ? "Ancora 1 tocco per il menu di debug" : "Ancora \(left) tocchi per il menu di debug", icon: "tune")
        }
    }
    #endif

    private func showReleaseNotes() {
        Haptics.tap()
        loadingNotes = true
        Task {
            let result = await UpdateChecker.shared.showLatestNotes()
            loadingNotes = false
            switch result {
            case .shown: break
            case .unavailable: host?.showToast("Non ci sono ancora note di rilascio su GitHub", icon: "info")
            case .failed: host?.showToast("Non riesco a contattare GitHub: riprova più tardi", icon: "wifiOff")
            }
        }
    }
}

/// Rivedere l'introduzione.
struct OnboardingSettingsSection: View {
    var body: some View {
        ListGroup {
            ButtonRow("Rivedi l'introduzione", icon: "sparkles") {
                Onboarding.shared.present()
            }
        }
    }
}

/// Il codice di BCW su GitHub (le versioni e il backend) e i profili, come Impostazioni › Generale › Su
/// GitHub della versione web (3.3.1): le tre versioni di BCW, poi backend e persone in gruppi a parte
/// (l'autore e, accanto, mikqsdev, che contribuisce a BCW per Android; richiesta dell'utente, 4.0).
struct LinksSettingsSection: View {
    private struct Item: Identifiable {
        let title: String
        let subtitle: String
        let icon: String
        let url: String
        var id: String { url }
    }

    private static let groups: [[Item]] = [
        [
            Item(title: "BCW", subtitle: "BCW per iOS", icon: "ios", url: "https://github.com/kubos5/BCW"),
            Item(title: "BCW-web", subtitle: "BCW per Web", icon: "globe", url: "https://github.com/kubos5/BCW-web"),
            Item(title: "BCW-android", subtitle: "BCW per Android", icon: "android", url: "https://github.com/kubos5/BCW-android"),
        ],
        [Item(title: "BCW-api", subtitle: "Backend", icon: "api", url: "https://github.com/kubos5/BCW-api")],
        [
            Item(title: "kubos5", subtitle: "Autore di BCW <3", icon: "favorite", url: "https://github.com/kubos5"),
            Item(title: "mikqsdev", subtitle: "Contributore di BCW per Android", icon: "volunteer",
                 url: "https://github.com/mikqsdev"),
        ],
    ]

    @Environment(\.openURL) private var openURL

    /// Tutti i collegamenti in tutte e due le build (scelta dell'utente, 4.0: prima la build dell'App Store
    /// non aveva BCW per iOS).
    var body: some View {
        ForEach(Array(Self.groups.enumerated()), id: \.offset) { index, items in
            group(items, header: index == 0 ? "Su GitHub" : nil)
        }
    }

    private func group(_ items: [Item], header: String?) -> some View {
        ListGroup(header) {
            ForEach(items) { item in
                Button {
                    if let url = URL(string: item.url) { openURL(url) }
                } label: {
                    ListRow(item.title, subtitle: item.subtitle) {
                        FormIcon(item.icon)
                    } trailing: {
                        Icon("externalLink", size: 18)
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
                .buttonStyle(.listRow)
                .accessibilityHint("Apre GitHub nel browser")
            }
        }
    }
}

// MARK: - Aspetto

/// Aspetto: tema, colore d'accento (colori dinamici di Material 3), forme, movimento, caratteri e
/// Liquid Glass. Le stesse impostazioni della versione web.
struct AppearanceSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        @Bindable var theme = ThemeStore.shared

        ListGroup("Tema") {
            ThemePreview()
            SelectRow("Tema", icon: "sun", selection: $preferences.appearance,
                      options: AppearanceMode.allCases.map { ($0, $0.title, nil) })
        }

        ListGroup("Interfaccia", footer: "Con Liquid Glass barre e menu sono quelli di sistema, in vetro. Senza, tutta l'interfaccia è in Material 3 Expressive, come BCW per il web.") {
            ToggleRow("Liquid Glass", subtitle: theme.liquidGlass ? "Sì" : "No", icon: "sparkles", isOn: $theme.liquidGlass)
        }

        // Sull'iPad: la spaziatura della barra di navigazione laterale, come nella versione web (4.0.1).
        if WindowClass.isPad {
            ListGroup("Barra laterale", footer: theme.liquidGlass
                      ? "Quanto sono vicine le sezioni nella barra a sinistra. Con Liquid Glass la barra è quella di sistema: la spaziatura vale senza."
                      : "Quanto sono vicine le sezioni nella barra a sinistra, con la finestra larga. Vale solo per questo iPad.") {
                SelectRow("Spaziatura", subtitle: theme.railDensity.subtitle, icon: "densityMedium",
                          selection: $theme.railDensity.animation(Motion.spatial),
                          options: RailDensity.allCases.map { ($0, $0.title, nil) })
            }
        }

        ListGroup("Colore d'accento", footer: "Tutti i colori di BCW nascono da quello scelto, con i colori dinamici di Material 3. Materie, voti e assenze tengono i loro colori.") {
            AccentPicker()
            SelectRow("Stile dei colori", subtitle: theme.colorStyle.subtitle, icon: "colorStyle", selection: $theme.colorStyle,
                      options: ColorStyle.allCases.map { ($0, $0.title, nil) })
            SelectRow("Contrasto", icon: "contrast", selection: $theme.contrast,
                      options: ContrastLevel.allCases.map { ($0, $0.title, nil) })
        }

        ListGroup {
            AppIconSettingsLink()
        }

        ListGroup("Forme e movimento", footer: "Espressive: molle con un piccolo rimbalzo. Standard: senza rimbalzo. Ridotte: animazioni brevi, senza movimenti ampi.") {
            SelectRow("Angoli", icon: "corners", selection: $theme.corners,
                      options: CornerStyle.allCases.map { ($0, $0.title, nil) })
            SelectRow("Animazioni", icon: "motion", selection: $theme.motion,
                      options: MotionStyle.allCases.map { ($0, $0.title, nil) })
            SelectRow("Caratteri arrotondati", icon: "textStyle", selection: $theme.roundedText,
                      options: RoundedText.allCases.map { ($0, $0.title, nil) })
            if !theme.isDefault {
                ButtonRow("Ripristina l'aspetto di BCW", icon: "refresh") {
                    withAnimation(Motion.effects) { theme.reset() }
                }
            }
        }
    }
}

/// Piccola anteprima dei componenti con i colori e le forme scelti.
struct ThemePreview: View {
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Shaped(shape: .cookie9Sided, fill: Theme.primaryContainer, size: 56) {
                Icon("palette")
                    .foregroundStyle(Theme.onPrimaryContainer)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Anteprima")
                    .font(.m3(16, weight: 550, rounded: true))
                    .foregroundStyle(Theme.ink)
                Text("Pulsanti, schede e forme")
                    .font(.m3(13))
                    .foregroundStyle(Theme.secondaryInk)
                FlowLayout(spacing: 8) {
                    Text("Primario").fixedSize()
                        .modifier(PreviewButton(background: Theme.primary, foreground: Theme.onPrimary, radius: 16))
                    Text("Tonale").fixedSize()
                        .modifier(PreviewButton(background: Theme.secondaryContainer, foreground: Theme.onSecondaryContainer, radius: 16))
                    Text("Terziario").fixedSize()
                        .modifier(PreviewButton(background: Theme.tertiaryContainer, foreground: Theme.onTertiaryContainer, radius: Theme.radii.s))
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    tone(Theme.primary)
                    tone(Theme.secondaryContainer)
                }
                GridRow {
                    tone(Theme.tertiaryContainer)
                    tone(Theme.surfaceContainerHighest)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityHidden(true)
    }

    private func tone(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .overlay(Circle().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1))
            .frame(width: 16, height: 16)
    }

    private struct PreviewButton: ViewModifier {
        let background: Color
        let foreground: Color
        let radius: CGFloat

        func body(content: Content) -> some View {
            content
                .font(.m3(14, weight: 600))
                .foregroundStyle(foreground)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(background, in: .rect(cornerRadius: radius, style: .continuous))
        }
    }
}

/// Campioni dei colori d'accento (come quelli di Android: in alto il primario, in basso secondario
/// e terziario) e un campione per scegliere un colore qualsiasi.
private struct AccentPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var customColor: Color = .red
    @State private var pickingColor = false

    var body: some View {
        let theme = ThemeStore.shared
        let accent = ThemeStore.normalize(theme.accentColor) ?? defaultAccent
        let isPreset = accentPresets.contains { $0.hex == accent }
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 60), spacing: 8)], spacing: 12) {
                ForEach(accentPresets, id: \.hex) { preset in
                    Button {
                        Haptics.selection()
                        withAnimation(Motion.spatial) { theme.accentColor = preset.hex }
                    } label: {
                        AccentSwatch(colors: theme.swatch(preset.hex, dark: colorScheme == .dark),
                                     selected: preset.hex == accent, icon: preset.hex == accent ? "check" : nil)
                    }
                    .buttonStyle(SwatchButtonStyle())
                    .accessibilityLabel(preset.name)
                    .accessibilityAddTraits(preset.hex == accent ? .isSelected : [])
                    .help(preset.name)
                }
                // Un colore qualsiasi: il selettore dei colori di sistema in un foglio (un
                // `ColorPicker` invisibile sopra il campione non si apriva più).
                Button { pickingColor = true } label: {
                    AccentSwatch(colors: isPreset ? nil : theme.swatch(accent, dark: colorScheme == .dark),
                                 selected: !isPreset, icon: isPreset ? "colorize" : "check")
                }
                .buttonStyle(SwatchButtonStyle())
                .frame(width: 44, height: 44)
                .accessibilityLabel("Scegli un colore qualsiasi")
                .sheet(isPresented: $pickingColor) {
                    SystemColorPicker(color: $customColor)
                        .ignoresSafeArea()
                }
            }
            HStack(spacing: 10) {
                Circle()
                    .fill(Color(platformColor: PlatformColor(hex: Int(accent.dropFirst(), radix: 16) ?? 0)))
                    .overlay(Circle().strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1))
                    .frame(width: 16, height: 16)
                Text(accent.uppercased())
                    .font(.numeral(14))
                    .foregroundStyle(Theme.secondaryInk)
                Spacer()
                if accent != defaultAccent {
                    Button {
                        withAnimation(Motion.spatial) { theme.accentColor = defaultAccent }
                    } label: {
                        Label { Text("Colore di BCW") } icon: { Icon("refresh") }
                    }
                    .buttonStyle(.m3(.text, size: .xs))
                }
            }
            .frame(minHeight: 32)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .onAppear { customColor = Color(platformColor: PlatformColor(hex: Int(accent.dropFirst(), radix: 16) ?? 0)) }
        .onChange(of: customColor) { _, color in
            guard let hex = color.hexString, hex != ThemeStore.normalize(theme.accentColor) else { return }
            theme.accentColor = hex
        }
    }
}

struct AccentSwatch: View {
    /// Primario, secondario, terziario; `nil` = arcobaleno (colore qualsiasi).
    let colors: [Color]?
    let selected: Bool
    let icon: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: selected ? Theme.radii.l : 22, style: .continuous)
        ZStack {
            if let colors, colors.count == 3 {
                VStack(spacing: 0) {
                    colors[0]
                    HStack(spacing: 0) {
                        colors[1]
                        colors[2]
                    }
                }
            } else {
                AngularGradient(colors: (0..<9).map { Theme.subject([0, 3, 6, 1, 9, 5, 2, 4, 0][$0]) }, center: .center)
            }
            if let icon {
                Icon(icon, size: 18)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 26, height: 26)
                    .background(Theme.surfaceContainerLowest, in: .circle)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1))
        .padding(3)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: Theme.radii.l + 3, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: 2)
            }
        }
        .padding(-3)
        .animation(Motion.spatial, value: selected)
    }
}

struct SwatchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Motion.spatialFast, value: configuration.isPressed)
    }
}

extension Color {
    /// Colore in esadecimale (`#rrggbb`), nello spazio sRGB.
    var hexString: String? {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func channel(_ v: CGFloat) -> String { String(format: "%02x", Int((min(max(v, 0), 1) * 255).rounded())) }
        return "#" + channel(r) + channel(g) + channel(b)
    }
}

// MARK: - Account

/// Elenco degli account salvati (sottopagina Account).
struct AccountsSettingsPane: View {
    @Environment(AppModel.self) private var model
    @State private var addingAccount = false

    var body: some View {
        AccountsSection {
            addingAccount = true
        }
        .sheet(isPresented: $addingAccount) {
            AddAccountSheet { addingAccount = false }
        }
        ClassevivaLinksSection()
        CloudAccountSection()
        if model.isDemo {
            ListGroup {
                ListRow(model.demoExitMessage)
            }
        }
    }
}

struct AccountView: View {
    var body: some View {
        ScrollView {
            AccountContent()
                .pagePadding()
                .padding(.bottom, Theme.bottomInset)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome("Account", style: .inline)
    }
}

/// Contenuto della pagina Account (profilo, account salvati, collegamenti, uscita e scollegamento),
/// anche nel pannello Account delle Impostazioni affiancate sull'iPad.
struct AccountContent: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false
    @State private var addingAccount = false
    @State private var unlinking: SavedAccount?
    @State private var unlinkError: String?

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Avatar(initials: model.card?.initials ?? String(model.displayName.prefix(1)), size: 96, shape: .cookie12Sided)
                Text(model.displayName)
                    .font(.m3(28, weight: 500, rounded: true))
                    .foregroundStyle(Theme.ink)
                if let classDescription = model.classDescription {
                    Text(classDescription.sentenceCased)
                        .font(.m3(16))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 4)

            AccountsSection { addingAccount = true }

            if let card = model.card {
                ListGroup("Profilo") {
                    ValueRow("Codice utente", value: card.ident, monospaced: true)
                    ValueRow("Tipo di account", value: card.userTypeDescription)
                    if let birth = card.birthDate {
                        ValueRow("Data di nascita", value: birth.shortDayWithYear)
                    }
                    if let fiscal = card.fiscalCode?.nilIfEmpty {
                        ValueRow("Codice fiscale", value: fiscal, monospaced: true)
                            .textSelection(.enabled)
                    }
                }

                ListGroup("Scuola") {
                    if let school = card.schoolDescription {
                        ValueRow("Istituto", value: school)
                    }
                    if let city = card.schoolCity?.nilIfEmpty {
                        ValueRow("Città", value: "\(city.nameCased)\(card.schoolProvince.map { " (\($0))" } ?? "")")
                    }
                    if let code = card.miurSchoolCode?.nilIfEmpty {
                        ValueRow("Codice meccanografico", value: code, monospaced: true)
                    }
                }
            }

            ClassevivaLinksSection()
            CloudAccountSection()

            if !model.isDemo, model.isActiveLinked {
                if let account = model.activeAccount {
                    ListGroup(footer: "\(account.name) non sarà più disponibile con l'account BCW \(model.cloud?.user.username ?? "") e il suo orario verrà eliminato dal server.") {
                        ButtonRow("Scollega da BCW", icon: "minusCircle", destructive: true) {
                            unlinking = account
                        }
                    }
                }
            } else {
                ListGroup(footer: signOutFooter) {
                    ButtonRow(model.isDemo ? "Esci dalla demo" : "Esci da questo account", icon: "logout", destructive: true) {
                        confirmSignOut = true
                    }
                }
            }
        }
        .m3Dialog(signOutTitle, isPresented: $confirmSignOut,
                  message: model.isDemo ? model.demoExitMessage : "Le credenziali di questo account verranno rimosse da questo dispositivo.") {
            [.cancel(), DialogAction(title: "Esci", style: .destructive) {
                // Con l'account BCW `signOut` uscirebbe da quello: qui si toglie solo l'account con SPID o CIE.
                if model.isCloud, !model.isDemo, let id = model.activeAccountID {
                    model.removeAccount(id)
                } else {
                    model.signOut()
                }
            }]
        }
        .sheet(isPresented: $addingAccount) {
            AddAccountSheet { addingAccount = false }
        }
        .m3Dialog("Scollegare \(unlinking?.name ?? "l'account")?",
                  isPresented: Binding(get: { unlinking != nil }, set: { if !$0 { unlinking = nil } }),
                  message: "\(unlinking?.name ?? "L'account") non sarà più disponibile con l'account BCW \(model.cloud?.user.username ?? ""), su nessun dispositivo, e il suo orario verrà eliminato dal server. Il registro su Classeviva non cambia.") {
            let account = unlinking
            return [.cancel(), DialogAction(title: "Scollega", style: .destructive) {
                guard let account else { return }
                Task {
                    do {
                        try await model.unlinkAccount(account.id)
                    } catch {
                        unlinkError = error.localizedDescription
                    }
                }
            }]
        }
        .m3Dialog("Scollegamento non riuscito", isPresented: Binding(get: { unlinkError != nil }, set: { if !$0 { unlinkError = nil } }),
                  message: unlinkError) {
            [.cancel("OK")]
        }
    }

    private var signOutTitle: String {
        model.isDemo ? "Vuoi uscire dalla demo?" : "Vuoi uscire da \(model.displayName)?"
    }

    private var signOutFooter: String {
        if model.isDemo { return model.demoExitMessage }
        return model.accounts.count > 1
            ? "Le credenziali di questo account verranno rimosse e passerai a un altro account salvato."
            : "Uscendo, le credenziali verranno rimosse da questo dispositivo."
    }
}

/// Foglio per aggiungere un account (la schermata di accesso, con Annulla). Con l'account BCW
/// l'account viene abbinato sul server, tranne con SPID o CIE: quello resta su questo dispositivo.
struct AddAccountSheet: View {
    @Environment(AppModel.self) private var model
    let dismiss: () -> Void

    var body: some View {
        NavigationStack {
            LoginView(isAddingAccount: true)
                .sheetChrome("Aggiungi account", leading: .cancel(action: dismiss))
        }
        .m3Sheet()
    }
}

/// Sezione "Account" della pagina Account: account salvati (o, con l'account BCW, quelli
/// abbinati e quelli con SPID o CIE), aggiunta di un account e demo. È anche il contenuto del popup per cambiare
/// account (`AccountSwitcherSheet`).
struct AccountsSection: View {
    @Environment(AppModel.self) private var model
    /// Nel popup il titolo è già nella barra: l'intestazione della sezione si ripeterebbe.
    var showsHeader = true
    let addAccount: () -> Void
    @State private var removing: SavedAccount?
    @State private var removalError: String?

    var body: some View {
        let cloud = model.isCloud
        // Un account con SPID o CIE non è abbinato: si toglie da questo dispositivo, non dal server.
        let unlinks = removing.map(model.isLinked) ?? false
        let removalLabel = unlinks ? "Scollega" : "Rimuovi"
        ListGroup(showsHeader ? (cloud ? "Account Classeviva abbinati" : "Account") : nil, footer: footer) {
            ForEach(model.accounts) { account in
                let isActive = !model.isDemo && account.id == model.activeAccountID
                let linked = model.isLinked(account)
                let removeLabel = linked ? "Scollega" : "Rimuovi"
                HStack(spacing: 0) {
                    Button {
                        withAnimation { model.switchAccount(to: account.id) }
                    } label: {
                        AccountRow(account: account, isActive: isActive)
                    }
                    .buttonStyle(.listRow)
                    IconButton(linked ? "minusCircle" : "trash", label: removeLabel) { removing = account }
                        .padding(.trailing, 8)
                        .help(linked ? "Scollega l'account dal tuo account BCW" : "Rimuovi l'account e le sue credenziali da questo dispositivo")
                }
                .contextMenu {
                    Button(role: .destructive) { removing = account } label: {
                        Label(removeLabel, icon: linked ? "minusCircle" : "trash")
                    }
                }
            }
            ButtonRow(cloud ? "Aggiungi un account Classeviva" : "Aggiungi account", icon: "userPlus", action: addAccount)
            if !model.isDemo {
                // Uscendo dalla demo si torna a questo account.
                ButtonRow("Prova la demo", icon: "sparkles") {
                    withAnimation { model.startDemo() }
                }
            }
        }
        .m3Dialog("\(removalLabel) \(removing?.name ?? "l'account")?",
                  isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                  message: unlinks
                  ? "\(removing?.name ?? "L'account") non sarà più disponibile con l'account BCW \(model.cloud?.user.username ?? ""), su nessun dispositivo, e il suo orario verrà eliminato dal server. Il registro su Classeviva non cambia."
                  : "Le credenziali di questo account verranno rimosse da questo dispositivo.") {
            let account = removing
            return [.cancel(), DialogAction(title: removalLabel, style: .destructive) {
                guard let account else { return }
                if unlinks {
                    Task {
                        do {
                            try await model.unlinkAccount(account.id)
                        } catch {
                            removalError = error.localizedDescription
                        }
                    }
                } else {
                    withAnimation { model.removeAccount(account.id) }
                }
            }]
        }
        .m3Dialog("Scollegamento non riuscito", isPresented: Binding(get: { removalError != nil }, set: { if !$0 { removalError = nil } }),
                  message: removalError) {
            [.cancel("OK")]
        }
    }

    private var footer: String {
        let tap = "Tocca un account per passare ad esso."
        // Nella demo si esce toccando un account (il popup non ha più "Esci dalla demo").
        if model.isDemo, !model.accounts.isEmpty {
            return "Stai usando la demo: tocca un account per uscire e tornare ai tuoi dati."
        }
        if model.isCloud {
            var base = "Gli account Classeviva abbinati all'account BCW \(model.cloud?.user.username ?? ""): li ritrovi accedendo con l'account BCW su qualsiasi dispositivo."
            if model.accounts.contains(where: \.usesIdentity) { base += " Quelli con SPID o CIE restano solo su questo \(ThisDevice.name)." }
            return model.accounts.count > 1 ? "\(base) \(tap)" : base
        }
        return model.accounts.count > 1
            ? "\(tap) Usa il cestino per rimuoverlo."
            : "Puoi aggiungere altri account Classeviva (ad esempio quelli di fratelli o sorelle) e passare dall'uno all'altro."
    }
}

struct AccountRow: View {
    let account: SavedAccount
    let isActive: Bool

    var body: some View {
        ListRow(account.name, subtitle: account.detail) {
            Avatar(initials: account.initials, size: 40, shape: .cookie9Sided,
                   tint: Theme.subjectColor(StableID.make(account.id)))
        } trailing: {
            if isActive {
                Icon("check")
                    .foregroundStyle(Theme.primary)
            }
        }
    }
}

/// Selettore dei colori di sistema (`UIColorPickerViewController`), senza trasparenza.
struct SystemColorPicker: UIViewControllerRepresentable {
    @Binding var color: Color

    func makeCoordinator() -> Coordinator { Coordinator(color: $color) }

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(color)
        picker.title = "Colore d'accento"
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        let color: Binding<Color>
        init(color: Binding<Color>) { self.color = color }

        func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor,
                                       continuously: Bool) {
            self.color.wrappedValue = Color(uiColor: color)
        }
    }
}
