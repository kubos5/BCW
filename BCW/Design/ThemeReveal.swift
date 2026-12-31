import SwiftUI
import UIKit

/// Cambio di colori con un cerchio che si allarga dal punto toccato (Material 3 Expressive), come in BCW per Android 5.0:
/// dentro e fuori dal cerchio c'è la stessa schermata, dal vivo, senza fotografie. Animazioni, scorrimento e tocchi
/// continuano da tutte e due le parti e un cerchio nuovo può partire mentre altri si allargano.
///
/// - Nell'introduzione (`recolor`) sopra la schermata vera, che ha già i colori nuovi, c'è per ogni cerchio una sua copia
///   con i colori di prima e un foro che cresce. Le copie leggono lo stesso `OnboardingState`, quindi fanno le stesse cose
///   nello stesso momento.
/// - Aprendo l'introduzione (`open`) il cerchio la scopre sopra l'app, che resta con i suoi colori; chiudendola (`close`) è
///   l'introduzione a restare com'era mentre il cerchio scopre l'app.
///
/// I colori diversi nello stesso momento li danno i livelli del tema (`ThemeLayers`). Con le animazioni ridotte è una
/// dissolvenza.
@Observable
final class ThemeReveal {
    static let shared = ThemeReveal()

    /// Un cerchio, in coordinate della finestra.
    struct Circle: Identifiable, Equatable {
        /// Per una copia è anche il suo livello del tema.
        let id: Int
        let center: CGPoint
        /// Fino all'angolo più lontano, più lo spessore del bordo.
        let radius: CGFloat
        /// Il primario nuovo, sul bordo.
        var ring = Color.clear
        /// `nil`: deve ancora partire.
        var start: Date?

        /// Curva "emphasized" di Material 3: parte piano, accelera, si posa.
        private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.42, y: 0), endControlPoint: UnitPoint(x: 0.18, y: 1))

        /// Il tempo passato, da 0 a 1.
        func time(at date: Date) -> Double {
            start.map { min(max(date.timeIntervalSince($0) / ThemeReveal.duration, 0), 1) } ?? 0
        }

        func frame(at date: Date) -> CGRect {
            let radius = max(0.5, radius * Self.curve.value(at: time(at: date)))
            return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        }

        /// Il bordo del cerchio nasce spesso, si assottiglia e svanisce.
        func ringStyle(at date: Date) -> (width: CGFloat, opacity: Double) {
            let time = time(at: date)
            let opacity = time < 0.12 ? 0.5 * time / 0.12 : time < 0.6 ? 0.5 - 0.2 * (time - 0.12) / 0.48 : 0.3 * (1 - (time - 0.6) / 0.4)
            return (26 - 24 * Self.curve.value(at: time), opacity)
        }
    }

    /// Una copia dell'introduzione con i colori di prima del suo cerchio.
    struct Copy: Identifiable {
        var circle: Circle
        let colorScheme: ColorScheme
        let step: OnboardingStep
        /// Prima del cambio la copia è pronta ma nascosta: la prima volta che si disegna può non essere ancora uguale
        /// (scorrimento).
        var isShown = false
        var id: Int { circle.id }
    }

    /// Dal cerchio più vecchio al più nuovo.
    private(set) var copies: [Copy] = []
    /// L'introduzione che si apre sopra l'app, e quella che si chiude.
    private(set) var opening: Circle?
    private(set) var closing: Circle?

    /// Copie insieme, al massimo: ognuna è una schermata intera. Quella tolta è la più vecchia, quasi del tutto coperta.
    private static let maximumCopies = 4
    @ObservationIgnored private var lastID = ThemeLayers.firstCopy
    @ObservationIgnored private var changes: [Int: () -> Void] = [:]

    static var duration: TimeInterval {
        #if !APPSTORE
        if DebugOverrides.shared.slowAnimations { return 5.75 }
        #endif
        return 1.15
    }

    static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled || ThemeStore.shared.motion == .reduced }

    // MARK: Cerchi

    /// Cambia i colori dell'introduzione, aperta al passaggio `step`.
    /// - Parameters:
    ///   - point: da dove parte il cerchio, in coordinate della finestra (`nil`: il centro).
    ///   - colorScheme: chiaro o scuro prima del cambio.
    ///   - changes: il cambio (colori, chiaro o scuro, che cosa si vede), fatto appena la copia è pronta.
    func recolor(from point: CGPoint?, step: OnboardingStep, colorScheme: ColorScheme, changes: @escaping () -> Void) {
        guard !Self.isReduced, let window = Self.keyWindow else { return fade(changes) }
        Haptics.soft()
        // Il cerchio di prima non è ancora partito (tocchi ravvicinati): ne parte uno solo, da qui, con tutti e due i cambi.
        // Una copia nuova prenderebbe i colori di prima di quel cambio.
        if let index = copies.indices.last, let pending = self.changes[copies[index].id] {
            copies[index].circle = self.circle(from: point, in: window, id: copies[index].id)
            self.changes[copies[index].id] = {
                pending()
                changes()
            }
            return
        }
        let circle = circle(from: point, in: window)
        ThemeLayers.hold(circle.id, ThemeStore.shared.shownScheme)
        self.changes[circle.id] = changes
        copies.append(Copy(circle: circle, colorScheme: colorScheme, step: step))
        if copies.count > Self.maximumCopies { removeCopies(through: copies[copies.count - Self.maximumCopies - 1].id) }
    }

    /// La copia c'è: si cambia il tema sotto e il cerchio parte.
    func copyAppeared(_ id: Int) {
        guard changes[id] != nil else { return }
        Task {
            await Self.nextFrame()
            // Preso adesso: fino a qui un altro tocco può aggiungere il suo cambio (`recolor`).
            guard let change = changes.removeValue(forKey: id) else { return }
            if let index = copies.firstIndex(where: { $0.id == id }) { copies[index].isShown = true }
            change()
            let ring = ThemeStore.shared.colors.primary
            await run { start in
                guard let index = self.copies.firstIndex(where: { $0.id == id }) else { return }
                self.copies[index].circle.ring = ring
                self.copies[index].circle.start = start
            }
            // Ha coperto tutto: anche le copie di prima non si vedono più.
            removeCopies(through: id)
        }
    }

    private func removeCopies(through id: Int) {
        for copy in copies where copy.id <= id {
            changes.removeValue(forKey: copy.id)?()
            ThemeLayers.hold(copy.id, nil)
        }
        copies.removeAll { $0.id <= id }
    }

    /// Apre l'introduzione (`changes`) sopra l'app, che tiene i suoi colori finché l'introduzione è aperta.
    func open(changes: () -> Void) {
        guard !Self.isReduced, let window = Self.keyWindow else { return fade(changes) }
        Haptics.soft()
        ThemeLayers.hold(ThemeLayers.app, ThemeStore.shared.shownScheme)
        opening = circle(from: nil, in: window)
        changes()
        let ring = ThemeStore.shared.colors.primary
        Task {
            await run { self.opening?.ring = ring; self.opening?.start = $0 }
            opening = nil
            Theme.applyTint()
        }
    }

    /// Chiude l'introduzione (`changes`): il cerchio scopre ciò che c'è sotto, con i colori veri.
    func close(from point: CGPoint?, changes: () -> Void) {
        guard !Self.isReduced, let window = Self.keyWindow else {
            fade {
                changes()
                releaseApp()
            }
            return
        }
        Haptics.soft()
        ThemeLayers.hold(ThemeLayers.onboarding, ThemeStore.shared.shownScheme)
        closing = circle(from: point, in: window)
        changes()
        releaseApp()
        let ring = ThemeStore.shared.colors.primary
        Task {
            await run { self.closing?.ring = ring; self.closing?.start = $0 }
            closing = nil
            ThemeLayers.hold(ThemeLayers.onboarding, nil)
        }
    }

    private func releaseApp() {
        ThemeLayers.hold(ThemeLayers.app, nil)
        ThemeStore.shared.refreshColors()
        Theme.applyTint()
    }

    private func fade(_ changes: () -> Void) {
        withAnimation(.easeOut(duration: 0.2)) { changes() }
        Theme.applyTint()
    }

    /// Fa partire un cerchio quando il cambio è già sullo schermo (il primo fotogramma può essere lungo: il cerchio
    /// salterebbe l'inizio) e aspetta che abbia coperto tutto.
    private func run(_ start: (Date) -> Void) async {
        await Self.nextFrame()
        await Self.nextFrame()
        start(.now)
        try? await Task.sleep(for: .seconds(Self.duration))
    }

    private func circle(from point: CGPoint?, in window: UIWindow, id: Int? = nil) -> Circle {
        let bounds = window.bounds
        let center = point ?? CGPoint(x: bounds.midX, y: bounds.midY)
        let width = max(center.x - bounds.minX, bounds.maxX - center.x)
        let height = max(center.y - bounds.minY, bounds.maxY - center.y)
        if id == nil { lastID += 1 }
        return Circle(id: id ?? lastID, center: center, radius: hypot(width, height) + 8)
    }

    private static var keyWindow: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.keyWindow ?? scene?.windows.first
    }

    private static func nextFrame() async {
        await withCheckedContinuation { continuation in
            FrameWaiter.wait { continuation.resume() }
        }
    }
}

/// Avvisa al prossimo fotogramma.
private final class FrameWaiter: NSObject {
    private let action: () -> Void

    private init(_ action: @escaping () -> Void) { self.action = action }

    static func wait(_ action: @escaping () -> Void) {
        CADisplayLink(target: FrameWaiter(action), selector: #selector(tick(_:))).add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        link.invalidate()
        action()
    }
}

// MARK: - Ritaglio e bordo dei cerchi

/// Ciò che si vede di una schermata: solo dentro a `inside`, e fuori da `holes`.
private nonisolated struct RevealShape: Shape {
    let inside: CGRect?
    let holes: [CGRect]
    /// La finestra e i cerchi rispetto alla vista: il contenuto sta anche sotto le zone non sicure.
    let window: RevealWindow

    func path(in rect: CGRect) -> Path {
        // Senza cerchi la finestra intera: un ritaglio più grande nasconderebbe a UIKit l'angolo dei controlli della
        // finestra di iPadOS (vedi `PanelShape`). Al primo fotogramma non è ancora misurata: niente ritaglio, o si vedrebbe
        // ciò che c'è sotto.
        let whole = window.bounds.isEmpty ? rect.insetBy(dx: -200, dy: -200) : window.local(window.bounds)
        let path = inside.map { Path(ellipseIn: window.local($0)) } ?? Path(whole)
        // Prima i fori insieme, poi una sottrazione sola: togliendo un cerchio da un tracciato già vuoto resta il cerchio, e
        // dentro il più nuovo ricompariva la copia più vecchia.
        guard let first = holes.first else { return path }
        let hole = holes.dropFirst().reduce(Path(ellipseIn: window.local(first))) { $0.union(Path(ellipseIn: window.local($1))) }
        return path.subtracting(hole)
    }
}

private nonisolated struct RevealWindow: Equatable {
    var bounds = CGRect.zero
    var origin = CGPoint.zero

    init() {}

    init(_ proxy: GeometryProxy) {
        let frame = proxy.frame(in: .global)
        let insets = proxy.safeAreaInsets
        origin = frame.origin
        bounds = CGRect(x: frame.minX - insets.leading, y: frame.minY - insets.top,
                        width: frame.width + insets.leading + insets.trailing, height: frame.height + insets.top + insets.bottom)
    }

    func local(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -origin.x, dy: -origin.y) }
}

private struct RevealClip: ViewModifier {
    let inside: ThemeReveal.Circle?
    let holes: [ThemeReveal.Circle]
    @State private var window = RevealWindow()

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: inside == nil && holes.isEmpty)) { context in
            content
                // Con un ritaglio dentro l'altro (la chiusura mentre un cerchio si allarga) SwiftUI ritagliava lo sfondo più in
                // basso del resto, di quanto è alta la zona sicura.
                .compositingGroup()
                .clipShape(RevealShape(inside: inside?.frame(at: context.date), holes: holes.map { $0.frame(at: context.date) }, window: window))
        }
        .onGeometryChange(for: RevealWindow.self) { RevealWindow($0) } action: { window = $0 }
    }
}

/// Il bordo di un cerchio, sopra tutto.
private struct RevealRing: View {
    let circle: ThemeReveal.Circle
    @State private var window = RevealWindow()

    var body: some View {
        TimelineView(.animation(paused: circle.start == nil)) { context in
            let style = circle.ringStyle(at: context.date)
            Path(ellipseIn: window.local(circle.frame(at: context.date)))
                .stroke(circle.ring.opacity(style.opacity), lineWidth: style.width)
        }
        .onGeometryChange(for: RevealWindow.self) { RevealWindow($0) } action: { window = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// La schermata si vede solo dentro a `inside` e fuori da `holes`.
    func revealed(inside: ThemeReveal.Circle? = nil, outside holes: [ThemeReveal.Circle]) -> some View {
        modifier(RevealClip(inside: inside, holes: holes))
    }

    func revealRings(_ circles: [ThemeReveal.Circle]) -> some View {
        overlay {
            ZStack { ForEach(circles) { RevealRing(circle: $0) } }
        }
    }
}

// MARK: - Rotazione

/// Una rotazione senza fine che dipende dall'ora: le copie di una schermata girano insieme all'originale.
/// `period`: secondi per giro, negativo nell'altro verso.
struct EndlessSpin: ViewModifier {
    private let period: Double
    private let isOn: Bool
    @State private var start: Double
    @State private var turning = false

    init(period: Double, isOn: Bool) {
        self.period = period
        self.isOn = isOn
        _start = State(initialValue: isOn ? 360 * (CACurrentMediaTime() / period).truncatingRemainder(dividingBy: 1) : 0)
    }

    func body(content: Content) -> some View {
        content
            // Solo la rotazione: misure e comparsa seguono le molle di chi la usa.
            .animation(.linear(duration: abs(period)).repeatForever(autoreverses: false)) {
                $0.rotationEffect(.degrees(start + (turning ? 360 * (period < 0 ? -1 : 1) : 0)))
            }
            .onAppear { turning = isOn }
    }
}
