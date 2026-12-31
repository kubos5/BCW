import SwiftUI
import UIKit

/// I passaggi dell'introduzione, con la forma e l'icona in cima a ognuno.
/// "Forme e movimento" non c'è più (richiesta dell'utente, 4.1: si sceglie in Impostazioni › Aspetto);
/// le notifiche hanno un passaggio tutto loro, dopo "Cosa ti serve?".
enum OnboardingStep: Int, CaseIterable {
    case welcome, colors, interface, dashboard, features, notifications, smart, model, classeviva, bcw, timetable, done

    var shape: MaterialShapeName {
        switch self {
        case .welcome: .cookie12Sided
        case .colors: .flower
        case .interface: .softBurst
        case .dashboard: .gem
        case .features: .puffy
        case .notifications: .clover8Leaf
        case .smart: .softBoom
        case .model: .cookie6Sided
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
        case .smart: "lightbulb"
        case .model: "memory"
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

/// Lo stato dell'introduzione: lo leggono la schermata e le sue copie con i colori di prima (`ThemeReveal`), che così
/// cambiano insieme.
@Observable
final class OnboardingState {
    var step = OnboardingStep.welcome
    /// Verso del passaggio, fissato un giro prima del cambio (vedi `DaySwipe.go`).
    var forward = true
    /// Di quanto si accorcia la parte ferma in alto andando al passaggio aperto: la pagina che entra parte
    /// più in basso di tanto e sale insieme alla parte ferma (vedi `advance`).
    var entryLift: CGFloat = 0
    var keyboardVisible = false
    /// C'è già un orario (sul dispositivo o nell'account BCW appena aperto): il passaggio dell'orario non
    /// serve. Si decide andando avanti dall'account BCW, così applicando la bozza il passaggio non sparisce.
    var hasTimetable = false
    /// Controllo dell'orario in corso (andando avanti dall'account BCW).
    var checkingTimetable = false
    /// Conferma di "Salta" (richiesta dell'utente, 4.1).
    var confirmingSkip = false
    /// Un colore è scelto (rivedendo l'introduzione, finché non se ne sceglie uno, "Continua" tiene quello di prima).
    var hasChosenColor: Bool
    /// Scorrimento del passaggio aperto, per lo sfondo della parte ferma in alto senza Liquid Glass.
    let pageScroll = PageScrollState()
    /// Quanto è scorso, in punti: lo seguono solo le copie.
    var scrollOffset: CGFloat = 0
    /// Le funzioni dell'account BCW attorno alla nuvola (forma in cima e spiegazione nel passaggio).
    let orbit = BCWOrbitModel()
    /// Titolo e spiegazione del passaggio aperto, mandati da `OnboardingPage`: sull'iPad largo stanno nella
    /// colonna a sinistra, sopra la forma.
    var heading: OnboardingHeading?
    /// Misura dell'introduzione, per la forma e l'orbita.
    var viewport = CGSize.zero
    /// Altezza di cui ha bisogno il passaggio dell'account BCW sotto l'orbita (titolo, spiegazione, card e
    /// azioni), misurata da `OnboardingPage`: l'orbita prende solo lo spazio che resta.
    var bcwPageHeight: CGFloat = 0
    /// Abbastanza larga per le due colonne (da 840 punti come la versione web, con isteresi).
    var wideWidth = false

    init() {
        #if DEBUG
        // Per le prove: `-BCWOnboardingStep N` parte da quel passaggio.
        if let start = OnboardingStep(rawValue: UserDefaults.standard.integer(forKey: "BCWOnboardingStep")) {
            step = start
            if start.rawValue > OnboardingStep.colors.rawValue { ThemeStore.shared.isMonochrome = false }
        }
        #endif
        #if !APPSTORE
        // Menu di debug: riaperta da un passaggio.
        if let raw = Onboarding.shared.debugStartStep, let start = OnboardingStep(rawValue: raw) { step = start }
        #endif
        hasChosenColor = !ThemeStore.shared.isMonochrome
    }
}

/// L'introduzione. Mentre i cerchi dei colori si allargano ci sono più copie della stessa schermata, una sopra l'altra: sotto
/// quella vera, sopra quelle con i colori di prima (`ThemeReveal`).
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var state = OnboardingState()
    private var reveal: ThemeReveal { .shared }

    var body: some View {
        @Bindable var state = state
        ZStack {
            OnboardingScreen(state: state)
            // La più vecchia sopra tutte.
            ForEach(reveal.copies.reversed()) { copy in
                OnboardingScreen(state: state, copiedStep: copy.step)
                    .environment(\.colorScheme, copy.colorScheme)
                    .environment(\.themeLayer, copy.id)
                    .revealed(outside: reveal.copies.filter { $0.id >= copy.id }.map(\.circle))
                    .opacity(copy.isShown ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .onAppear { reveal.copyAppeared(copy.id) }
                    .transition(.identity)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { state.viewport = $0 }
        .onGeometryChange(for: Bool.self) { [wide = state.wideWidth] proxy in
            proxy.size.width >= (wide ? 816 : 840)
        } action: { value in
            // Senza animazione: la disposizione cambia di colpo, come ruotando lo schermo.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { state.wideWidth = value }
        }
        // Copre tutto: sotto può esserci già l'app.
        .contentShape(.rect)
        .revealed(inside: reveal.opening, outside: reveal.closing.map { [$0] } ?? [])
        .revealRings(reveal.copies.map(\.circle) + [reveal.opening, reveal.closing].compactMap(\.self))
        .allowsHitTesting(Onboarding.shared.isPresented)
        .accessibilityHidden(!Onboarding.shared.isPresented)
        // Il passaggio nuovo parte in cima (accoglienza e fine non scorrono e non lo direbbero).
        .onChange(of: state.step) { state.pageScroll.reset() }
        // Riaprendo l'introduzione con un orario già fatto il passaggio non conta fin dall'inizio
        // (la barra di avanzamento non si accorcia a metà).
        .onAppear { state.hasTimetable = !model.timetable.timetable.isEmpty }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(Motion.spatial) { state.keyboardVisible = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(Motion.spatial) { state.keyboardVisible = false }
        }
        .m3Dialog("Saltare l'introduzione?", isPresented: $state.confirmingSkip,
                  message: Onboarding.shared.isReplay
                  ? "Le scelte fatte finora restano."
                  : "Le scelte fatte finora restano. Potrai rivederla quando vuoi da Impostazioni › Generale.") {
            // Il cerchio dei colori parte dal pulsante "Salta" del dialogo (richiesta dell'utente).
            [.cancel(), DialogAction(title: "Salta", style: .strong, locatedAction: { Onboarding.shared.finish(from: $0) })]
        }
    }
}

/// La schermata dell'introduzione: una forma che si trasforma da un passaggio all'altro e, sotto, il
/// contenuto che scorre di lato (asse condiviso di Material 3).
private struct OnboardingScreen: View {
    let state: OnboardingState
    /// In una copia (`ThemeReveal`) il passaggio che copia: quella pagina è già tutta comparsa.
    var copiedStep: OnboardingStep?
    @Environment(AppModel.self) private var model
    @Environment(\.phoneLandscape) private var phoneLandscape
    @Environment(\.windowClass) private var windowClass

    private var step: OnboardingStep { state.step }

    /// iPad largo: barra in alto sullo sfondo e un pannello in due colonne, come la versione web da 840 px
    /// (richiesta dell'utente, 4.1). Altrove il layout del telefono.
    private var wide: Bool { WindowClass.isPad && windowClass == .regular && state.wideWidth }

    var body: some View {
        // Sull'iPhone in orizzontale la forma sta in una colonna a sinistra e il passaggio a destra: in
        // alto avrebbe preso metà dell'altezza. Sull'iPad largo a sinistra ci sono anche titolo e
        // spiegazione, in un pannello con la barra sopra. Il passaggio resta sempre nello stesso posto della
        // gerarchia (ruotando o cambiando la finestra non riparte da capo, campi compresi).
        VStack(spacing: 0) {
            if wide {
                wideTopBar
            }
            OnboardingColumns(mode: wide ? .proportional : (phoneLandscape ? .side(280) : .single)) {
                ZStack { aside }
                VStack(spacing: 0) {
                    page
                        .environment(\.onboardingIsSettled, copiedStep == step)
                        .id(step)
                        .transition(.sharedAxisX(forward: state.forward, distance: 64)
                            .combined(with: .onboardingPageLeaving)
                            .combined(with: .onboardingEntryLift(state.entryLift)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: wide ? .infinity : 560)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(wide ? EdgeInsets(top: 40, leading: 48, bottom: 32, trailing: 48) : EdgeInsets())
            .background {
                if wide {
                    RoundedRectangle(cornerRadius: Theme.radii.xli, style: .continuous)
                        .fill(Theme.surface)
                }
            }
            .frame(maxHeight: wide ? 820 : .infinity)
        }
        .frame(maxWidth: wide ? 1240 : .infinity)
        .padding(.horizontal, wide ? 24 : 0)
        .padding(.bottom, wide ? 24 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Barra e forma restano ferme in alto e il passaggio scorre sotto, come nelle schede (richiesta
        // dell'utente, 4.1): con Liquid Glass sfocato dal sistema, senza la parte ferma passa su
        // `surface-container`. Lo sfondo è largo quanto la finestra (anche sopra la colonna della forma
        // sull'iPhone in orizzontale, dove si fermava di netto a metà), il contenuto al massimo 560 punti.
        // Sull'iPad largo la parte ferma è vuota: la barra sta sopra il pannello.
        .pinnedHeader { header }
        .environment(\.pageScroll, state.pageScroll)
        .environment(\.onboardingWide, wide)
        .environment(\.onboardingIsCopy, copiedStep != nil)
        .environment(\.onboardingHeadingSink, OnboardingHeadingSink { new in
            guard new != state.heading else { return }
            withAnimation(Motion.spatialSlow) { state.heading = new }
        })
        .environment(state.orbit)
        .environment(state)
        .background((wide ? Theme.surfaceContainer : Theme.background).ignoresSafeArea())
    }

    // MARK: Barra in alto

    /// Parte ferma in alto: avanzamento e forma del passaggio (la forma sparisce con la tastiera). Vuota
    /// sull'iPad largo, dove la barra sta sopra il pannello e la forma nella colonna a sinistra.
    @ViewBuilder
    private var header: some View {
        if !wide {
            VStack(spacing: 0) {
                topBar
                if !state.keyboardVisible && !phoneLandscape {
                    OnboardingHero(step: step, orbitDiameter: orbitDiameter(in: nil))
                        .padding(.top, step == .welcome ? 24 : 8)
                        .transition(.opacity.combined(with: .scale(scale: 0.7)))
                }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            // Sull'iPhone in orizzontale sopra il passaggio, non sopra la colonna della forma.
            .padding(.leading, phoneLandscape ? 280 : 0)
        }
    }

    /// La colonna a sinistra: sull'iPhone in orizzontale la forma, sull'iPad largo titolo e spiegazione
    /// del passaggio (con il loro asse condiviso) e sotto la forma, che riempie lo spazio rimasto.
    @ViewBuilder
    private var aside: some View {
        if wide {
            VStack(alignment: .leading, spacing: 0) {
                if !isCenterStep, let heading = state.heading {
                    // Uno sopra l'altro durante il cambio: la forma sotto non salta.
                    ZStack(alignment: .topLeading) {
                        OnboardingAsideHeading(heading: heading)
                            .id(heading)
                            .transition(.sharedAxisX(forward: state.forward, distance: 64))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GeometryReader { proxy in
                    OnboardingHero(step: step, size: wideHeroSize, orbitDiameter: orbitDiameter(in: proxy.size))
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        // Alla fine i coriandoli escono dalla forma (sul telefono dalla pagina, sotto la forma).
                        .overlay {
                            if step == .done {
                                ShapeBurst(scale: 1.4)
                                    .allowsHitTesting(false)
                            }
                        }
                }
            }
        } else if phoneLandscape {
            OnboardingHero(step: step, orbitDiameter: orbitDiameter(in: nil))
                .frame(maxHeight: .infinity)
        }
    }

    /// Accoglienza e fine: a sinistra solo la forma, più grande; titolo e testo a destra.
    private var isCenterStep: Bool { step == .welcome || step == .done }

    /// La forma sull'iPad largo, come sul web: quasi il doppio (un terzo in più quella grande), ma al
    /// massimo il 21% della larghezza e il 33% dell'altezza.
    private var wideHeroSize: CGFloat {
        let base = step.heroSize
        return max(base, min(base * (base >= 190 ? 1.35 : 1.95), state.viewport.width * 0.21, state.viewport.height * 0.33)).rounded()
    }

    /// Diametro dell'orbita dell'account BCW, se si vede: nel passaggio dell'account BCW, senza account
    /// e senza il modulo aperto. `area` è lo spazio della forma nella colonna a sinistra (iPad largo).
    private func orbitDiameter(in area: CGSize?) -> CGFloat? {
        // Solo con la misura vera: un diametro provvisorio al primo giro farebbe cambiare tutto subito dopo.
        guard step == .bcw, model.cloud == nil, !state.orbit.hidden, state.viewport != .zero else { return nil }
        if let area { return max(180, min(area.width, area.height - 8, 460)).rounded() }
        if phoneLandscape { return max(180, min(264, state.viewport.height - 40)).rounded() }
        // La pagina sotto non deve scorrere (segnalato dall'utente: scorrendo un poco il contenuto passava
        // sotto l'orbita e compariva lo sfondo della barra): l'orbita prende lo spazio lasciato da barra
        // (52), margini della forma (8 + 8) e pagina, con un punto di scarto per gli arrotondamenti. Sotto
        // i 180 punti (schermi piccoli) la pagina scorre.
        guard state.bcwPageHeight > 0 else { return nil }
        let fit = state.viewport.height - 68 - state.bcwPageHeight - 1
        return max(180, min(state.viewport.width - 40, state.viewport.height * 0.38, 330, fit)).rounded(.down)
    }

    /// La barra sull'iPad largo, sopra il pannello: indietro, avanzamento e "Salta" (vuota, ma alta
    /// uguale, nell'accoglienza e alla fine).
    private var wideTopBar: some View {
        ZStack {
            if !isCenterStep {
                HStack(spacing: 12) {
                    IconButton("arrowBack", label: "Indietro") { go(by: -1) }
                    WavyProgress(value: Double(steps.firstIndex(of: step) ?? step.rawValue), total: Double(max(1, steps.count - 1)))
                        .animation(Motion.spatial, value: step)
                        .padding(.horizontal, 4)
                    SkipButton(title: "Salta", style: .m3(.text, size: .s), action: skip)
                }
                .padding(.horizontal, 4)
                .transition(.opacity)
            }
        }
        .frame(height: 64)
        .avoidsWindowControls()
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
            // In una finestra piccola dell'iPad la freccia finiva sotto i controlli della finestra.
            .avoidsWindowControls()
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
        case .smart: OnboardingSmartPage(next: { go(by: 1) })
        case .model: OnboardingModelPage(next: { go(by: 1) })
        case .classeviva: OnboardingClassevivaPage(next: { go(by: 1) })
        case .bcw:
            OnboardingBCWPage(next: { go(by: 1) })
                .environment(\.onboardingPageHeightSink, OnboardingPageHeightSink { height in
                    // Solo con l'orbita: con il modulo aperto la pagina è più alta, ma l'orbita non c'è.
                    guard !state.orbit.hidden, abs(height - state.bcwPageHeight) > 0.5 else { return }
                    withAnimation(state.bcwPageHeight == 0 ? Motion.spatialSlow : Motion.spatial) { state.bcwPageHeight = height }
                })
        case .timetable: OnboardingTimetablePage(next: { go(by: 1) })
        case .done: OnboardingDonePage { Onboarding.shared.finish(from: $0) }
        }
    }

    /// I passaggi che si vedono: il modello solo con BCW+ (arriva subito dopo averla sbloccata), l'orario dalle lezioni
    /// solo con la scheda Orario (scelta in "Cosa ti serve?"), con un account da cui leggere le lezioni e se un orario
    /// non c'è già.
    private var steps: [OnboardingStep] {
        OnboardingStep.allCases.filter { candidate in
            switch candidate {
            case .model: PlusStore.shared.isUnlocked
            case .timetable: timetableAllowed && !state.hasTimetable
            default: true
            }
        }
    }

    private var timetableAllowed: Bool {
        model.preferences.showsTimetableTab && model.phase == .signedIn
    }

    private func go(by delta: Int) {
        // Prima del passaggio dell'orario si guarda se l'orario c'è già: con l'account BCW appena aperto
        // può essere sul server e non ancora su questo dispositivo.
        if delta > 0, step == .bcw, timetableAllowed {
            guard !state.checkingTimetable else { return }
            state.checkingTimetable = true
            Task {
                state.hasTimetable = await model.hasTimetableData()
                state.checkingTimetable = false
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
        state.forward = delta > 0
        Platform.dismissKeyboard()
        DispatchQueue.main.async {
            // La pagina che entra ha subito il margine della parte ferma nuova, che però si accorcia con la
            // molla (dall'orbita dell'account BCW all'orario: da 363 a 152 punti). Ferma al suo posto finiva
            // sotto l'orbita che si rimpiccioliva, sfocata dall'effetto del bordo di Liquid Glass (segnalato
            // dall'utente). Il suo contenuto parte più in basso di quanto si accorcia la parte ferma e sale con
            // la stessa molla, quindi resta attaccato al suo bordo (`onboardingEntryLift`; le azioni in fondo
            // restano ferme). Se la parte ferma cresce non serve: entra già sotto.
            state.entryLift = max(0, headerHeight(step, orbitDiameter: orbitDiameter(in: nil)) - headerHeight(target, orbitDiameter: nil))
            withAnimation(Motion.spatialSlow) { state.step = target }
        }
    }

    /// Altezza della parte ferma in alto (sopra la zona sicura) per un passaggio, come la disegnano `topBar` e
    /// `OnboardingHero`: barra (52, 8 nell'accoglienza e alla fine), poi la forma o l'orbita con i suoi margini.
    /// Sull'iPad largo la parte ferma è vuota.
    private func headerHeight(_ step: OnboardingStep, orbitDiameter: CGFloat?) -> CGFloat {
        guard !wide else { return 0 }
        let bar: CGFloat = step == .welcome || step == .done ? 8 : 52
        guard !state.keyboardVisible && !phoneLandscape else { return bar }
        return bar + (step == .welcome ? 24 : 8) + (orbitDiameter ?? step.heroSize) + 8
    }

    /// "Salta" (in alto) e "Salta introduzione" (accoglienza) chiedono prima conferma, tranne quando
    /// l'introduzione è rivista con un accesso già fatto (richiesta dell'utente, 4.1): allora il cerchio
    /// dei colori parte subito dal pulsante toccato (`point`).
    private func skip(from point: CGPoint?) {
        Platform.dismissKeyboard()
        if skipsWithoutConfirmation {
            Onboarding.shared.finish(from: point)
        } else {
            state.confirmingSkip = true
        }
    }

    /// Rivista (dalle Impostazioni) con un account Classeviva, la demo o l'account BCW già aperti: saltarla
    /// riporta all'app com'era. Rivista dall'accesso, o alla prima apertura, la conferma resta.
    private var skipsWithoutConfirmation: Bool {
        Onboarding.shared.isReplay && (model.phase == .signedIn || model.isCloud)
    }
}

// MARK: - Forma in cima

/// La forma di ogni passaggio, che si trasforma nella successiva e ruota lentamente, con l'icona al
/// centro e altre due forme più piccole attorno. Nell'accoglienza al centro c'è il logo.
private struct OnboardingHero: View {
    let step: OnboardingStep
    /// Misura della forma: di serie quella del passaggio, più grande sull'iPad largo.
    var size: CGFloat?
    /// Con l'orbita dell'account BCW (`BCWOrbit`) il suo diametro: la forma al centro ne è il 30% e le due
    /// forme piccole lasciano il posto alle orbite.
    var orbitDiameter: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Le due forme piccole: forma e posizione (in frazioni della misura) per ogni passaggio.
    private var satellites: [(shape: MaterialShapeName, x: CGFloat, y: CGFloat, size: CGFloat, fill: Color)] {
        let index = step.rawValue
        let a: [MaterialShapeName] = [.pill, .gem, .cookie6Sided, .pentagon, .sunny, .clover4Leaf, .pentagon, .flower, .puffyDiamond, .arch, .pill, .flower]
        let b: [MaterialShapeName] = [.cookie9Sided, .pill, .sunny, .gem, .puffy, .softBoom, .gem, .sunny, .pill, .cookie7Sided, .clover4Leaf, .clover8Leaf]
        let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1
        // Con la forma grande più vicine e più piccole: non devono toccare i bordi dello schermo.
        if heroSize >= 190 {
            return [(a[index], 0.56 * side, -0.42, 0.24, Theme.secondaryContainer),
                    (b[index], -0.6 * side, 0.36, 0.3, Theme.tertiaryContainer)]
        }
        return [(a[index], 0.62 * side, -0.42, 0.3, Theme.secondaryContainer),
                (b[index], -0.66 * side, 0.34, 0.38, Theme.tertiaryContainer)]
    }

    /// Misura della forma principale (senza l'orbita), per le forme piccole.
    private var heroSize: CGFloat { size ?? step.heroSize }

    var body: some View {
        let size = orbitDiameter.map { ($0 * 0.3).rounded() } ?? heroSize
        let turns = !reduceMotion && ThemeStore.shared.motion != .reduced
        ZStack {
            if let orbitDiameter {
                BCWOrbit(diameter: orbitDiameter)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                ForEach(Array(satellites.enumerated()), id: \.offset) { _, item in
                    MorphShape(item.shape)
                        .fill(item.fill)
                        .frame(width: size * item.size, height: size * item.size)
                        .modifier(EndlessSpin(period: -26, isOn: turns))
                        .offset(x: size * item.x, y: size * item.y)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                .accessibilityHidden(true)
            }
            Group {
                MorphShape(step.shape)
                    .fill(Theme.primaryContainer)
                    .frame(width: size, height: size)
                    .modifier(EndlessSpin(period: 40, isOn: turns))
                if let icon = step.icon {
                    Icon(icon, size: size * 0.4)
                        .foregroundStyle(Theme.onPrimaryContainer)
                        .id(icon)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                } else {
                    // 46 punti con la forma da 196, come prima; più grande sull'iPad largo.
                    BCWLogo(size: (size * 0.235).rounded(), stacked: true)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            // Con l'orbita il tocco sulla nuvola va all'orbita (`BCWOrbit.tap`), che fa riprendere l'alternanza.
            .allowsHitTesting(orbitDiameter == nil)
            .accessibilityHidden(true)
        }
        .frame(height: (orbitDiameter ?? size) + 8)
        .frame(maxWidth: .infinity)
        // Solo l'orbita si legge con VoiceOver (le sue funzioni sono pulsanti).
        .accessibilityHidden(orbitDiameter == nil)
    }
}

// MARK: - Pagina che esce

/// La pagina che esce durante il cambio di passaggio. Se la parte ferma in alto cambia altezza (l'orbita
/// dell'account BCW è molto più alta delle forme), la pagina che esce finisce sotto la barra come se fosse
/// scorsa: con Liquid Glass iOS le disegnava sopra l'effetto del bordo (un velo sfocato dietro la forma per
/// mezzo secondo, segnalato dall'utente), senza la barra passava su `surface-container`. Uscendo il suo
/// effetto del bordo è spento e il suo scorrimento non conta per la barra (`pageScrollLeaving`).
private struct OnboardingPageLeaving: ViewModifier {
    let leaving: Bool

    func body(content: Content) -> some View {
        // L'effetto del bordo lo spegne `OnboardingPage`, che legge lo stesso valore.
        content.environment(\.pageScrollLeaving, leaving)
    }
}

/// La pagina che entra mentre la parte ferma in alto si accorcia: il contenuto che scorre parte più in basso
/// di `lift` e sale con la molla del cambio di passaggio (`OnboardingPage` lo legge dall'ambiente). Un
/// modificatore animabile: il valore arriva fotogramma per fotogramma, come la misura della parte ferma.
private struct OnboardingEntryLift: ViewModifier, Animatable {
    var lift: CGFloat

    var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    func body(content: Content) -> some View {
        content.environment(\.onboardingEntryLift, lift)
    }
}

private extension AnyTransition {
    static func onboardingEntryLift(_ lift: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: OnboardingEntryLift(lift: lift), identity: OnboardingEntryLift(lift: 0)),
                    removal: .identity)
    }

    static var onboardingPageLeaving: AnyTransition {
        .asymmetric(insertion: .identity,
                    removal: .modifier(active: OnboardingPageLeaving(leaving: true), identity: OnboardingPageLeaving(leaving: false)))
    }
}

// MARK: - Comparsa a scaglioni

/// Gli elementi di una pagina salgono e compaiono uno dopo l'altro.
private struct Staggered: ViewModifier {
    let index: Int
    @State private var appeared = false
    /// Una copia (`ThemeReveal`) comincia da dov'è la schermata: è già comparso tutto.
    @Environment(\.onboardingIsSettled) private var settled

    func body(content: Content) -> some View {
        let shown = appeared || settled
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 22)
            .scaleEffect(shown ? 1 : 0.97)
            .onAppear {
                withAnimation(Motion.spatialSlow.delay(0.05 + Double(index) * 0.055)) { appeared = true }
            }
    }
}

extension View {
    func staggered(_ index: Int) -> some View { modifier(Staggered(index: index)) }
}

// MARK: - Parti comuni

/// Titolo, spiegazione e contenuto che scorrono, con le azioni ferme in fondo. Sull'iPad largo titolo e
/// spiegazione vanno nella colonna a sinistra (`onboardingHeadingSink`) e le azioni in fila a destra.
struct OnboardingPage<Content: View, Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions
    @Environment(\.onboardingWide) private var wide
    @Environment(\.onboardingHeadingSink) private var headingSink
    @Environment(\.onboardingPageHeightSink) private var heightSink
    @Environment(\.pageScrollLeaving) private var leaving
    @Environment(\.onboardingEntryLift) private var entryLift
    /// Altezze del contenuto (intero, come se non scorresse) e delle azioni, per `heightSink`.
    @State private var heights = UnobservedValue<(content: CGFloat, actions: CGFloat)>((0, 0))
    /// Il contenuto sta tutto nello spazio della pagina: non scorre, quindi niente effetto del bordo (Liquid
    /// Glass) né sfondo della barra da pagina scorsa. Quando la parte ferma cresce (l'orbita dell'account
    /// BCW compare un attimo dopo la pagina) il contenuto finiva per un istante sotto la barra e compariva
    /// un velo dietro la forma.
    @State private var fits = true
    /// Il contenuto è passato sotto la parte ferma (scorrendo).
    @State private var scrolled = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 24 : 20) {
                    if !wide {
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
                    }
                    content()
                }
                // Sull'iPad largo 8 punti ai lati dentro lo scorrimento, che sporge di altrettanto: forme
                // e contorni delle scelte non vengono tagliati.
                .padding(.horizontal, wide ? 8 : 24)
                .padding(.top, wide ? 4 : 14)
                .padding(.bottom, wide ? 24 : 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    heights.value.content = height
                    sendHeight()
                }
                // Entrando mentre la parte ferma si accorcia (dopo la misura: non conta per l'orbita).
                .padding(.top, entryLift)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            // `containerSize` è già lo spazio visibile, senza la parte ferma (misurato: con l'orbita 291 punti
            // e 425 di margine in alto, contenuto 282).
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height <= geometry.containerSize.height + 0.5
            } action: { _, value in
                fits = value
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0.5
            } action: { _, value in
                scrolled = value
            }
            .tracksPageScroll(!fits)
            .modifier(CopiedScroll())
            // Qui e non solo in `pinnedHeader`: vale l'impostazione più vicina allo scorrimento. Solo a pagina
            // scorsa: ferma in cima sotto la barra non c'è nulla da sfocare, mentre durante il cambio di passaggio
            // la parte ferma può essere ancora più alta del margine della pagina e l'effetto sfocava la pagina
            // che entrava.
            .scrollEdgeEffectHidden(fits || leaving || !scrolled || !ThemeStore.shared.liquidGlass, for: .top)
            .padding(.horizontal, wide ? -8 : 0)
            OnboardingActionsLayout(wide: wide) {
                actions()
            }
            .environment(\.m3ButtonSizeOverride, wide ? .m : nil)
            .padding(wide ? EdgeInsets(top: 16, leading: 0, bottom: 0, trailing: 0)
                     : EdgeInsets(top: 8, leading: 24, bottom: 12, trailing: 24))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                heights.value.actions = height
                sendHeight()
            }
        }
        // Sempre, anche nella finestra stretta: allargandola il titolo è già pronto per la colonna.
        .onAppear { sendHeading() }
        .onChange(of: title) { sendHeading() }
        .onChange(of: subtitle) { sendHeading() }
    }

    private func sendHeading() {
        headingSink?.set(OnboardingHeading(title: title, subtitle: subtitle))
    }

    private func sendHeight() {
        guard let heightSink, heights.value.content > 0, heights.value.actions > 0 else { return }
        heightSink.set(heights.value.content + heights.value.actions)
    }
}

/// Titolo e spiegazione del passaggio nella colonna a sinistra dell'iPad largo (40 e 16 punti, come il web).
private struct OnboardingAsideHeading: View {
    let heading: OnboardingHeading

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading.title)
                .font(.m3(40, weight: 500, rounded: true))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(heading.subtitle)
                .font(.m3(16))
                .lineSpacing(4)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Titolo e spiegazione di un passaggio.
struct OnboardingHeading: Hashable {
    var title: String
    var subtitle: String
}

/// Dove `OnboardingPage` manda titolo e spiegazione (li mostra `OnboardingView` sull'iPad largo).
struct OnboardingHeadingSink {
    let set: (OnboardingHeading) -> Void
}

/// Dove `OnboardingPage` manda l'altezza di cui ha bisogno (contenuto e azioni, senza scorrere): solo il
/// passaggio dell'account BCW, per la misura dell'orbita.
struct OnboardingPageHeightSink {
    let set: (CGFloat) -> Void
}

/// Le copie della schermata (`ThemeReveal`) scorrono insieme a quella vera.
private struct CopiedScroll: ViewModifier {
    @Environment(OnboardingState.self) private var state
    @Environment(\.onboardingIsCopy) private var isCopy
    @State private var position = ScrollPosition()

    func body(content: Content) -> some View {
        if isCopy {
            content
                .scrollPosition($position)
                .onChange(of: state.scrollOffset, initial: true) { position.scrollTo(y: $1) }
        } else {
            content
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { state.scrollOffset = $1 }
        }
    }
}

extension EnvironmentValues {
    /// Una copia dell'introduzione con i colori di prima (`ThemeReveal`).
    @Entry var onboardingIsCopy = false
    /// La pagina è già tutta comparsa: niente `staggered`.
    @Entry var onboardingIsSettled = false
    /// Introduzione sull'iPad largo: pannello in due colonne, come la versione web da 840 px.
    @Entry var onboardingWide = false
    /// Di quanto è ancora più in basso il contenuto della pagina che entra (`OnboardingEntryLift`).
    @Entry var onboardingEntryLift: CGFloat = 0
    @Entry var onboardingHeadingSink: OnboardingHeadingSink?
    @Entry var onboardingPageHeightSink: OnboardingPageHeightSink?
}

/// Le due colonne dell'introduzione: la prima (forma, e sull'iPad largo titolo e spiegazione) larga 0,
/// fissa (iPhone in orizzontale) o 5/12 dello spazio con 56 punti prima della seconda (iPad largo, come
/// la griglia 5fr/7fr del web); la seconda, il passaggio, prende il resto.
private struct OnboardingColumns: Layout {
    enum Mode: Equatable {
        case single
        case side(CGFloat)
        case proportional
    }

    var mode: Mode

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else {
            for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
            return
        }
        let (side, spacing): (CGFloat, CGFloat) = switch mode {
        case .single: (0, 0)
        case let .side(width): (width, 0)
        case .proportional: (((bounds.width - 56) * 5 / 12).rounded(), 56)
        }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: side, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX + side + spacing, y: bounds.minY),
                          proposal: ProposedViewSize(width: bounds.width - side - spacing, height: bounds.height))
    }
}

/// Le azioni in fondo al passaggio. Nella finestra stretta una sotto l'altra, larghe quanto il passaggio.
/// Sull'iPad largo in fila, larghe quanto il testo e allineate a destra con la principale (la prima)
/// per ultima, come `.ob-actions` del web (`row-reverse`, a capo se non ci stanno); la principale almeno
/// 176 punti. Con `leading` (accoglienza e fine) in fila da sinistra, nell'ordine.
private struct OnboardingActionsLayout: Layout {
    var wide: Bool
    var leading = false

    private struct Item {
        let index: Int
        let size: CGSize
    }

    private struct Row {
        var items: [Item] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private static let narrowSpacing: CGFloat = 8
    private static let rowSpacing: CGFloat = 8
    private static let itemSpacing: CGFloat = 12

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for (index, subview) in subviews.enumerated() {
            let ideal = subview.sizeThatFits(.unspecified)
            guard ideal.width > 0 else { continue }
            let size = CGSize(width: index == 0 ? max(ideal.width, 176) : ideal.width, height: ideal.height)
            let added = row.items.isEmpty ? size.width : row.width + Self.itemSpacing + size.width
            if !row.items.isEmpty && added > width {
                rows.append(row)
                row = Row()
            }
            row.width = row.items.isEmpty ? size.width : row.width + Self.itemSpacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(Item(index: index, size: size))
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if wide {
            let rows = rows(subviews, width: proposal.width ?? .infinity)
            let height = rows.map(\.height).reduce(0, +) + Self.rowSpacing * CGFloat(max(0, rows.count - 1))
            return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
        }
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.filter { $0 > 0 }
        return CGSize(width: width, height: heights.reduce(0, +) + Self.narrowSpacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if wide {
            var y = bounds.minY
            for row in rows(subviews, width: bounds.width) {
                var x = leading ? bounds.minX : bounds.maxX - row.width
                for item in leading ? row.items : row.items.reversed() {
                    subviews[item.index].place(at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2),
                                               proposal: ProposedViewSize(item.size))
                    x += item.size.width + Self.itemSpacing
                }
                y += row.height + Self.rowSpacing
            }
            return
        }
        var y = bounds.minY
        for subview in subviews {
            let height = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            guard height > 0 else { continue }
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height + Self.narrowSpacing
        }
    }
}

/// Due azioni secondarie affiancate. Nella finestra stretta in una riga sotto la principale; sull'iPad
/// largo diventano voci della fila di `OnboardingActionsLayout` (come `.ob-row { display: contents }` del
/// web): dentro un `HStack` misurato a misura ideale i due pulsanti larghi si dividevano lo spazio a metà
/// e il primo veniva troncato ("Ho già un…").
private struct OnboardingSecondaryActions<Content: View>: View {
    @Environment(\.onboardingWide) private var wide
    @ViewBuilder let content: Content

    var body: some View {
        if wide {
            content
        } else {
            HStack(spacing: 8) { content }
        }
    }
}

/// Il pulsante principale: "Continua" con la freccia.
struct NextButton: View {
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
    @Environment(\.onboardingWide) private var wide

    var body: some View {
        Group {
            if wide {
                OnboardingCenterPage(title: "Ciao! Questa è BCW", text: Self.text) {
                    NextButton(title: "Inizia", action: next)
                    SkipButton(title: "Salta introduzione", style: .m3(.text, size: .m, wide: true), action: skip)
                }
            } else {
                narrow
            }
        }
        // Prepara i colori: il primo calcolo carica JavaScriptCore e farebbe aspettare il primo tocco.
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            OnboardingColorsPage.prepare()
        }
    }

    private static let text = "Better ClasseViVa: voti, compiti, orario e comunicazioni di Classeviva, in un'app fatta su misura per te."

    private var narrow: some View {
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
                Text(Self.text)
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
    }
}

/// Accoglienza e fine sull'iPad largo (come il web): nella colonna a destra titolo da 52 punti, testo e
/// pulsanti in fila, allineati a sinistra e centrati in altezza; la forma sta a sinistra.
private struct OnboardingCenterPage<Actions: View>: View {
    let title: String
    let text: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.m3(52, weight: 500, rounded: true))
                    .tracking(-0.8)
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(3)
                    .accessibilityAddTraits(.isHeader)
                    .staggered(0)
                Text(text)
                    .font(.m3(18))
                    .lineSpacing(5)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 480, alignment: .leading)
                    .staggered(1)
            }
            OnboardingActionsLayout(wide: true, leading: true) {
                actions()
            }
            .environment(\.m3ButtonSizeOverride, .m)
            .staggered(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Colori

private struct OnboardingColorsPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.onboardingWide) private var wide
    let next: () -> Void
    /// Le forme dei campioni: ogni colore la sua.
    private static let shapes: [MaterialShapeName] = [.cookie9Sided, .sunny, .clover4Leaf, .cookie6Sided, .gem,
                                                      .softBurst, .flower, .puffy, .cookie12Sided, .pentagon]
    @Environment(OnboardingState.self) private var state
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
        let chosen = state.hasChosenColor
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
            // Sull'iPad largo quanti ne stanno (al massimo sei).
            EvenRows(perRow: wide ? 6 : 4, rowSpacing: wide ? 20 : 16) {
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

    private func choose(_ hex: String, from frame: CGRect, then next: (() -> Void)? = nil) {
        ThemeReveal.shared.recolor(from: frame == .zero ? nil : CGPoint(x: frame.midX, y: frame.midY), step: .colors, colorScheme: colorScheme) {
            ThemeStore.shared.isMonochrome = false
            ThemeStore.shared.accentColor = hex
            state.hasChosenColor = true
            next?()
        }
    }

    /// "Continua": rivedendo l'introduzione senza scegliere un colore si tiene quello di prima, che
    /// torna con il cerchio dal pulsante.
    private func proceed() {
        if !state.hasChosenColor, let previous = Onboarding.shared.previousAccent {
            choose(previous, from: nextFrame.value, then: next)
        } else {
            next()
        }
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
    @Environment(\.onboardingWide) private var wide

    var body: some View {
        // Più grandi sull'iPad largo (come i campioni del web da 840 px).
        let side: CGFloat = wide ? (selected ? 74 : 66) : (selected ? 60 : 54)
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
                .frame(width: wide ? 86 : 74, height: wide ? 86 : 74)
                Text(title)
                    .font(.m3(wide ? 13 : 12, weight: selected || previous ? 700 : 500))
                    .foregroundStyle(selected || previous ? Theme.ink : Theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: wide ? 88 : 76)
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
    @Environment(\.onboardingWide) private var wide
    @Environment(\.colorScheme) private var colorScheme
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
                HStack(spacing: wide ? 16 : 10) {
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
            ThemeReveal.shared.recolor(from: CGPoint(x: modeFrame.minX + width * (CGFloat(index) + 0.5), y: modeFrame.midY),
                                       step: .interface, colorScheme: colorScheme) {
                withAnimation(Motion.spatial) { model.preferences.appearance = mode }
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
struct PreviewChoice<Preview: View>: View {
    let title: String
    let subtitle: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let preview: () -> Preview
    @Environment(\.onboardingWide) private var wide

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                preview()
                    // Più alta sull'iPad largo, come sul web.
                    .frame(height: wide ? 168 : 124)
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
            .padding(wide ? 12 : 10)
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

/// Il consiglio sotto una scelta ("Consigliato", "Consigliato per iPad"): una pillola tonale piccola.
private struct RecommendationBadge: View {
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Icon("thumbsUp", size: 16)
                .accessibilityHidden(true)
            Text(title)
                .font(.m3(13, weight: 600))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Theme.onTertiaryContainer)
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(height: 28)
        .background(Theme.tertiaryContainer, in: .capsule)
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
    @Environment(\.onboardingWide) private var wide
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape
    let next: () -> Void

    /// La vista del layout in cui si sta facendo l'introduzione (4.1.2, come la Dashboard): desktop
    /// sull'iPad largo e sull'iPhone in orizzontale.
    private var desktop: Bool { windowClass == .regular || phoneLandscape }
    private var mode: DashboardMode { model.preferences.dashboardMode(desktop: desktop) }

    var body: some View {
        OnboardingPage(title: "Come vuoi la Dashboard?",
                       subtitle: "È la prima cosa che vedi: i prossimi compiti, le verifiche e gli eventi. Si cambia anche dopo, in Impostazioni › Dashboard.") {
            VStack(spacing: 10) {
                HStack(spacing: wide ? 16 : 10) {
                    PreviewChoice(title: "Lista", subtitle: "Vista compatta", selected: mode == .list) {
                        choose(.list)
                    } preview: {
                        DashboardModePreview(mode: .list)
                    }
                    PreviewChoice(title: "Calendario", subtitle: "Vista estesa", selected: mode == .calendar) {
                        choose(.calendar)
                    } preview: {
                        DashboardModePreview(mode: .calendar)
                    }
                }
                // Il consiglio sotto la scelta adatta al dispositivo (schema dell'utente, 4.1): la Lista
                // sull'iPhone, il Calendario (con "Nei prossimi giorni" accanto) sull'iPad.
                HStack(spacing: wide ? 16 : 10) {
                    ForEach([DashboardMode.list, .calendar], id: \.self) { mode in
                        ZStack {
                            if mode == Self.recommended {
                                RecommendationBadge(title: WindowClass.isPad ? "Consigliato per iPad" : "Consigliato")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .staggered(1)
        } actions: {
            NextButton(action: next)
        }
    }

    /// La vista consigliata per questo dispositivo.
    static var recommended: DashboardMode { WindowClass.isPad ? .calendar : .list }

    private func choose(_ mode: DashboardMode) {
        guard self.mode != mode else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { model.preferences.setDashboardMode(mode, desktop: desktop) }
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
                // L'orario direttamente qui (richiesta dell'utente, 4.1), come in Impostazioni › Notifiche ›
                // Promemoria: sempre al suo posto, spento e grigio finché i promemoria sono spenti.
                let reminders = preferences.homeworkReminders
                SelectRow("Orario", icon: "clock", selection: $preferences.reminderHour,
                          options: (14...22).map { ($0, "\($0):00", nil) })
                    .disabled(!reminders)
                    .opacity(reminders ? 1 : 0.5)
                    .animation(Motion.effects, value: reminders)
            }
            .staggered(3)
        } actions: {
            NextButton(action: next)
        }
        .sheet(isPresented: $choosingNews) { NewsChoicesSheet() }
        .onChange(of: model.preferences.homeworkReminders) { Task { await model.rescheduleReminders() } }
        .onChange(of: model.preferences.reminderHour) { Task { await model.rescheduleReminders() } }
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
    /// Foglio dell'accesso con SPID o CIE.
    @State private var usingIdentity = false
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
                       subtitle: isSignedIn ? (model.isCloud && !accounts.contains(where: \.usesIdentity) ? "Account Classeviva abbinati all'account BCW" : "Account Classeviva")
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
                    OnboardingSecondaryActions {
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
        .identityLogin(isPresented: $usingIdentity) { signIn in
            isLoading = true
            Task {
                await model.enter(signIn)
                isLoading = false
                next()
            }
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
            return [.cancel(), DialogAction(title: unlinks(request) ? "Scollega" : "Esci", style: .destructive) {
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
            IdentityLoginButton {
                focused = nil
                errorMessage = nil
                usingIdentity = true
            }
            .disabled(isLoading)
            .padding(.top, 2)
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
        // Con un account solo con SPID o CIE, che non è abbinato, si esce e basta.
        let unlinks = cloud && (accounts.count > 1 || accounts.first.map(model.isLinked) ?? true)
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
                    Label { Text(cloud ? "Aggiungi un altro account" : "Aggiungi account") } icon: { Icon("plus") }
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
                        Text(unlinks ? (accounts.count > 1 ? "Scollega da BCW…" : "Scollega da BCW")
                             : (accounts.count > 1 ? "Esci da Classeviva…" : "Esci da Classeviva"))
                    } icon: {
                        Icon(unlinks ? "minusCircle" : "logout")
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
        let linked = model.isLinked(account)
        return HStack(spacing: 10) {
            // La card esce dal bordo sinistro quanto basta a tagliare a metà l'avatar (come nello schema):
            // il nome resta intero.
            OnboardingAccountCard(account: account, isActive: isActive, index: index)
                .padding(.leading, exiting ? -Self.slide : 0)
            if exiting {
                Button(linked ? "Scollega" : "Esci") {
                    if linked {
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

    /// Uscendo si scollega dall'account BCW (un account con SPID o CIE non è abbinato: si toglie e basta).
    private func unlinks(_ request: PendingExit?) -> Bool {
        if case let .account(account) = request { return model.isLinked(account) }
        return model.isCloud
    }

    private var exitTitle: String {
        switch pendingExit {
        case let .account(account): model.isLinked(account) ? "Scollegare \(account.name)?" : "Vuoi uscire da \(account.name)?"
        case .all: model.isCloud ? "Scollegare tutti gli account?" : "Vuoi uscire da tutti gli account?"
        case nil: ""
        }
    }

    private var exitMessage: String {
        let bcw = model.cloud?.user.username ?? ""
        switch pendingExit {
        case let .account(account):
            return model.isLinked(account)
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

    /// Toglie account dal dispositivo (non quelli abbinati all'account BCW).
    private func remove(_ removed: [SavedAccount]) {
        #if DEBUG
        if previewAccounts != nil {
            previewAccounts?.removeAll { account in removed.contains { $0.id == account.id } }
            if previewAccounts?.isEmpty == true { previewAccounts = nil }
            return
        }
        #endif
        if !model.isCloud, removed.count == model.accounts.count {
            model.removeAllAccounts()
        } else {
            for account in removed { model.removeAccount(account.id) }
        }
    }

    private func perform(_ request: PendingExit) {
        errorMessage = nil
        if !unlinks(request) {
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
                Text(account.detail)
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
    @Environment(BCWOrbitModel.self) private var orbit
    @Environment(\.onboardingWide) private var wide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        OnboardingPage(title: session != nil ? "Sei già dentro" : "Crea un account BCW",
                       subtitle: session != nil ? "Account BCW"
                           : "È facoltativo. Con un nome utente e una password ritrovi tutto su ogni dispositivo.") {
            if let session {
                signedIn(session)
                    .staggered(1)
            } else {
                if choice == .none {
                    // Le funzioni girano attorno alla nuvola in cima (`BCWOrbit`, richiesta dell'utente,
                    // 4.1): qui la spiegazione di quella scelta.
                    // Sull'iPad largo tutte le funzioni in elenco: c'è lo spazio (richiesta dell'utente, 4.1).
                    Group {
                        if wide {
                            BCWFeatureList(autoAdvance: cycles)
                        } else {
                            BCWFeatureCard(autoAdvance: cycles)
                        }
                    }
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
                OnboardingSecondaryActions {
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
                  message: model.cloudSignOutMessage) {
            [.cancel(), DialogAction(title: "Esci", style: .destructive) { Task { await model.cloudSignOut() } }]
        }
        .onAppear {
            if username.isEmpty { username = model.lastCloudUsername ?? "" }
            updateOrbit()
        }
        .onChange(of: choice) { updateOrbit() }
        .onChange(of: session == nil) { updateOrbit() }
        // Finché non si tocca nulla le funzioni si alternano da sole (non con il movimento ridotto). L'attesa
        // riparte a ogni cambio, come la pillola dei puntini che si riempie (`FeatureDots`).
        .task(id: CycleKey(feature: orbit.selected, running: cycles)) {
            guard cycles else { return }
            try? await Task.sleep(for: .seconds(BCWOrbitModel.interval))
            guard !Task.isCancelled, cycles else { return }
            orbit.show(orbit.selected.next, forward: true, byUser: false)
        }
    }

    /// L'orbita si vede senza account e senza il modulo aperto.
    private func updateOrbit() {
        let hidden = session != nil || choice != .none
        guard orbit.hidden != hidden else { return }
        withAnimation(Motion.spatial) { orbit.hidden = hidden }
    }

    private var cycles: Bool {
        session == nil && choice == .none && !orbit.userPicked && BCWOrbitModel.autoAdvanceAllowed(reduceMotion: reduceMotion)
    }

    private struct CycleKey: Equatable {
        let feature: BCWFeature
        let running: Bool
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
            IdentityCloudNote()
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
                                  + " dalle lezioni già registrate su Classeviva: indica quando comincia la prima ora e quanto dura. Prima di applicarlo vedrai un'anteprima.") {
            TimetableGenerationFields(settings: $settings)
                .staggered(1)
            if let arriving = model.smart.arrivingModel, !model.smart.canWrite {
                ListFooter("\(arriving) si sta ancora scaricando: per ora l'orario lo ricava BCW con le regole.")
            }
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
                              subtitle: "\(lessons == 1 ? "1 lezione ricavata" : "\(lessons) lezioni ricavate") da \(draft.analyzedDays) giorni di registro. \(draft.modelNote.map { "\($0) " } ?? "")Controlla che torni: potrai cambiarla quando vuoi nella scheda Orario.") {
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
            OnboardingSecondaryActions {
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
    @Environment(\.onboardingWide) private var wide
    let finish: (CGPoint?) -> Void
    @State private var frame = CGRect.zero
    @State private var burst = false

    private var isSignedIn: Bool { model.phase == .signedIn }

    // Niente nome con un account genitore: sulla tessera c'è quello dello studente.
    private var title: String {
        isSignedIn && !model.isDemo && !model.isParentAccount ? "Tutto pronto, \(firstName)!" : "Tutto pronto!"
    }

    private var text: String {
        let text = isSignedIn ? "BCW è fatta su misura per te. Puoi rivedere questa introduzione quando vuoi, in Impostazioni › Generale."
            : "Manca solo l'accesso a Classeviva: lo trovi nella prossima schermata."
        guard let arriving = model.smart.arrivingModel else { return text }
        return "\(text) \(arriving) si sta ancora scaricando: quando è pronto si accende da solo."
    }

    var body: some View {
        if wide {
            // Sull'iPad largo i coriandoli escono dalla forma, nella colonna a sinistra.
            OnboardingCenterPage(title: title, text: text) {
                finishButton
            }
            .sensoryFeedback(.success, trigger: burst)
            .onAppear { burst = true }
        } else {
            narrow
        }
    }

    private var finishButton: some View {
        NextButton(title: isSignedIn ? "Apri BCW" : "Vai all'accesso") {
            Haptics.success()
            finish(frame == .zero ? nil : CGPoint(x: frame.midX, y: frame.midY))
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
    }

    private var narrow: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)
            VStack(spacing: 12) {
                Text(title)
                    .font(.m3(40, weight: 500, rounded: true))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                    .staggered(0)
                Text(text)
                    .font(.m3(16))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .staggered(1)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 16)
            finishButton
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

    /// Più grandi e più lontani attorno alla forma grande dell'iPad largo.
    var scale: CGFloat = 1
    @State private var flying = false
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if !reduceMotion, ThemeStore.shared.motion != .reduced {
                ForEach(Self.pieces) { piece in
                    MaterialShape(piece.shape)
                        .fill(color(piece.id))
                        .frame(width: piece.size * scale, height: piece.size * scale)
                        .rotationEffect(.degrees(flying ? piece.spin : 0))
                        .offset(x: flying ? cos(piece.angle * .pi / 180) * piece.distance * scale : 0,
                                y: flying ? sin(piece.angle * .pi / 180) * piece.distance * scale : 0)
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
