import SwiftUI
import UIKit

/// I passaggi dell'introduzione, con la forma e l'icona in cima a ognuno.
/// "Forme e movimento" non c'è più (richiesta dell'utente, 4.1: si sceglie in Impostazioni › Aspetto);
/// le notifiche hanno un passaggio tutto loro, dopo "Cosa ti serve?".
enum OnboardingStep: Int, CaseIterable {
    case welcome, colors, interface, dashboard, features, notifications, classeviva, bcw, timetable, done

    var shape: MaterialShapeName {
        switch self {
        case .welcome: .cookie12Sided
        case .colors: .flower
        case .interface: .softBurst
        case .dashboard: .gem
        case .features: .puffy
        case .notifications: .clover8Leaf
        case .classeviva: .cookie9Sided
        case .bcw: .sunny
        case .timetable: .cookie7Sided
        case .done: .verySunny
        }
    }

    var icon: String? {
        switch self {
        case .welcome: nil
        case .colors: "palette"
        case .interface: "sparkles"
        case .dashboard: "dashboard"
        case .features: "tune"
        case .notifications: "bellActive"
        case .classeviva: "graduationCap"
        case .bcw: "cloud"
        case .timetable: "wand"
        case .done: "check"
        }
    }

    /// Quanto è grande la forma: più piccola dove sotto c'è molto da leggere.
    var heroSize: CGFloat {
        switch self {
        case .welcome, .done: 196
        case .colors: 104
        default: 84
        }
    }
}

/// L'introduzione a tutta pagina: una forma che si trasforma da un passaggio all'altro e, sotto, il
/// contenuto che scorre di lato (asse condiviso di Material 3).
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.phoneLandscape) private var phoneLandscape
    @State private var step: OnboardingStep
    /// Verso del passaggio, fissato un giro prima del cambio (vedi `DaySwipe.go`).
    @State private var forward = true
    @State private var keyboardVisible = false
    /// C'è già un orario (sul dispositivo o nell'account BCW appena aperto): il passaggio dell'orario non
    /// serve. Si decide andando avanti dall'account BCW, così applicando la bozza il passaggio non sparisce.
    @State private var hasTimetable = false
    /// Controllo dell'orario in corso (andando avanti dall'account BCW).
    @State private var checkingTimetable = false
    /// Conferma di "Salta" (richiesta dell'utente, 4.1).
    @State private var confirmingSkip = false
    /// Scorrimento del passaggio aperto, per lo sfondo della parte ferma in alto senza Liquid Glass.
    @State private var pageScroll = PageScrollState()

    init() {
        var initial = OnboardingStep.welcome
        #if DEBUG
        // Per le prove: `-BCWOnboardingStep N` parte da quel passaggio.
        if let start = OnboardingStep(rawValue: UserDefaults.standard.integer(forKey: "BCWOnboardingStep")) {
            initial = start
            if start.rawValue > OnboardingStep.colors.rawValue { ThemeStore.shared.isMonochrome = false }
        }
        #endif
        _step = State(initialValue: initial)
    }

    var body: some View {
        // Sull'iPhone in orizzontale la forma sta in una colonna a sinistra e il passaggio a destra: in
        // alto avrebbe preso metà dell'altezza. Il passaggio resta nello stesso posto della gerarchia
        // (ruotando non riparte da capo, campi compresi).
        HStack(spacing: 0) {
            if phoneLandscape {
                OnboardingHero(step: step)
                    .frame(width: 280)
                    .frame(maxHeight: .infinity)
            }
            VStack(spacing: 0) {
                page
                    .id(step)
                    .transition(.sharedAxisX(forward: forward, distance: 64))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Barra e forma restano ferme in alto e il passaggio scorre sotto, come nelle schede (richiesta
        // dell'utente, 4.1): con Liquid Glass sfocato dal sistema, senza la parte ferma passa su
        // `surface-container`. Lo sfondo è largo quanto la finestra (anche sopra la colonna della forma
        // sull'iPhone in orizzontale, dove si fermava di netto a metà), il contenuto al massimo 560 punti.
        .pinnedHeader { header }
        .environment(\.pageScroll, pageScroll)
        // Il passaggio nuovo parte in cima (accoglienza e fine non scorrono e non lo direbbero).
        .onChange(of: step) { pageScroll.reset() }
        .background(Theme.background.ignoresSafeArea())
        // Copre tutto: sotto può esserci già l'app.
        .contentShape(.rect)
        // Riaprendo l'introduzione con un orario già fatto il passaggio non conta fin dall'inizio
        // (la barra di avanzamento non si accorcia a metà).
        .onAppear { hasTimetable = !model.timetable.timetable.isEmpty }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(Motion.spatial) { keyboardVisible = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(Motion.spatial) { keyboardVisible = false }
        }
        .m3Dialog("Saltare l'introduzione?", isPresented: $confirmingSkip,
                  message: Onboarding.shared.isReplay
                  ? "Le scelte fatte finora restano."
                  : "Le scelte fatte finora restano. Potrai rivederla quando vuoi da Impostazioni › Generale.") {
            // Il cerchio dei colori parte dal pulsante "Salta" del dialogo (richiesta dell'utente).
            [.cancel(), DialogAction(title: "Salta", style: .strong, locatedAction: { Onboarding.shared.finish(from: $0) })]
        }
    }

    // MARK: Barra in alto

    /// Parte ferma in alto: avanzamento e forma del passaggio (la forma sparisce con la tastiera).
    private var header: some View {
        VStack(spacing: 0) {
            topBar
            if !keyboardVisible && !phoneLandscape {
                OnboardingHero(step: step)
                    .padding(.top, step == .welcome ? 24 : 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.7)))
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        // Sull'iPhone in orizzontale sopra il passaggio, non sopra la colonna della forma.
        .padding(.leading, phoneLandscape ? 280 : 0)
    }

    @ViewBuilder
    private var topBar: some View {
        if step != .welcome && step != .done {
            HStack(spacing: 8) {
                IconButton("arrowBack", label: "Indietro") { go(by: -1) }
                WavyProgress(value: Double(steps.firstIndex(of: step) ?? step.rawValue), total: Double(max(1, steps.count - 1)))
                    .animation(Motion.spatial, value: step)
                    .padding(.horizontal, 4)
                SkipButton(title: "Salta", style: .m3(.text, size: .xs), action: skip)
            }
            .padding(.horizontal, 12)
            .frame(height: 52)
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else {
            Color.clear.frame(height: 8)
        }
    }

    // MARK: Pagine

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome: OnboardingWelcomePage(next: { go(by: 1) }, skip: skip)
        case .colors: OnboardingColorsPage(next: { go(by: 1) })
        case .interface: OnboardingInterfacePage(next: { go(by: 1) })
        case .dashboard: OnboardingDashboardPage(next: { go(by: 1) })
        case .features: OnboardingFeaturesPage(next: { go(by: 1) })
        case .notifications: OnboardingNotificationsPage(next: { go(by: 1) })
        case .classeviva: OnboardingClassevivaPage(next: { go(by: 1) })
        case .bcw: OnboardingBCWPage(next: { go(by: 1) })
        case .timetable: OnboardingTimetablePage(next: { go(by: 1) })
        case .done: OnboardingDonePage { Onboarding.shared.finish(from: $0) }
        }
    }

    /// I passaggi che si vedono: l'orario dalle lezioni solo con la scheda Orario (scelta in "Cosa ti
    /// serve?"), con un account da cui leggere le lezioni e se un orario non c'è già.
    private var steps: [OnboardingStep] {
        OnboardingStep.allCases.filter { candidate in
            candidate != .timetable || (timetableAllowed && !hasTimetable)
        }
    }

    private var timetableAllowed: Bool {
        model.preferences.showsTimetableTab && model.phase == .signedIn
    }

    private func go(by delta: Int) {
        // Prima del passaggio dell'orario si guarda se l'orario c'è già: con l'account BCW appena aperto
        // può essere sul server e non ancora su questo dispositivo.
        if delta > 0, step == .bcw, timetableAllowed {
            guard !checkingTimetable else { return }
            checkingTimetable = true
            Task {
                hasTimetable = await model.hasTimetableData()
                checkingTimetable = false
                advance(by: delta)
            }
            return
        }
        advance(by: delta)
    }

    private func advance(by delta: Int) {
        let target = delta > 0 ? steps.first { $0.rawValue > step.rawValue } : steps.last { $0.rawValue < step.rawValue }
        guard let target else { return }
        Haptics.selection()
        forward = delta > 0
        hideKeyboard()
        DispatchQueue.main.async {
            withAnimation(Motion.spatialSlow) { step = target }
        }
    }

    /// "Salta" (in alto) e "Salta introduzione" (accoglienza) chiedono prima conferma, tranne quando
    /// l'introduzione è rivista con un accesso già fatto (richiesta dell'utente, 4.1): allora il cerchio
    /// dei colori parte subito dal pulsante toccato (`point`).
    private func skip(from point: CGPoint?) {
        hideKeyboard()
        if skipsWithoutConfirmation {
            Onboarding.shared.finish(from: point)
        } else {
            confirmingSkip = true
        }
    }

    /// Rivista (dalle Impostazioni) con un account Classeviva, la demo o l'account BCW già aperti: saltarla
    /// riporta all'app com'era. Rivista dall'accesso, o alla prima apertura, la conferma resta.
    private var skipsWithoutConfirmation: Bool {
        Onboarding.shared.isReplay && (model.phase == .signedIn || model.isCloud)
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Forma in cima

/// La forma di ogni passaggio, che si trasforma nella successiva e ruota lentamente, con l'icona al
/// centro e altre due forme più piccole attorno. Nell'accoglienza al centro c'è il logo.
private struct OnboardingHero: View {
    let step: OnboardingStep
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Le due forme piccole: forma e posizione (in frazioni della misura) per ogni passaggio.
    private var satellites: [(shape: MaterialShapeName, x: CGFloat, y: CGFloat, size: CGFloat, fill: Color)] {
        let index = step.rawValue
        let a: [MaterialShapeName] = [.pill, .gem, .cookie6Sided, .pentagon, .sunny, .clover4Leaf, .puffyDiamond, .arch, .pill, .flower]
        let b: [MaterialShapeName] = [.cookie9Sided, .pill, .sunny, .gem, .puffy, .softBoom, .pill, .cookie7Sided, .clover4Leaf, .clover8Leaf]
        let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1
        // Con la forma grande più vicine e più piccole: non devono toccare i bordi dello schermo.
        if step.heroSize >= 190 {
            return [(a[index], 0.56 * side, -0.42, 0.24, Theme.secondaryContainer),
                    (b[index], -0.6 * side, 0.36, 0.3, Theme.tertiaryContainer)]
        }
        return [(a[index], 0.62 * side, -0.42, 0.3, Theme.secondaryContainer),
                (b[index], -0.66 * side, 0.34, 0.38, Theme.tertiaryContainer)]
    }

    var body: some View {
        let size = step.heroSize
        ZStack {
            ForEach(Array(satellites.enumerated()), id: \.offset) { _, item in
                MorphShape(item.shape)
                    .fill(item.fill)
                    .frame(width: size * item.size, height: size * item.size)
                    .rotationEffect(.degrees(turning ? -360 : 0))
                    .animation(.linear(duration: 26).repeatForever(autoreverses: false), value: turning)
                    .offset(x: size * item.x, y: size * item.y)
            }
            MorphShape(step.shape)
                .fill(Theme.primaryContainer)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(.linear(duration: 40).repeatForever(autoreverses: false), value: turning)
                .frame(width: size, height: size)
            if let icon = step.icon {
                Icon(icon, size: size * 0.4)
                    .foregroundStyle(Theme.onPrimaryContainer)
                    .id(icon)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else {
                BCWLogo(size: 46, stacked: true)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .frame(height: size + 8)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion, ThemeStore.shared.motion != .reduced else { return }
            turning = true
        }
    }
}

// MARK: - Comparsa a scaglioni

/// Gli elementi di una pagina salgono e compaiono uno dopo l'altro.
private struct Staggered: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 22)
            .scaleEffect(shown ? 1 : 0.97)
            .onAppear {
                withAnimation(Motion.spatialSlow.delay(0.05 + Double(index) * 0.055)) { shown = true }
            }
    }
}

private extension View {
    func staggered(_ index: Int) -> some View { modifier(Staggered(index: index)) }
}

// MARK: - Parti comuni

/// Titolo, spiegazione e contenuto che scorrono, con le azioni ferme in fondo.
private struct OnboardingPage<Content: View, Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Titolo e spiegazione centrati, sotto la forma (richiesta dell'utente, 4.1).
                    VStack(spacing: 8) {
                        Text(title)
                            .font(.m3(32, weight: 500, rounded: true))
                            .tracking(-0.3)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(subtitle)
                            .font(.m3(15))
                            .foregroundStyle(Theme.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .staggered(0)
                    content()
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .tracksPageScroll()
            VStack(spacing: 8) {
                actions()
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }
}

/// Il pulsante principale: "Continua" con la freccia.
private struct NextButton: View {
    var title = "Continua"
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                Icon("arrowBack", size: 22)
                    .rotationEffect(.degrees(180))
                    .accessibilityHidden(true)
            }
            .opacity(isLoading ? 0 : 1)
            .overlay {
                if isLoading { LoadingIndicator(size: 24, color: Theme.onPrimary) }
            }
        }
        .buttonStyle(.m3(.filled, size: .m, wide: true))
        .accessibilityLabel(title)
    }
}

// MARK: - Benvenuto

/// Pulsante "Salta": passa all'azione il suo centro nella finestra, da cui parte il cerchio dei colori.
private struct SkipButton: View {
    let title: String
    let style: M3ButtonStyle
    let action: (CGPoint?) -> Void
    /// Letto solo al tocco: non osservato, così le transizioni dei passaggi non ridisegnano il pulsante.
    @State private var frame = UnobservedValue(CGRect.zero)

    var body: some View {
        Button(title) {
            let frame = frame.value
            action(frame == .zero ? nil : CGPoint(x: frame.midX, y: frame.midY))
        }
        .buttonStyle(style)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame.value = $0 }
    }
}

private struct OnboardingWelcomePage: View {
    let next: () -> Void
    let skip: (CGPoint?) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            VStack(spacing: 12) {
                Text("Ciao! Questa è BCW")
                    .font(.m3(36, weight: 500, rounded: true))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                    .staggered(0)
                Text("Better ClasseViVa: voti, compiti, orario e comunicazioni di Classeviva, in un'app fatta su misura per te.")
                    .font(.m3(16))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .staggered(1)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 16)
            VStack(spacing: 8) {
                NextButton(title: "Inizia", action: next)
                    .staggered(2)
                SkipButton(title: "Salta introduzione", style: .m3(.text, size: .m, wide: true), action: skip)
                    .staggered(3)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        // Prepara i colori: il primo calcolo carica JavaScriptCore e farebbe aspettare il primo tocco.
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            OnboardingColorsPage.prepare()
        }
    }
}

// MARK: - Colori

private struct OnboardingColorsPage: View {
    @Environment(\.colorScheme) private var colorScheme
    let next: () -> Void
    /// Le forme dei campioni: ogni colore la sua.
    private static let shapes: [MaterialShapeName] = [.cookie9Sided, .sunny, .clover4Leaf, .cookie6Sided, .gem,
                                                      .softBurst, .flower, .puffy, .cookie12Sided, .pentagon]
    @State private var chosen = !ThemeStore.shared.isMonochrome
    @State private var pickingColor = false
    @State private var customColor: Color = .blue
    @State private var customFrame = CGRect.zero
    /// Non osservata: durante la transizione del passaggio cambia a ogni fotogramma e serve solo al tocco.
    @State private var nextFrame = UnobservedValue(CGRect.zero)

    static func prepare() {
        for preset in accentPresets {
            _ = ThemeStore.shared.swatch(preset.hex, dark: false)
            _ = ThemeStore.shared.swatch(preset.hex, dark: true)
        }
        ThemeStore.shared.prepareScheme(accents: accentPresets.map(\.hex))
    }

    var body: some View {
        let theme = ThemeStore.shared
        let accent = ThemeStore.normalize(theme.accentColor) ?? defaultAccent
        let isCustom = !accentPresets.contains { $0.hex == accent }
        // Rivedendo l'introduzione: il colore di prima ha un bordo attorno alla sua forma.
        let previous = Onboarding.shared.previousAccent
        let previousIsCustom = previous.map { hex in !accentPresets.contains { $0.hex == hex } } ?? false
        OnboardingPage(title: "Scegli i tuoi colori",
                       subtitle: previous == nil
                       ? "Da qui comincia tutto: l'app prende il colore che tocchi. Potrai cambiarlo quando vuoi in Impostazioni › Aspetto."
                       : "Da qui comincia tutto: l'app prende il colore che tocchi. Quello con il bordo è il colore che hai ora.") {
            // Quattro per riga, ognuna distribuita con lo stesso spazio (come BCW per Android): l'ultima,
            // più corta, resta centrata invece di lasciare un campione da solo a sinistra.
            EvenRows(perRow: 4, rowSpacing: 16) {
                ForEach(Array(accentPresets.enumerated()), id: \.element.hex) { index, preset in
                    ThemeSwatchButton(title: preset.name.replacingOccurrences(of: " (BCW)", with: ""),
                                      shape: Self.shapes[index % Self.shapes.count],
                                      colors: theme.swatch(preset.hex, dark: colorScheme == .dark),
                                      selected: chosen && preset.hex == accent,
                                      previous: preset.hex == previous) { frame in
                        choose(preset.hex, from: frame)
                    }
                    .staggered(index + 1)
                }
                ThemeSwatchButton(title: "Altro", shape: .arch, colors: nil, selected: chosen && isCustom,
                                  previous: previousIsCustom) { frame in
                    customFrame = frame
                    pickingColor = true
                }
                .staggered(accentPresets.count + 1)
            }
        } actions: {
            NextButton(action: proceed)
                .disabled(!chosen && previous == nil)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { nextFrame.value = $0 }
        }
        .sheet(isPresented: $pickingColor, onDismiss: chooseCustom) {
            SystemColorPicker(color: $customColor)
                .ignoresSafeArea()
        }
        .onAppear {
            if chosen { customColor = Color(platformColor: PlatformColor(hex: Int(accent.dropFirst(), radix: 16) ?? 0)) }
        }
    }

    private func choose(_ hex: String, from frame: CGRect) {
        ThemeReveal.perform(from: CGPoint(x: frame.midX, y: frame.midY)) {
            ThemeStore.shared.isMonochrome = false
            ThemeStore.shared.accentColor = hex
            chosen = true
        }
    }

    /// "Continua": rivedendo l'introduzione senza scegliere un colore si tiene quello di prima, che
    /// torna con il cerchio dal pulsante.
    private func proceed() {
        if !chosen, let previous = Onboarding.shared.previousAccent {
            let frame = nextFrame.value
            ThemeReveal.perform(from: frame == .zero ? nil : CGPoint(x: frame.midX, y: frame.midY)) {
                ThemeStore.shared.isMonochrome = false
                ThemeStore.shared.accentColor = previous
                chosen = true
            }
        }
        next()
    }

    private func chooseCustom() {
        guard let hex = customColor.hexString else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { choose(hex, from: customFrame) }
    }
}

/// Righe di al massimo `perRow` elementi, ognuna con lo stesso spazio prima, tra e dopo gli elementi
/// (come `FlowRow` con `Arrangement.SpaceEvenly` nell'introduzione di BCW per Android): l'ultima riga,
/// più corta, resta centrata.
private struct EvenRows: Layout {
    var perRow: Int
    var rowSpacing: CGFloat

    /// Elementi per riga: `perRow`, o meno se non ci stanno (schermi da 320 punti, Zoom dello schermo).
    private func columns(_ subviews: Subviews, width: CGFloat?) -> Int {
        let item = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        guard let width, item > 0 else { return perRow }
        return max(1, min(perRow, Int(width / item)))
    }

    private func rows(_ subviews: Subviews, width: CGFloat?) -> [Subviews.SubSequence] {
        let perRow = columns(subviews, width: width)
        return stride(from: 0, to: subviews.count, by: perRow).map { subviews[$0..<min($0 + perRow, subviews.count)] }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? (sizes.map(\.width).max() ?? 0) * CGFloat(perRow)
        let heights = rows(subviews, width: proposal.width).map { row in row.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0 }
        return CGSize(width: width, height: heights.reduce(0, +) + rowSpacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let sizes = row.map { $0.sizeThatFits(.unspecified) }
            let gap = max(0, (bounds.width - sizes.reduce(0) { $0 + $1.width }) / CGFloat(sizes.count + 1))
            var x = bounds.minX + gap
            for (subview, size) in zip(row, sizes) {
                subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + gap
            }
            y += (sizes.map(\.height).max() ?? 0) + rowSpacing
        }
    }
}

/// Un colore del tema: una forma di M3 Expressive con il primario sopra, il secondario e il terziario
/// sotto. Il cerchio dei colori parte da qui.
private struct ThemeSwatchButton: View {
    let title: String
    let shape: MaterialShapeName
    /// Primario, secondario, terziario; `nil` = arcobaleno (un colore qualsiasi).
    let colors: [Color]?
    let selected: Bool
    /// Il colore di prima (rivedendo l'introduzione): un contorno leggero che segue la forma del campione,
    /// a 4 punti dal bordo anche quando il campione si ingrandisce.
    var previous = false
    let action: (CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        let side: CGFloat = selected ? 60 : 54
        Button {
            action(frame)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if previous {
                        MaterialShapeOutline(shape, distance: 5)
                            .stroke(Theme.outline, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                            .frame(width: side + 10, height: side + 10)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                    swatch
                        .clipShape(MaterialShape(shape))
                        .frame(width: side, height: side)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                    if selected {
                        Icon("check", size: 20)
                            .foregroundStyle(Theme.ink)
                            .frame(width: 28, height: 28)
                            .background(Theme.surfaceContainerLowest, in: .circle)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .frame(width: 74, height: 74)
                Text(title)
                    .font(.m3(12, weight: selected || previous ? 700 : 500))
                    .foregroundStyle(selected || previous ? Theme.ink : Theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 76)
            .contentShape(.rect)
        }
        .buttonStyle(SwatchPressStyle())
        .animation(Motion.spatial, value: selected)
        .accessibilityLabel(title)
        .accessibilityValue(previous ? "Colore attuale" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var swatch: some View {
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
    }

    private struct SwatchPressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.9 : 1)
                .animation(Motion.spatialFast, value: configuration.isPressed)
        }
    }
}

// MARK: - Interfaccia

private struct OnboardingInterfacePage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var modeFrame = CGRect.zero

    var body: some View {
        OnboardingPage(title: "Com'è la tua app?",
                       subtitle: WindowClass.isPad
                       ? "Chiara o scura, con quale stile e quanto spazio nella barra laterale. Si cambia anche dopo, in Impostazioni › Aspetto."
                       : "Chiara o scura, e con quale stile. Si cambia anche dopo, in Impostazioni › Aspetto.") {
            VStack(alignment: .leading, spacing: 8) {
                ListHeader("Tema")
                ConnectedButtonGroup(selection: appearance, values: AppearanceMode.allCases, height: 64) { mode, _ in
                    VStack(spacing: 2) {
                        Icon(icon(mode), size: 22)
                        Text(mode.title)
                            .font(.m3(13, weight: 600))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(mode.title)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { modeFrame = $0 }
            }
            .staggered(1)

            VStack(alignment: .leading, spacing: 8) {
                ListHeader("Stile dell'interfaccia")
                HStack(spacing: 10) {
                    PreviewChoice(title: "Material 3", subtitle: "Espressivo", selected: !ThemeStore.shared.liquidGlass) {
                        setGlass(false)
                    } preview: {
                        InterfaceStylePreview(isGlass: false)
                    }
                    PreviewChoice(title: "Liquid Glass", subtitle: "Vetro nativo", selected: ThemeStore.shared.liquidGlass) {
                        setGlass(true)
                    } preview: {
                        InterfaceStylePreview(isGlass: true)
                    }
                }
            }
            .staggered(2)

            // Sull'iPad, con Material 3 (con Liquid Glass la barra laterale è quella di sistema), la
            // spaziatura della barra di navigazione, come nell'introduzione della versione web.
            if WindowClass.isPad && !ThemeStore.shared.liquidGlass {
                VStack(alignment: .leading, spacing: 8) {
                    ListHeader("Barra laterale")
                    HStack(spacing: 10) {
                        ForEach(RailDensity.allCases) { density in
                            PreviewChoice(title: density.title, subtitle: density.subtitle,
                                          selected: ThemeStore.shared.railDensity == density) {
                                setRailDensity(density)
                            } preview: {
                                RailDensityPreview(density: density)
                            }
                        }
                    }
                }
                .staggered(3)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        } actions: {
            NextButton(action: next)
        }
    }

    private func setRailDensity(_ density: RailDensity) {
        guard ThemeStore.shared.railDensity != density else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { ThemeStore.shared.railDensity = density }
    }

    private func icon(_ mode: AppearanceMode) -> String {
        switch mode {
        case .system: "contrast"
        case .light: "sun"
        case .dark: "circleFill"
        }
    }

    /// Anche chiaro e scuro arrivano con il cerchio, dal pulsante toccato.
    private var appearance: Binding<AppearanceMode> {
        Binding { model.preferences.appearance } set: { mode in
            let index = AppearanceMode.allCases.firstIndex(of: mode) ?? 0
            let width = modeFrame.width / CGFloat(AppearanceMode.allCases.count)
            ThemeReveal.perform(from: CGPoint(x: modeFrame.minX + width * (CGFloat(index) + 0.5), y: modeFrame.midY)) {
                model.preferences.appearance = mode
            }
        }
    }

    private func setGlass(_ glass: Bool) {
        guard ThemeStore.shared.liquidGlass != glass else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { ThemeStore.shared.liquidGlass = glass }
    }
}

/// Una scelta tra due, in una card grande con un'anteprima stilizzata.
private struct PreviewChoice<Preview: View>: View {
    let title: String
    let subtitle: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let preview: () -> Preview

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                preview()
                    .frame(height: 124)
                    .frame(maxWidth: .infinity)
                    .background(Theme.surfaceContainerHigh, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
                    .clipShape(.rect(cornerRadius: Theme.radii.l, style: .continuous))
                // Titolo e sottotitolo centrati sotto l'anteprima (richiesta dell'utente).
                VStack(alignment: .center, spacing: 2) {
                    Text(title)
                        .font(.m3(15, weight: 650))
                        .foregroundStyle(selected ? Theme.onSecondaryContainer : Theme.ink)
                    Text(subtitle)
                        .font(.m3(12))
                        .foregroundStyle(selected ? Theme.onSecondaryContainer.opacity(0.85) : Theme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
            }
            .padding(10)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(selected ? Theme.secondaryContainer : Theme.surfaceContainerLow,
                        in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radii.xl, style: .continuous)
                    .strokeBorder(selected ? Theme.primary : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Icon("checkCircleFill", size: 24)
                        .foregroundStyle(Theme.primary)
                        .background(Theme.surfaceContainerLowest, in: .circle)
                        .padding(16)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .contentShape(.rect(cornerRadius: Theme.radii.xl))
        }
        .buttonStyle(.pressable(radius: Theme.radii.xl, pressed: Theme.radii.l))
        .animation(Motion.spatial, value: selected)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Anteprima di uno stile dell'interfaccia: righe finte e, in basso, la barra (pillola piena o vetro).
/// Sull'iPad con la finestra larga un iPad disegnato con il layout vero dell'iPad (`PadInterfacePreview`);
/// nella finestra stretta l'iPad usa il layout del telefono, e così l'anteprima.
private struct InterfaceStylePreview: View {
    let isGlass: Bool
    @Environment(\.windowClass) private var windowClass
    @Environment(\.windowIsLandscape) private var landscape

    var body: some View {
        if let padLandscape {
            PadInterfacePreview(isGlass: isGlass, landscape: padLandscape)
        } else {
            phone
        }
    }

    /// `nil`: il telefono; altrimenti l'iPad, in orizzontale o in verticale.
    private var padLandscape: Bool? {
        #if DEBUG
        // Per le prove (anche sull'iPhone): `-BCWOnboardingPadPreview landscape|portrait|phone`.
        switch UserDefaults.standard.string(forKey: "BCWOnboardingPadPreview") {
        case "landscape": return true
        case "portrait": return false
        case "phone": return nil
        default: break
        }
        #endif
        return windowClass == .regular ? landscape : nil
    }

    private var phone: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(Theme.onSurfaceVariant.opacity(0.35)).frame(width: 52, height: 8)
                RoundedRectangle(cornerRadius: 8).fill(Theme.primaryContainer).frame(height: 30)
                RoundedRectangle(cornerRadius: 8).fill(Theme.surfaceContainerHighest).frame(height: 30)
                RoundedRectangle(cornerRadius: 8).fill(Theme.surfaceContainerHighest).frame(height: 30)
            }
            .padding(10)
            .frame(maxHeight: .infinity, alignment: .top)
            if isGlass {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle().fill(index == 0 ? Theme.primary : Theme.onSurfaceVariant.opacity(0.55)).frame(width: 12, height: 12)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 30)
                .glassEffect(.regular, in: .capsule)
                .padding(.bottom, 8)
            } else {
                HStack(spacing: 6) {
                    Capsule().fill(Theme.primary).frame(width: 30, height: 20)
                    ForEach(0..<2, id: \.self) { _ in
                        Capsule().fill(Theme.onSurfaceVariant.opacity(0.45)).frame(width: 16, height: 6)
                    }
                }
                .padding(.horizontal, 5)
                .frame(height: 30)
                .background {
                    Capsule().fill(Theme.surfaceContainerLowest)
                        .shadow(color: Theme.shadow.opacity(0.2), radius: 5, y: 2)
                }
                .padding(.bottom, 8)
            }
        }
    }
}

/// Un iPad disegnato con il layout dell'app sulla finestra larga (richiesta dell'utente, 4.1). Material 3:
/// barra superiore (logo, ricerca, avatar), barra di navigazione a sinistra e pagina in un pannello con
/// gli angoli su `surfaceContainer`. Liquid Glass: barra laterale di vetro con le sezioni e barra delle
/// schede di vetro in alto, sopra la pagina. In orizzontale la pagina ha due colonne (pagine affiancate);
/// in verticale l'iPad esce dal fondo dell'anteprima.
private struct PadInterfacePreview: View {
    let isGlass: Bool
    let landscape: Bool

    private static let bezel: CGFloat = 4
    /// Lunghezza dei nomi delle sezioni nella barra laterale di vetro.
    private static let sectionWidths: [CGFloat] = [18, 14, 20, 12, 16, 19, 13]

    var body: some View {
        let size = landscape ? CGSize(width: 160, height: 112) : CGSize(width: 106, height: 148)
        // In una sovrapposizione: in verticale l'iPad è più alto dell'anteprima, che non deve crescere.
        Color.clear.overlay(alignment: landscape ? .center : .top) {
            screen
                .frame(width: size.width - Self.bezel * 2, height: size.height - Self.bezel * 2)
                .clipShape(.rect(cornerRadius: 8, style: .continuous))
                .padding(Self.bezel)
                .background(Theme.onSurfaceVariant.opacity(0.8), in: .rect(cornerRadius: 12, style: .continuous))
                .padding(.top, landscape ? 0 : 12)
        }
        .animation(Motion.spatial, value: landscape)
    }

    @ViewBuilder
    private var screen: some View {
        if isGlass { glassScreen } else { materialScreen }
    }

    // MARK: Material 3

    private var materialScreen: some View {
        VStack(spacing: 3) {
            // Barra superiore: logo, ricerca generale, avatar.
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Theme.brand).frame(width: 13, height: 5)
                Capsule().fill(Theme.surfaceContainerHighest).frame(maxWidth: 64).frame(height: 8)
                Spacer(minLength: 0)
                Circle().fill(Theme.primaryContainer).frame(width: 8, height: 8)
            }
            .frame(height: 10)
            .padding(.horizontal, 2)
            HStack(alignment: .top, spacing: 3) {
                // Barra di navigazione con le etichette brevi.
                VStack(spacing: 5) {
                    ForEach(0..<4, id: \.self) { index in
                        VStack(spacing: 1.5) {
                            Capsule()
                                .fill(index == 0 ? Theme.secondaryContainer : Theme.onSurfaceVariant.opacity(0.35))
                                .frame(width: index == 0 ? 13 : 6, height: 6)
                            Capsule().fill(Theme.onSurfaceVariant.opacity(0.3)).frame(width: 8, height: 1.5)
                        }
                    }
                }
                .frame(width: 18)
                .padding(.top, 2)
                // La pagina nel pannello.
                HStack(alignment: .top, spacing: 4) {
                    if landscape {
                        VStack(alignment: .leading, spacing: 3) {
                            pageTitle
                            weekRow
                            row(Theme.surfaceContainerHighest, height: 8)
                            row(Theme.surfaceContainerHighest, height: 8)
                        }
                        .frame(width: 42)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        if !landscape {
                            pageTitle
                            weekRow
                        }
                        row(Theme.primaryContainer, height: 16)
                        row(Theme.surfaceContainerHighest, height: 10)
                        row(Theme.surfaceContainerHighest, height: 10)
                    }
                    .padding(.top, landscape ? 9 : 0)
                }
                .padding(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.surface, in: .rect(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.surfaceContainer)
    }

    // MARK: Liquid Glass

    private var glassScreen: some View {
        HStack(alignment: .top, spacing: 4) {
            // Barra laterale di vetro: logo e account, poi le sezioni.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Theme.brand).frame(width: 10, height: 4)
                    Spacer(minLength: 0)
                    Circle().fill(Theme.primaryContainer).frame(width: 6, height: 6)
                }
                .padding(.bottom, 2)
                ForEach(0..<7, id: \.self) { index in
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(index == 0 ? Theme.primary : Theme.onSurfaceVariant.opacity(0.5))
                            .frame(width: 5, height: 5)
                        Capsule()
                            .fill(index == 0 ? Theme.primary.opacity(0.7) : Theme.onSurfaceVariant.opacity(0.3))
                            .frame(width: Self.sectionWidths[index] * (landscape ? 1 : 0.7), height: 2)
                    }
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, minHeight: 7, alignment: .leading)
                    .background(index == 0 ? Theme.primary.opacity(0.14) : .clear, in: .capsule)
                }
            }
            .padding(4)
            .frame(width: landscape ? 44 : 34)
            .frame(maxHeight: .infinity, alignment: .top)
            .glassEffect(.regular, in: .rect(cornerRadius: 6, style: .continuous))
            // La pagina, con la barra delle schede di vetro in alto e il titolo grande sotto.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Capsule().fill(Theme.primary).frame(width: 9, height: 5)
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Theme.onSurfaceVariant.opacity(0.5)).frame(width: 4, height: 4)
                    }
                }
                .padding(.horizontal, 5)
                .frame(height: 11)
                .glassEffect(.regular, in: .capsule)
                .frame(maxWidth: .infinity)
                pageTitle
                HStack(alignment: .top, spacing: 4) {
                    if landscape {
                        VStack(spacing: 3) {
                            weekRow
                            row(Theme.surfaceContainerHighest, height: 8)
                            row(Theme.surfaceContainerHighest, height: 8)
                        }
                        .frame(width: 34)
                    }
                    VStack(spacing: 3) {
                        if !landscape { weekRow }
                        row(Theme.primaryContainer, height: 16)
                        row(Theme.surfaceContainerHighest, height: 10)
                        row(Theme.surfaceContainerHighest, height: 10)
                    }
                }
            }
            .padding(.top, 2)
            .padding(.trailing, 3)
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
    }

    // MARK: Parti

    private var pageTitle: some View {
        Capsule().fill(Theme.onSurfaceVariant.opacity(0.45)).frame(width: 26, height: 5)
    }

    /// La settimana: il giorno scelto pieno.
    private var weekRow: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: index == 1 ? 4 : 2, style: .continuous)
                    .fill(index == 1 ? Theme.primary : Theme.surfaceContainerHighest)
                    .frame(height: 8)
            }
        }
    }

    private func row(_ fill: Color, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(fill).frame(height: height)
    }
}

/// La barra laterale in piccolo con il pannello della pagina accanto (come `railPreview` della versione
/// web): le voci, la prima scelta, e i titoli dei gruppi alla distanza della spaziatura, a metà misura.
struct RailDensityPreview: View {
    let density: RailDensity

    private enum Row { case item(width: CGFloat, selected: Bool), header }
    private static let rows: [Row] = [.item(width: 0.62, selected: true), .item(width: 0.44, selected: false),
                                      .item(width: 0.36, selected: false), .header, .item(width: 0.58, selected: false),
                                      .item(width: 0.7, selected: false), .header, .item(width: 0.52, selected: false),
                                      .item(width: 0.4, selected: false), .header, .item(width: 0.46, selected: false),
                                      .item(width: 0.6, selected: false), .item(width: 0.38, selected: false),
                                      .item(width: 0.54, selected: false)]

    var body: some View {
        let height = density.itemHeight / 2
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: density.itemSpacing / 2) {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { _, row in
                    switch row {
                    case let .item(width, selected):
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(selected ? Theme.onSecondaryContainer : Theme.onSurfaceVariant.opacity(0.6))
                                .frame(width: 9, height: 9)
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(selected ? Theme.onSecondaryContainer : Theme.onSurfaceVariant.opacity(0.35))
                                    .frame(width: proxy.size.width * width, height: 4)
                                    .frame(maxHeight: .infinity)
                            }
                        }
                        .padding(.horizontal, 7)
                        .frame(height: height)
                        .background(selected ? Theme.secondaryContainer : .clear, in: .capsule)
                    case .header:
                        Capsule()
                            .fill(Theme.onSurfaceVariant.opacity(0.28))
                            .frame(width: 26, height: 3)
                            .padding(.leading, 7)
                            .padding(.top, density.headerInsets.top / 2)
                            .padding(.bottom, density.headerInsets.bottom / 2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Theme.onSurfaceVariant.opacity(0.35)).frame(width: 26, height: 5)
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Theme.surfaceContainerHighest).frame(height: 10)
                }
            }
            .padding(7)
            .frame(width: 48, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.surface, in: UnevenRoundedRectangle(topLeadingRadius: 8, style: .continuous))
        }
        .padding(.top, 8)
        .padding(.leading, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surfaceContainer)
        .clipped()
    }
}

// MARK: - Dashboard

private struct OnboardingDashboardPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    var body: some View {
        OnboardingPage(title: "Come vuoi la Dashboard?",
                       subtitle: "È la prima cosa che vedi: i prossimi compiti, le verifiche e gli eventi. Si cambia anche dopo, in Impostazioni › Dashboard.") {
            HStack(spacing: 10) {
                PreviewChoice(title: "Lista", subtitle: "Vista compatta", selected: model.preferences.dashboardMode == .list) {
                    choose(.list)
                } preview: {
                    DashboardModePreview(mode: .list)
                }
                PreviewChoice(title: "Calendario", subtitle: "Vista estesa", selected: model.preferences.dashboardMode == .calendar) {
                    choose(.calendar)
                } preview: {
                    DashboardModePreview(mode: .calendar)
                }
            }
            .staggered(1)
        } actions: {
            NextButton(action: next)
        }
    }

    private func choose(_ mode: DashboardMode) {
        guard model.preferences.dashboardMode != mode else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { model.preferences.dashboardMode = mode }
    }
}

/// Anteprima della Dashboard: la settimana con gli elementi del giorno, o il mese.
private struct DashboardModePreview: View {
    let mode: DashboardMode

    var body: some View {
        VStack(spacing: 6) {
            switch mode {
            case .list:
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { index in
                        RoundedRectangle(cornerRadius: index == 2 ? 11 : 5, style: .continuous)
                            .fill(index == 2 ? Theme.primary : Theme.surfaceContainerHighest)
                            .frame(height: 22)
                    }
                }
                RoundedRectangle(cornerRadius: 3).fill(Theme.onSurfaceVariant.opacity(0.35)).frame(width: 44, height: 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                row(Theme.primaryContainer)
                row(Theme.surfaceContainerHighest)
                row(Theme.surfaceContainerHighest)
            case .calendar:
                VStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { week in
                        HStack(spacing: 3) {
                            ForEach(0..<7, id: \.self) { day in
                                let selected = week == 1 && day == 3
                                RoundedRectangle(cornerRadius: selected ? 8 : 3, style: .continuous)
                                    .fill(selected ? Theme.primary : Theme.surfaceContainerHighest)
                                    .frame(height: 16)
                            }
                        }
                    }
                }
                row(Theme.primaryContainer)
                row(Theme.surfaceContainerHighest)
            }
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill).frame(height: 16)
    }
}

// MARK: - Funzioni

private struct OnboardingFeaturesPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    var body: some View {
        @Bindable var preferences = model.preferences
        OnboardingPage(title: "Cosa ti serve?",
                       subtitle: "Puoi tenere tutto così com'è: ogni scelta si cambia in Impostazioni.") {
            ListGroup("Orario") {
                ToggleRow("Scheda Orario", subtitle: "Il tuo orario settimanale, tra Dashboard e Voti", icon: "timetable",
                          isOn: $preferences.showsTimetableTab)
                // Senza la scheda Orario le due voci sotto sono spente e grigie (richiesta dell'utente, 4.1),
                // come in Impostazioni › Orario senza BCW+.
                let timetable = preferences.showsTimetableTab
                if model.liveActivities.areActivitiesEnabled {
                    // Spenta con la scheda Orario nascosta (`liveActivitiesSwitch`).
                    ToggleRow("Attività in diretta", subtitle: "La lezione in corso nella schermata di blocco", icon: "lockClock",
                              isOn: preferences.liveActivitiesSwitch)
                        .disabled(!timetable)
                        .opacity(timetable ? 1 : 0.5)
                        .animation(Motion.effects, value: timetable)
                }
                ToggleRow("Verifiche nell'orario", subtitle: "Segna nella lista le verifiche di Classeviva", icon: "test",
                          isOn: $preferences.timetableShowsTests)
                    .disabled(!timetable)
                    .opacity(timetable ? 1 : 0.5)
                    .animation(Motion.effects, value: timetable)
            }
            .staggered(1)
            ListGroup("Sicurezza") {
                ToggleRow("Blocca con \(BiometricLock.biometryName)", subtitle: "Ogni volta che torni nell'app", icon: "lock",
                          isOn: $preferences.useBiometrics)
            }
            .staggered(2)
        } actions: {
            NextButton(action: next)
        }
        .onChange(of: model.preferences.liveActivities) { model.liveActivities.sync() }
    }
}

// MARK: - Notifiche

/// "Non perderti le cose importanti" (4.1, prima le notifiche stavano in "Cosa ti serve?"): l'anteprima
/// delle notifiche, che cambia con le scelte, poi le novità, con sotto "Scegli le novità" (i tipi uno per
/// uno e i dettagli da nascondere, in un foglio), e a parte i promemoria (richiesta dell'utente).
private struct OnboardingNotificationsPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var notificationsDenied = false
    @State private var choosingNews = false

    var body: some View {
        @Bindable var preferences = model.preferences
        OnboardingPage(title: "Non perderti le cose importanti",
                       subtitle: "Nuovi voti, comunicazioni e compiti ti raggiungono anche con BCW chiusa. Si cambia anche dopo, in Impostazioni › Notifiche.") {
            NotificationsOverviewPreview(news: !preferences.newsNotifications.isEmpty,
                                         reminders: preferences.homeworkReminders,
                                         hidingDetails: preferences.notificationsHideDetails,
                                         reminderHour: preferences.reminderHour)
                .staggered(1)
            ListGroup {
                ToggleRow("Novità", subtitle: "Voti, comunicazioni, note, assenze e compiti", icon: "bellActive", isOn: newsBinding)
                Button {
                    choosingNews = true
                } label: {
                    // L'icona come quella dell'interruttore sopra (`NavigationRow` la mette in un cerchio).
                    ListRow("Scegli le novità", subtitle: newsSummary) {
                        FormIcon("tune")
                    } trailing: {
                        Icon("chevronRight", size: 20)
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
                .buttonStyle(.listRow)
            }
            .staggered(2)
            ListGroup {
                ToggleRow("Promemoria", subtitle: "La sera prima di compiti e verifiche", icon: "bell",
                          isOn: permission($preferences.homeworkReminders))
            }
            .staggered(3)
        } actions: {
            NextButton(action: next)
        }
        .sheet(isPresented: $choosingNews) { NewsChoicesSheet() }
        .onChange(of: model.preferences.homeworkReminders) { Task { await model.rescheduleReminders() } }
        .onChange(of: model.preferences.notificationsHideDetails) { Task { await model.rescheduleReminders() } }
        .onChange(of: model.preferences.newsNotifications) { NewsNotifications.scheduleBackgroundRefresh(model: model) }
        .m3Dialog("Notifiche disattivate", isPresented: $notificationsDenied,
                  message: "Per ricevere le notifiche consentile a BCW nelle Impostazioni di iOS.") {
            [.cancel("OK"), DialogAction(title: "Apri Impostazioni", style: .strong) { Platform.openNotificationSettings() }]
        }
    }

    /// Quanti tipi di novità sono accesi e se i dettagli sono nascosti.
    private var newsSummary: String {
        let count = model.preferences.newsNotifications.count
        let total = NewsKind.allCases.count
        let kinds = switch count {
        case total: "Tutti i tipi"
        case 0: "Nessun tipo"
        case 1: "1 tipo su \(total)"
        default: "\(count) tipi su \(total)"
        }
        return model.preferences.notificationsHideDetails ? "\(kinds), senza dettagli" : kinds
    }

    /// Accendendo una notifica iOS chiede il permesso; se viene negato, si rispegne.
    private func permission(_ binding: Binding<Bool>) -> Binding<Bool> {
        Binding { binding.wrappedValue } set: { isOn in
            binding.wrappedValue = isOn
            guard isOn else { return }
            Task {
                if !(await Reminders.requestAuthorization()) {
                    binding.wrappedValue = false
                    notificationsDenied = true
                }
            }
        }
    }

    private var newsBinding: Binding<Bool> {
        permission(Binding {
            !model.preferences.newsNotifications.isEmpty
        } set: { isOn in
            model.preferences.newsNotifications = isOn ? Set(NewsKind.allCases) : []
        })
    }
}

// MARK: - Classeviva

/// L'accesso a Classeviva, spiegato. Chi ha già un account vede "Sei già dentro" (schema dell'utente,
/// 4.1): un account in una card grande, più account in card una sotto l'altra, e può aggiungerne un
/// altro o uscire. Con più account "Esci da Classeviva…" fa scorrere le card e mostra "Esci" accanto a
/// ognuna, con "Esci da tutti" e "Annulla"; finché si sceglie, "Continua" è spento. Con l'account BCW
/// uscire vuol dire scollegare dall'account BCW, quindi si conferma sempre.
private struct OnboardingClassevivaPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var username = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var errorHelp: SupportTopic?
    @State private var choices: [LoginChoice] = []
    @State private var addingAccount = false
    /// "Esci da Classeviva…" con più account: le card scorrono e compare "Esci" accanto a ognuna.
    @State private var exiting = false
    @State private var pendingExit: PendingExit?
    @State private var unlinking = false
    @FocusState private var focused: Field?
    #if DEBUG
    /// Per le prove (solo l'aspetto, niente accesso né rete): `-BCWOnboardingAccounts N` mostra "Sei già
    /// dentro" con N account finti; "Esci" li toglie da questo elenco.
    @State private var previewAccounts: [SavedAccount]? = OnboardingDebug.accounts()
    #endif

    private enum Field { case username, password }

    /// Uscita da confermare: da un account o da tutti.
    private enum PendingExit: Identifiable {
        case account(SavedAccount)
        case all
        var id: String {
            switch self {
            case let .account(account): account.id
            case .all: "all"
            }
        }
    }

    private var isSignedIn: Bool {
        #if DEBUG
        if previewAccounts != nil { return true }
        #endif
        return model.phase == .signedIn && !model.isDemo
    }

    private var accounts: [SavedAccount] {
        #if DEBUG
        if let previewAccounts { return previewAccounts }
        #endif
        return model.accounts
    }

    var body: some View {
        OnboardingPage(title: isSignedIn ? "Sei già dentro" : "Accedi a Classeviva",
                       subtitle: isSignedIn ? (model.isCloud ? "Account Classeviva abbinati all'account BCW" : "Account Classeviva")
                           : "Usa le stesse credenziali del registro: codice utente (o email) e password. Restano solo su questo dispositivo, nel Portachiavi, e vanno soltanto ai server di Classeviva.") {
            if isSignedIn {
                signedInContent
                    .staggered(1)
            } else {
                form
                    .staggered(1)
            }
        } actions: {
            if isSignedIn {
                NextButton(action: next)
                    .disabled(exiting || unlinking)
            } else {
                NextButton(title: model.isCloud ? "Abbina" : "Accedi", isLoading: isLoading, action: signIn)
                    .disabled(username.isEmpty || password.isEmpty || isLoading)
                if !keyboardOpen {
                    HStack(spacing: 8) {
                        Button {
                            model.startDemo()
                            next()
                        } label: {
                            Label { Text("Prova la demo") } icon: { Icon("sparkles") }
                        }
                        .buttonStyle(.m3(.tonal, size: .s, wide: true))
                        Button("Più tardi", action: next)
                            .buttonStyle(.m3(.text, size: .s, wide: true))
                    }
                }
            }
        }
        .animation(Motion.spatial, value: errorMessage)
        .animation(Motion.spatial, value: exiting)
        .animation(Motion.spatial, value: model.accounts.map(\.id))
        .sheet(isPresented: Binding(get: { !choices.isEmpty }, set: { if !$0 { choices = [] } })) {
            ProfileChoiceSheet(choices: choices) { choice in
                choices = []
                signIn(ident: choice.ident)
            }
            .m3Detents([.medium, .large])
        }
        .sheet(isPresented: $addingAccount) {
            AddAccountSheet { addingAccount = false }
        }
        // Con un account solo non si sceglie più niente.
        .onChange(of: accounts.count) { _, count in if count < 2 { exiting = false } }
        #if DEBUG
        .onAppear {
            if let injected = OnboardingDebug.loginError() {
                errorMessage = injected.message
                errorHelp = injected.help
            }
        }
        #endif
        .m3Dialog(exitTitle, isPresented: Binding(get: { pendingExit != nil }, set: { if !$0 { pendingExit = nil } }),
                  message: exitMessage) {
            let request = pendingExit
            return [.cancel(), DialogAction(title: model.isCloud ? "Scollega" : "Esci", style: .destructive) {
                if let request { perform(request) }
            }]
        }
    }

    private var keyboardOpen: Bool { focused != nil }

    private var form: some View {
        VStack(spacing: 10) {
            LoginField(icon: "person", focused: focused == .username) {
                TextField("Codice utente o email", text: $username)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .username)
                    .submitLabel(.next)
                    .onSubmit { focused = .password }
            }
            LoginField(icon: "key", focused: focused == .password) {
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .focused($focused, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(signIn)
            }
            if let errorMessage {
                LoginErrorBox(message: errorMessage, help: errorHelp)
            }
            Text("BCW non è affiliata a Gruppo Spaggiari Parma.")
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
        }
    }

    // MARK: Già dentro

    @ViewBuilder
    private var signedInContent: some View {
        let accounts = self.accounts
        let cloud = model.isCloud
        VStack(spacing: 12) {
            if accounts.count <= 1 {
                OnboardingAccountHero(initials: model.card?.initials ?? accounts.first?.initials ?? String(model.displayName.prefix(1)),
                                      name: model.card == nil ? accounts.first?.name ?? model.displayName : model.displayName,
                                      detail: model.card?.schoolDescription ?? accounts.first?.school)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(accounts.enumerated()), id: \.element.id) { index, account in
                        accountRow(account, index: index)
                    }
                }
            }
            if let errorMessage {
                LoginErrorBox(message: errorMessage, help: errorHelp)
            }
            if exiting {
                Button(role: .destructive) {
                    pendingExit = .all
                } label: {
                    Text(cloud ? "Scollega tutti" : "Esci da tutti")
                }
                .buttonStyle(.m3(.danger, size: .s, wide: true))
                .transition(.opacity)
                Button("Annulla") {
                    Haptics.selection()
                    exiting = false
                }
                .buttonStyle(.m3(.outlined, size: .s, wide: true))
                .transition(.opacity)
            } else {
                Button {
                    addingAccount = true
                } label: {
                    Label { Text(cloud ? "Abbina un altro account" : "Aggiungi account") } icon: { Icon("plus") }
                }
                .buttonStyle(.m3(.tonal, size: .s, wide: true))
                .transition(.opacity)
                Button {
                    Haptics.selection()
                    if accounts.count > 1 {
                        exiting = true
                    } else if let account = accounts.first(where: { $0.id == model.activeAccountID }) ?? accounts.first {
                        pendingExit = .account(account)
                    }
                } label: {
                    Label {
                        Text(cloud ? (accounts.count > 1 ? "Scollega da BCW…" : "Scollega da BCW")
                             : (accounts.count > 1 ? "Esci da Classeviva…" : "Esci da Classeviva"))
                    } icon: {
                        Icon(cloud ? "minusCircle" : "logout")
                    }
                }
                .buttonStyle(.m3(.outlined, size: .s, wide: true))
                .disabled(unlinking)
                .transition(.opacity)
            }
        }
    }

    /// Un account tra più: la card e, scegliendo da quale uscire, "Esci" accanto (la card scorre a
    /// sinistra come una voce da eliminare).
    private func accountRow(_ account: SavedAccount, index: Int) -> some View {
        let isActive = account.id == model.activeAccountID
        return HStack(spacing: 10) {
            // La card esce dal bordo sinistro quanto basta a tagliare a metà l'avatar (come nello schema):
            // il nome resta intero.
            OnboardingAccountCard(account: account, isActive: isActive, index: index)
                .padding(.leading, exiting ? -Self.slide : 0)
            if exiting {
                Button(model.isCloud ? "Scollega" : "Esci") {
                    if model.isCloud {
                        pendingExit = .account(account)
                    } else {
                        Haptics.success()
                        withAnimation(Motion.spatial) { remove([account]) }
                    }
                }
                .buttonStyle(.m3(.danger, size: .s))
                .frame(width: Self.exitWidth)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private static let exitWidth: CGFloat = 84
    /// Quanto la card esce a sinistra scegliendo da quale account uscire.
    private static let slide: CGFloat = 46

    private var exitTitle: String {
        switch pendingExit {
        case let .account(account): model.isCloud ? "Scollegare \(account.name)?" : "Vuoi uscire da \(account.name)?"
        case .all: model.isCloud ? "Scollegare tutti gli account?" : "Vuoi uscire da tutti gli account?"
        case nil: ""
        }
    }

    private var exitMessage: String {
        let bcw = model.cloud?.user.username ?? ""
        switch pendingExit {
        case let .account(account):
            return model.isCloud
                ? "\(account.name) non sarà più disponibile con l'account BCW \(bcw), su nessun dispositivo, e il suo orario verrà eliminato dal server. Il registro su Classeviva non cambia."
                : "Le credenziali di questo account verranno rimosse da questo dispositivo."
        case .all:
            return model.isCloud
                ? "Gli account non saranno più disponibili con l'account BCW \(bcw), su nessun dispositivo, e i loro orari verranno eliminati dal server. Il registro su Classeviva non cambia."
                : "Le credenziali di tutti gli account verranno rimosse da questo dispositivo."
        case nil:
            return ""
        }
    }

    /// Toglie account dal dispositivo (senza account BCW).
    private func remove(_ removed: [SavedAccount]) {
        #if DEBUG
        if previewAccounts != nil {
            previewAccounts?.removeAll { account in removed.contains { $0.id == account.id } }
            if previewAccounts?.isEmpty == true { previewAccounts = nil }
            return
        }
        #endif
        if removed.count == model.accounts.count {
            model.removeAllAccounts()
        } else {
            for account in removed { model.removeAccount(account.id) }
        }
    }

    private func perform(_ request: PendingExit) {
        errorMessage = nil
        if !model.isCloud {
            Haptics.success()
            switch request {
            case let .account(account): withAnimation(Motion.spatial) { remove([account]) }
            case .all:
                exiting = false
                remove(accounts)
            }
            return
        }
        // Con l'account BCW si scollega sul server, un account alla volta.
        let ids: [String] = switch request {
        case let .account(account): [account.id]
        case .all: model.accounts.map(\.id)
        }
        unlinking = true
        Task {
            defer { unlinking = false }
            for id in ids {
                do {
                    try await model.unlinkAccount(id)
                } catch {
                    errorMessage = error.localizedDescription
                    errorHelp = SupportTopic.forCloud(error)
                    return
                }
            }
            Haptics.success()
        }
    }

    // MARK: Accesso

    private func signIn() {
        signIn(ident: nil)
    }

    private func signIn(ident: String?) {
        guard !username.isEmpty, !password.isEmpty, !isLoading else { return }
        focused = nil
        isLoading = true
        errorMessage = nil
        Task {
            defer { isLoading = false }
            do {
                try await model.signIn(username: username, password: password, ident: ident)
                Haptics.success()
                next()
            } catch APIError.needsProfileChoice(let options) {
                choices = options
            } catch let error as URLError {
                errorMessage = error.code == .notConnectedToInternet
                    ? "Nessuna connessione a Internet."
                    : "Impossibile contattare Classeviva."
                errorHelp = .classevivaErrors
            } catch {
                errorMessage = error.localizedDescription
                errorHelp = SupportTopic.forClassevivaLogin(error)
            }
        }
    }
}

/// Un account in grande (introduzione, "Sei già dentro"): l'avatar e il nome in una card con forme di
/// M3 Expressive negli angoli. L'account BCW ha la nuvola al posto delle iniziali (richiesta dell'utente).
private struct OnboardingAccountHero: View {
    var initials: String?
    var icon: String?
    let name: String
    var detail: String?
    var shape: MaterialShapeName = .cookie12Sided

    var body: some View {
        VStack(spacing: 10) {
            if let icon {
                Shaped(shape: shape, fill: Theme.secondaryContainer, size: 96) {
                    Icon(icon, size: 44)
                        .foregroundStyle(Theme.onSecondaryContainer)
                }
            } else {
                Avatar(initials: initials ?? "", size: 96, shape: shape)
            }
            VStack(spacing: 2) {
                Text(name)
                    .font(.m3(22, weight: 550, rounded: true))
                    .foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail)
                        .font(.m3(14))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .background { OnboardingCardDecoration(index: 0, large: true) }
        .clipShape(.rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Un account tra più (introduzione, "Sei già dentro"): avatar, nome e scuola in una card.
private struct OnboardingAccountCard: View {
    let account: SavedAccount
    let isActive: Bool
    let index: Int

    var body: some View {
        HStack(spacing: 14) {
            Avatar(initials: account.initials, size: 44, shape: .cookie9Sided,
                   tint: Theme.subjectColor(StableID.make(account.id)))
            VStack(alignment: .leading, spacing: 1) {
                Text(account.name)
                    .font(.m3(17, weight: 600))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(account.school ?? account.credentials.username)
                    .font(.m3(13))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isActive {
                Icon("check")
                    .foregroundStyle(Theme.primary)
                    .accessibilityLabel("In uso")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 76)
        .background { OnboardingCardDecoration(index: index, large: false) }
        .clipShape(.rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Lo sfondo delle card degli account: il contenitore con due forme di M3 Expressive negli angoli,
/// tagliate dai bordi (come nello schema).
private struct OnboardingCardDecoration: View {
    let index: Int
    let large: Bool

    private static let pairs: [(MaterialShapeName, MaterialShapeName)] = [
        (.softBurst, .arch), (.flower, .pill), (.sunny, .clover4Leaf), (.puffy, .gem),
    ]

    var body: some View {
        let pair = Self.pairs[index % Self.pairs.count]
        let size: CGFloat = large ? 130 : 64
        ZStack {
            Theme.surfaceContainerLow
            MaterialShape(pair.0)
                .fill(Theme.primaryContainer.opacity(0.55))
                .frame(width: size, height: size)
                .rotationEffect(.degrees(18))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .offset(x: size * 0.3, y: -size * 0.32)
            MaterialShape(pair.1)
                .fill(Theme.tertiaryContainer.opacity(0.5))
                .frame(width: size * 0.8, height: size * 0.8)
                .rotationEffect(.degrees(-24))
                // Nella card grande in basso a sinistra; in quelle piccole in basso, lontano dall'avatar.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: large ? .bottomLeading : .bottom)
                .offset(x: large ? -size * 0.28 : size * 0.9, y: size * 0.4)
        }
        .accessibilityHidden(true)
    }
}

private struct OnboardingError: View {
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Icon("alertTriangleFill", size: 20)
            Text(message)
                .font(.m3(14))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.onPoorContainer)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.poorContainer, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Account BCW

/// L'account BCW, facoltativo: a cosa serve, e crearlo o accedere. Chi è già dentro (schema
/// dell'utente, 4.1) vede l'account in grande, "Rivedi impostazioni" (account e voci da sincronizzare,
/// come in Impostazioni › Account) e l'uscita.
private struct OnboardingBCWPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    private enum Choice: Hashable { case none, create, signIn }

    @State private var choice: Choice = .none
    @State private var username = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var errorHelp: SupportTopic?
    @State private var editingServer = false
    @State private var reviewingSettings = false
    @State private var confirmingSignOut = false
    @FocusState private var focused: Field?

    private enum Field { case username, password, confirm }

    /// La sessione dell'account BCW (in DEBUG anche quella finta di `-BCWOnboardingBCWUser nome`, solo
    /// per vedere "Sei già dentro" senza rete).
    private var session: BCWSession? {
        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "BCWOnboardingBCWUser") {
            return BCWSession(token: "", user: BCWUser(id: "debug", username: name))
        }
        #endif
        return model.cloud
    }

    var body: some View {
        OnboardingPage(title: session != nil ? "Sei già dentro" : "Vuoi un account BCW?",
                       subtitle: session != nil ? "Account BCW"
                           : "È facoltativo. Con un nome utente e una password ritrovi tutto su ogni dispositivo.") {
            if let session {
                signedIn(session)
                    .staggered(1)
            } else {
                if choice == .none {
                    benefits
                        .staggered(1)
                } else {
                    form
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        } actions: {
            if session != nil {
                NextButton(action: next)
            } else if choice == .none {
                Button {
                    withAnimation(Motion.spatial) { choice = .create }
                } label: {
                    Label { Text("Crea un account BCW") } icon: { Icon("userPlus") }
                }
                .buttonStyle(.m3(.filled, size: .m, wide: true))
                HStack(spacing: 8) {
                    Button("Ho già un account") {
                        withAnimation(Motion.spatial) { choice = .signIn }
                    }
                    .buttonStyle(.m3(.tonal, size: .s, wide: true))
                    Button("No, grazie", action: next)
                        .buttonStyle(.m3(.text, size: .s, wide: true))
                }
            } else {
                NextButton(title: choice == .create ? "Crea account" : "Accedi", isLoading: isLoading, action: submit)
                    .disabled(username.isEmpty || password.isEmpty || (choice == .create && confirm.isEmpty) || isLoading)
                if focused == nil {
                    Button("Indietro") {
                        withAnimation(Motion.spatial) {
                            choice = .none
                            errorMessage = nil
                        }
                    }
                    .buttonStyle(.m3(.text, size: .s, wide: true))
                }
            }
        }
        .animation(Motion.spatial, value: errorMessage)
        .animation(Motion.spatial, value: model.isCloud)
        .sheet(isPresented: $editingServer) { CloudServerSheet() }
        .sheet(isPresented: $reviewingSettings) { CloudReviewSheet() }
        .m3Dialog("Vuoi uscire dall'account BCW \(model.cloud?.user.username ?? "")?", isPresented: $confirmingSignOut,
                  message: "Gli account Classeviva abbinati e i loro dati verranno rimossi da questo dispositivo. Restano nel tuo account BCW: li ritroverai accedendo di nuovo.") {
            [.cancel(), DialogAction(title: "Esci", style: .destructive) { Task { await model.cloudSignOut() } }]
        }
        .onAppear {
            if username.isEmpty { username = model.lastCloudUsername ?? "" }
        }
    }

    private func signedIn(_ session: BCWSession) -> some View {
        VStack(spacing: 12) {
            OnboardingAccountHero(icon: "cloud", name: session.user.username, detail: BCWServer.displayName, shape: .cookie9Sided)
            Button {
                reviewingSettings = true
            } label: {
                Label { Text("Rivedi impostazioni") } icon: { Icon("tune") }
            }
            .buttonStyle(.m3(.tonal, size: .s, wide: true))
            Button {
                confirmingSignOut = true
            } label: {
                Label { Text("Esci da BCW") } icon: { Icon("logout") }
            }
            .buttonStyle(.m3(.outlined, size: .s, wide: true))
        }
    }

    private var benefits: some View {
        ListGroup {
            benefit("users", "Tutti i tuoi account insieme", "Più account Classeviva, un solo accesso")
            benefit("timetable", "Orario e impostazioni ovunque", "Su iPhone, iPad e nella versione web")
            benefit("lock", "Credenziali cifrate", "Salvate cifrate sul server di BCW")
        }
    }

    private func benefit(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        ListRow(title, subtitle: subtitle) {
            FormIcon(icon)
        } trailing: {
            EmptyView()
        }
    }

    private var form: some View {
        VStack(spacing: 10) {
            LoginField(icon: "person", focused: focused == .username) {
                TextField("Nome utente BCW", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .username)
                    .submitLabel(.next)
                    .onSubmit { focused = .password }
            }
            LoginField(icon: "key", focused: focused == .password) {
                SecureField("Password", text: $password)
                    .textContentType(choice == .create ? UITextContentType.newPassword : UITextContentType.password)
                    .focused($focused, equals: .password)
                    .submitLabel(choice == .create ? SubmitLabel.next : SubmitLabel.go)
                    .onSubmit { if choice == .create { focused = .confirm } else { submit() } }
            }
            if choice == .create {
                LoginField(icon: "key", focused: focused == .confirm) {
                    SecureField("Ripeti la password", text: $confirm)
                        .textContentType(.newPassword)
                        .focused($focused, equals: .confirm)
                        .submitLabel(.go)
                        .onSubmit(submit)
                }
                Text("Da 3 a 32 caratteri tra lettere, cifre, punto, trattino e trattino basso. La password deve avere almeno 8 caratteri.")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorMessage {
                LoginErrorBox(message: errorMessage, help: errorHelp)
            }
            HStack(spacing: 6) {
                Icon("cloud", size: 16)
                Text(BCWServer.isOfficial ? BCWServer.officialName : "Server BCW: \(BCWServer.host)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("·")
                Button("Modifica") { editingServer = true }
                    .buttonStyle(LinkButtonStyle())
            }
            .font(.m3(12))
            .foregroundStyle(Theme.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        }
    }

    private func submit() {
        let name = username.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !password.isEmpty, !isLoading else { return }
        if choice == .create {
            guard password.count >= 8 else {
                errorMessage = "La password deve avere almeno 8 caratteri."
                errorHelp = .bcwLocked
                return
            }
            guard password == confirm else {
                errorMessage = "Le due password non coincidono."
                errorHelp = .bcwLocked
                return
            }
        }
        focused = nil
        isLoading = true
        errorMessage = nil
        Task {
            defer { isLoading = false }
            do {
                try await model.cloudSignIn(username: name, password: password, register: choice == .create)
                password = ""
                confirm = ""
                Haptics.success()
                next()
            } catch {
                errorMessage = error.localizedDescription
                errorHelp = SupportTopic.forCloud(error)
            }
        }
    }
}

// MARK: - Orario

/// L'orario ricavato dalle lezioni già registrate, passo per passo: quando cominciano le ore, un'anteprima
/// della settimana e la scelta se applicarla. Si vede solo con la scheda Orario e con un account.
private struct OnboardingTimetablePage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var settings = GenerationSettings()
    @State private var draft: TimetableDraft?
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var confirmingApply = false
    @State private var prepared = false
    /// Verso del passaggio tra le impostazioni e l'anteprima.
    @State private var forward = true

    private var store: TimetableStore { model.timetable }

    var body: some View {
        ZStack {
            if let draft {
                previewPage(draft)
                    .transition(.sharedAxisX(forward: forward, distance: 64))
            } else {
                setupPage
                    .transition(.sharedAxisX(forward: forward, distance: 64))
            }
        }
        .animation(Motion.spatial, value: errorMessage)
        .onAppear {
            guard !prepared else { return }
            prepared = true
            settings = store.timetable.generation
        }
        .m3Dialog("Hai già un orario", isPresented: $confirmingApply,
                  message: "Sostituendolo, eventi, note, file e verifiche segnate a mano dell'orario attuale verranno eliminati.",
                  stacked: true) {
            [DialogAction(title: "Sostituisci l'orario attuale", style: .destructive) { apply(replacing: true) },
             DialogAction(title: "Aggiungi solo dove è libero") { apply(replacing: false) },
             .cancel()]
        }
    }

    // MARK: Impostazioni

    private var setupPage: some View {
        let events = store.timetable.entries.count
        return OnboardingPage(title: "Crea il tuo orario",
                              subtitle: (events > 0 ? "Hai già un orario con \(events == 1 ? "1 evento" : "\(events) eventi"). Puoi ricavarne un altro" : "BCW può ricavarlo")
                                  + " dalle lezioni già registrate su Classeviva, che però dice solo in quale ora si svolge una lezione: indica quando comincia la prima e quanto dura. Prima di applicarlo vedrai un'anteprima.") {
            VStack(spacing: 20) {
                TimetableGenerationFields(settings: $settings, hoursFooter: hoursFooter)
            }
            .staggered(1)
            if let errorMessage {
                OnboardingError(message: errorMessage)
            }
        } actions: {
            // Build dell'App Store senza BCW+: il lucchetto al posto della bacchetta, e il tocco apre la
            // schermata dell'acquisto (dopo il pagamento il pulsante torna quello di sempre).
            let locked = !PlusStore.shared.isUnlocked
            Button {
                if locked {
                    PlusStore.shared.presentPaywall()
                } else {
                    Task { await generate() }
                }
            } label: {
                Label {
                    Text("Crea l'anteprima")
                } icon: {
                    if isGenerating {
                        InlineProgress(tint: Theme.onPrimary)
                    } else {
                        Icon(locked ? "lock" : "wand")
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
            }
            .buttonStyle(.m3(.filled, size: .m, wide: true))
            .disabled(isGenerating)
            .accessibilityHint(locked ? "Richiede BCW+" : "")
            Button("Lo farò dopo", action: next)
                .buttonStyle(.m3(.text, size: .s, wide: true))
        }
    }

    private var isAligned: Bool {
        settings.firstHourStart % 30 == 0 && (settings.hourLength == 30 || settings.hourLength == 60)
    }

    private var hoursFooter: String {
        if store.alignment == .automatic && !isAligned {
            return "Con ore così BCW tiene gli orari esatti: applicando l'orario passerà da solo all'allineamento libero, che si cambia in Modifica orario."
        }
        return "Le trovi sul diario o sul sito della scuola. Se sbagli, potrai cambiarle e rigenerare."
    }

    private func generate() async {
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }
        do {
            let result = try await model.makeTimetableDraft(settings: settings)
            Haptics.success()
            forward = true
            DispatchQueue.main.async {
                withAnimation(Motion.spatialSlow) { draft = result }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Anteprima

    private func previewPage(_ draft: TimetableDraft) -> some View {
        let lessons = draft.entries.filter { !$0.isBreak }.count
        return OnboardingPage(title: "Ecco la tua settimana",
                              subtitle: "\(lessons == 1 ? "1 lezione ricavata" : "\(lessons) lezioni ricavate") da \(draft.analyzedDays) giorni di registro. Controlla che torni: potrai cambiarla quando vuoi nella scheda Orario.") {
            DraftWeekGlance(draft: draft)
                .staggered(1)
        } actions: {
            NextButton(title: "Applica l'orario") {
                if store.timetable.isEmpty {
                    apply(replacing: true)
                } else {
                    confirmingApply = true
                }
            }
            HStack(spacing: 8) {
                Button("Cambia le ore") {
                    forward = false
                    DispatchQueue.main.async {
                        withAnimation(Motion.spatialSlow) { self.draft = nil }
                    }
                }
                .buttonStyle(.m3(.tonal, size: .s, wide: true))
                Button("Non ora", action: next)
                    .buttonStyle(.m3(.text, size: .s, wide: true))
            }
        }
    }

    private func apply(replacing: Bool) {
        guard let draft else { return }
        Haptics.success()
        store.draft = draft
        // Con ore fuori dalle mezz'ore passa da sé all'allineamento libero.
        store.applyDraft(replacing: replacing)
        next()
    }
}

/// La settimana dell'anteprima: una colonna per giorno, con le lezioni come pillole nella loro tinta e
/// l'onda di luce dell'anteprima dell'orario.
struct DraftWeekGlance: View {
    @Environment(AppModel.self) private var model
    let draft: TimetableDraft

    private static let hourHeight: CGFloat = 40

    var body: some View {
        let days = (1...7).map { (weekday: $0, entries: draft.entries(weekday: $0)) }.filter { !$0.entries.isEmpty }
        let starts = draft.entries.map(\.start), ends = draft.entries.map(\.end)
        let first = (starts.min() ?? 8 * 60) / 60 * 60
        let last = max(first + 60, ((ends.max() ?? 14 * 60) + 59) / 60 * 60)
        let height = CGFloat(last - first) / 60 * Self.hourHeight
        HStack(alignment: .top, spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.element.weekday) { column, day in
                VStack(spacing: 8) {
                    Text(Weekday.shortName(day.weekday))
                        .font(.m3(12, weight: 650))
                        .foregroundStyle(Theme.secondaryInk)
                    dayColumn(day.entries, column: column, first: first)
                        .frame(height: height, alignment: .top)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
        .background(Theme.surfaceContainerLow, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Anteprima della settimana")
    }

    private func dayColumn(_ entries: [TimetableEntry], column: Int, first: Int) -> some View {
        // Come nella vista Lista: un intervallo sul passaggio tra due ore uguali le divide, così il
        // titolo non finisce sotto l'intervallo.
        let layout = TimetableLayout(entries: entries, splitAtBreaks: true)
        let lanes = layout.clusters.flatMap { cluster in cluster.blocks.map { (block: $0.block, lane: $0.column, lanes: cluster.columns) } }
        return GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(Array(lanes.enumerated()), id: \.element.block.id) { row, item in
                    let width = proxy.size.width / CGFloat(item.lanes)
                    block(item.block)
                        .frame(width: width - 2, height: max(14, CGFloat(item.block.end - item.block.start) / 60 * Self.hourHeight - 3))
                        .offset(x: width * CGFloat(item.lane), y: CGFloat(item.block.start - first) / 60 * Self.hourHeight)
                        .staggered(column + row)
                }
                // Gli intervalli sopra le lezioni, come nella vista Giorno: una pillola nel loro colore,
                // staccata dalle lezioni da un filo dello sfondo (generazione e Class Timetable, 4.1).
                ForEach(layout.breaks) { entry in
                    Capsule()
                        .fill(Theme.timetableColor(entry, store: model.timetable))
                        .overlay(Capsule().stroke(Theme.surfaceContainerLow, lineWidth: 1.5))
                        .frame(width: proxy.size.width - 2, height: max(5, CGFloat(entry.duration) / 60 * Self.hourHeight - 1))
                        .offset(y: CGFloat(entry.start - first) / 60 * Self.hourHeight)
                        .staggered(column + lanes.count)
                }
            }
        }
    }

    private func block(_ block: TimetableLayout.Block) -> some View {
        let entry = block.entries[0]
        let tint = Theme.timetableColor(entry, store: model.timetable)
        let shape = RoundedRectangle(cornerRadius: Theme.radii.m, style: .continuous)
        return ZStack {
            shape.fill(tint.mix(Theme.surface, 0.34))
            DraftSheen()
                .clipShape(shape)
            Text(entry.displayTitle)
                .font(.m3(11, weight: 650))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 3)
        }
    }
}

// MARK: - Fine

private struct OnboardingDonePage: View {
    @Environment(AppModel.self) private var model
    let finish: (CGPoint?) -> Void
    @State private var frame = CGRect.zero
    @State private var burst = false

    private var isSignedIn: Bool { model.phase == .signedIn }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            VStack(spacing: 12) {
                // Niente nome con un account genitore: sulla tessera c'è quello dello studente.
                Text(isSignedIn && !model.isDemo && !model.isParentAccount ? "Tutto pronto, \(firstName)!" : "Tutto pronto!")
                    .font(.m3(40, weight: 500, rounded: true))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                    .staggered(0)
                Text(isSignedIn ? "BCW è fatta su misura per te. Puoi rivedere questa introduzione quando vuoi, in Impostazioni › Generale."
                     : "Manca solo l'accesso a Classeviva: lo trovi nella prossima schermata.")
                    .font(.m3(16))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .staggered(1)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 16)
            NextButton(title: isSignedIn ? "Apri BCW" : "Vai all'accesso") {
                Haptics.success()
                finish(frame == .zero ? nil : CGPoint(x: frame.midX, y: frame.midY))
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .staggered(2)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        // Forme che escono dal centro e svaniscono.
        .overlay(alignment: .top) {
            ShapeBurst()
                .offset(y: -116)
                .allowsHitTesting(false)
        }
        .sensoryFeedback(.success, trigger: burst)
        .onAppear { burst = true }
    }

    private var firstName: String {
        model.displayName.split(separator: " ").first.map(String.init) ?? model.displayName
    }
}

/// Coriandoli di forme di M3 Expressive: escono dal centro con una molla, ruotano e svaniscono.
private struct ShapeBurst: View {
    private struct Piece: Identifiable {
        let id: Int
        let shape: MaterialShapeName
        let angle: Double
        let distance: CGFloat
        let size: CGFloat
        let spin: Double
    }

    private static let shapes: [MaterialShapeName] = [.cookie9Sided, .sunny, .pill, .clover4Leaf, .gem, .flower, .puffy, .pentagon]
    private static let pieces: [Piece] = (0..<18).map { index in
        Piece(id: index, shape: shapes[index % shapes.count], angle: Double(index) * 20 + (index.isMultiple(of: 2) ? 6 : -6),
              distance: index.isMultiple(of: 3) ? 190 : (index.isMultiple(of: 2) ? 150 : 120),
              size: index.isMultiple(of: 3) ? 26 : 16, spin: index.isMultiple(of: 2) ? 180 : -220)
    }

    @State private var flying = false
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if !reduceMotion, ThemeStore.shared.motion != .reduced {
                ForEach(Self.pieces) { piece in
                    MaterialShape(piece.shape)
                        .fill(color(piece.id))
                        .frame(width: piece.size, height: piece.size)
                        .rotationEffect(.degrees(flying ? piece.spin : 0))
                        .offset(x: flying ? cos(piece.angle * .pi / 180) * piece.distance : 0,
                                y: flying ? sin(piece.angle * .pi / 180) * piece.distance : 0)
                        .scaleEffect(flying ? 1 : 0.2)
                        .opacity(gone ? 0 : (flying ? 1 : 0))
                }
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.72).delay(0.12)) { flying = true }
            withAnimation(.easeOut(duration: 0.7).delay(1)) { gone = true }
        }
    }

    private func color(_ index: Int) -> Color {
        [Theme.primary, Theme.tertiary, Theme.secondary, Theme.primaryContainer, Theme.tertiaryContainer][index % 5]
    }
}

#if DEBUG
/// Prove dell'introduzione senza account né rete (solo l'aspetto).
enum OnboardingDebug {
    /// `-BCWOnboardingAccounts N`: N account finti in "Sei già dentro".
    static func accounts() -> [SavedAccount]? {
        let count = UserDefaults.standard.integer(forKey: "BCWOnboardingAccounts")
        guard count > 0 else { return nil }
        let people = [("Giulia Bianchi", "Liceo Scientifico Galileo Galilei"), ("Marco Bianchi", "Istituto Comprensivo Dante"),
                      ("Sara Bianchi", "Liceo Classico Manzoni")]
        return (0..<min(count, people.count)).map { index in
            SavedAccount(id: "debug-\(index)", credentials: Credentials(username: "S000000\(index)X", password: ""),
                         name: people[index].0, school: people[index].1)
        }
    }

    /// `-BCWLoginError credenziali|sessione|classeviva-errori|…`: l'errore dell'accesso con quella domanda
    /// del sito di supporto (anche nella schermata di accesso).
    static func loginError() -> (message: String, help: SupportTopic)? {
        guard let value = UserDefaults.standard.string(forKey: "BCWLoginError"), let topic = SupportTopic(rawValue: value) else {
            return nil
        }
        let message = switch topic {
        case .credentials: "Nome utente o password non validi."
        case .session: "Sessione scaduta. Accedi di nuovo."
        case .bcwForgotPassword: "Nome utente o password dell'account BCW non validi."
        default: "Impossibile contattare Classeviva."
        }
        return (message, topic)
    }
}
#endif
