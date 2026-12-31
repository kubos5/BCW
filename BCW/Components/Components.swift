import SwiftUI

// MARK: - Intestazioni

/// Intestazione di una sezione (22 punti, come `.section-header` nella versione web).
struct SectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.m3(22, weight: 500, rounded: true))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.m3(14))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 4)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = { EmptyView() }
    }
}

/// Occhiello: etichetta breve sopra a un contenuto (title-small nei colori del tema).
struct Eyebrow: View {
    let text: String
    var color: Color = Theme.secondaryInk

    var body: some View {
        Text(text)
            .font(.m3(14, weight: 650))
            .tracking(0.1)
            .foregroundStyle(color)
    }
}

/// Logo di BCW: la scritta in Google Sans Flex e la linea nel colore del marchio.
struct BCWLogo: View {
    var size: CGFloat = 20
    /// La barra sotto la scritta, centrata, invece che a fianco (stessa barra). Le due disposizioni sono
    /// la stessa vista (`AnyLayout`): cambiando `stacked` con un'animazione la barra si sposta con la molla.
    var stacked = false

    var body: some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: size * 0.02))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: size * 0.42))
        layout {
            // Sotto: senza lo spazio vuoto sopra le maiuscole, così il centro è quello che si vede.
            word
                .padding(.top, stacked ? -size * 0.27 : 0)
            Capsule(style: .continuous)
                .fill(Theme.brand)
                .frame(width: size * 1.1, height: size * 0.15)
                // A fianco: all'altezza della metà delle maiuscole.
                .alignmentGuide(.firstTextBaseline) { $0.height + size * 0.2 }
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel("BCW")
    }

    private var word: some View {
        Text("BCW")
            .font(.m3(size, weight: 800, rounded: true))
            .tracking(-size * 0.01)
            .foregroundStyle(Theme.ink)
    }
}

// MARK: - Voti

/// Voto in una forma di M3 Expressive: i voti che fanno media stanno in un "biscotto" a nove
/// lobi nel colore del loro esito, gli altri in un cerchio.
struct GradeBadge: View {
    let grade: Grade
    var size: CGFloat = 48

    var body: some View {
        let tone = Theme.tone(grade)
        let counts = grade.countsTowardAverage
        let text = grade.displayValue
        let factor: CGFloat = text.count > 3 ? 0.27 : (text.count > 2 ? 0.32 : 0.4)
        Shaped(shape: counts ? .cookie9Sided : .circle,
               fill: counts ? tone.container : Theme.surfaceContainerHighest, size: size) {
            Text(text)
                .font(.m3(size * factor, weight: 700, rounded: true).monospacedDigit())
                .tracking(-0.3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(counts ? tone.onContainer : Theme.onSurfaceVariant)
                .strikethrough(grade.canceled)
                .padding(4)
        }
        .accessibilityElement()
        .accessibilityLabel("Voto \(grade.displayValue)")
    }
}

/// Anello che si riempie in proporzione alla media (su 10): un indicatore circolare di M3
/// Expressive, con la parte piena ondulata e uno spazio prima della traccia.
struct AverageRing: View {
    let value: Double?
    var size: CGFloat = 120
    var lineWidth: CGFloat = 10
    var showsLabel = true

    var body: some View {
        let tone = Theme.tone(value: value)
        let progress = min(1, max(0, (value ?? 0) / 10))
        ZStack {
            RingShape(progress: progress, lineWidth: lineWidth, track: true, wavy: false)
                .stroke(tone.container, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            RingShape(progress: progress, lineWidth: lineWidth, track: false, wavy: size >= 60)
                .stroke(tone.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            if showsLabel {
                Text(GradeFormat.average(value))
                    .font(.numeral(size * 0.25, weight: 700))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: size, height: size)
        .animation(Motion.spatialSlow, value: progress)
        .accessibilityElement()
        .accessibilityLabel("Media \(GradeFormat.average(value))")
    }
}

// L'arco dell'anello (`RingShape`) è in `Shared/RingShape.swift`: lo usano anche i widget.

/// Barra di avanzamento lineare e ondulata (dritta finché la parte piena è corta), con lo spazio
/// e il punto finale di M3. Senza `value` (non si sa a che punto è) un tratto d'onda la percorre.
struct WavyProgress: View {
    let value: Double?
    let total: Double
    /// La parte ancora vuota.
    var track: Color = Theme.secondaryContainer
    /// Dritta e ferma: ciò che misura è sospeso, e l'onda che scorre direbbe che va avanti.
    var isStill = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let calm = reduceMotion || ThemeStore.shared.motion == .reduced
        if let value {
            let p = min(1, max(0, total > 0 ? value / total : 0))
            GeometryReader { proxy in
                let active = proxy.size.width * p
                HStack(spacing: 6) {
                    if p > 0 {
                        Group {
                            if isStill { Capsule().fill(Theme.primary).frame(height: 4) } else { MovingWave(color: Theme.primary, paused: calm) }
                        }
                        // Appena cominciata è almeno un punto: più corta non si vedrebbe.
                        .frame(width: max(5, active - 3), height: 12)
                    }
                    if p < 1 {
                        Capsule()
                            .fill(track)
                            .frame(height: 4)
                            .overlay(alignment: .trailing) {
                                Circle().fill(Theme.primary).frame(width: 4, height: 4)
                            }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            .accessibilityElement()
            .accessibilityValue("\(Int(p * 100))%")
        } else {
            TravellingWave(color: Theme.primary, track: track, isStraight: calm)
                .frame(height: 12)
                .accessibilityElement()
                .accessibilityValue("In corso")
        }
    }
}

/// Barra di avanzamento indeterminata: un tratto d'onda va da un capo all'altro e la parte vuota gli si apre intorno. Anche
/// qui anima Core Animation, fuori dal thread principale (`MovingWave`).
private struct TravellingWave: UIViewRepresentable {
    let color: Color
    let track: Color
    /// Con le animazioni ridotte: una linea dritta, che si muove lo stesso perché dice che il lavoro va avanti.
    let isStraight: Bool
    /// Per ricolorarla cambiando tema chiaro/scuro.
    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> TravellingWaveView { TravellingWaveView() }

    func updateUIView(_ view: TravellingWaveView, context: Context) {
        func resolved(_ color: Color) -> CGColor { color.resolve(in: context.environment).cgColor }
        view.update(color: resolved(color), track: resolved(track), isStraight: isStraight)
    }
}

private final class TravellingWaveView: UIView {
    private static let duration: Double = 1.8
    private static let steps = 48
    /// Spazio tra l'onda e la parte vuota, con gli estremi arrotondati.
    private static let gap: CGFloat = 10

    private let wave = CAShapeLayer()
    private let before = CAShapeLayer()
    private let after = CAShapeLayer()
    private var isStraight = false
    private var builtSize: CGSize?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for layer in [before, after, wave] {
            layer.fillColor = nil
            layer.lineWidth = 4
            layer.lineCap = .round
            layer.lineJoin = .round
            self.layer.addSublayer(layer)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func update(color: CGColor, track: CGColor, isStraight: Bool) {
        wave.strokeColor = color
        before.strokeColor = track
        after.strokeColor = track
        if isStraight != self.isStraight {
            self.isStraight = isStraight
            builtSize = nil
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if builtSize != bounds.size || wave.animation(forKey: "travel") == nil { rebuild() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Animazioni tolte da UIKit (es. fuori dalla finestra): si rimettono.
        if window != nil, wave.animation(forKey: "travel") == nil { setNeedsLayout() }
    }

    private func rebuild() {
        builtSize = bounds.size
        guard bounds.width > 4 * Self.gap else { return }
        let line = WaveShape(amplitude: 0, wavelength: MovingWaveView.wavelength).path(in: bounds).cgPath
        before.path = line
        after.path = line
        wave.path = isStraight ? line : WaveShape(amplitude: MovingWaveView.amplitude, wavelength: MovingWaveView.wavelength).path(in: bounds).cgPath
        let gap = Self.gap / bounds.width
        let positions = (0...Self.steps).map { step in
            let time = CGFloat(step) / CGFloat(Self.steps)
            return (tail: Self.eased((time - 0.25) / 0.75), head: Self.eased(time / 0.75))
        }
        travel(wave, start: positions.map(\.tail), end: positions.map(\.head))
        travel(before, start: positions.map { _ in 0 }, end: positions.map { max(0, $0.tail - gap) })
        travel(after, start: positions.map { min(1, $0.head + gap) }, end: positions.map { _ in 1 })
    }

    private static func eased(_ time: CGFloat) -> CGFloat {
        let time = min(1, max(0, time))
        return time * time * (3 - 2 * time)
    }

    private func travel(_ layer: CAShapeLayer, start: [CGFloat], end: [CGFloat]) {
        func animation(_ key: String, _ values: [CGFloat]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = values
            animation.calculationMode = .linear
            animation.duration = Self.duration
            return animation
        }
        let group = CAAnimationGroup()
        group.animations = [animation("strokeStart", start), animation("strokeEnd", end)]
        group.duration = Self.duration
        group.repeatCount = .infinity
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "travel")
    }
}

/// Onda di `WavyProgress` (spessore 4, estremi arrotondati), che scorre di una lunghezza d'onda
/// ogni 1,6 secondi. Finché è corta è una striscia dritta e ferma; l'onda cresce tra 1 e 1,5
/// lunghezze d'onda di larghezza (`WaveRamp`, richiesta dell'utente, 4.1). La disegna un `CAShapeLayer` e la anima Core Animation, fuori dal thread
/// principale: con una `TimelineView(.animation)` SwiftUI aggiornava la vista a ogni fotogramma
/// finché l'onda era visibile (compiti della Dashboard, lezione in corso dell'Orario).
private struct MovingWave: UIViewRepresentable {
    let color: Color
    let paused: Bool
    /// Per ricolorarla cambiando tema chiaro/scuro.
    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> MovingWaveView { MovingWaveView() }

    func updateUIView(_ view: MovingWaveView, context: Context) {
        view.update(color: UIColor(cgColor: color.resolve(in: context.environment).cgColor), paused: paused)
    }
}

final class MovingWaveView: UIView {
    static let amplitude: CGFloat = 2.75
    static let wavelength: CGFloat = 20
    static let period: Double = 1.6
    /// Fotogrammi chiave per periodo: tra uno e l'altro Core Animation interpola i punti (scarto
    /// sotto il trentesimo di punto rispetto alla sinusoide).
    private static let steps = 24

    override class var layerClass: AnyClass { CAShapeLayer.self }
    private var shape: CAShapeLayer { layer as! CAShapeLayer }
    private var paused = false
    private var builtSize: CGSize?
    /// Se l'ultima costruzione ha messo l'animazione (una striscia dritta non ne ha).
    private var builtAnimated = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        shape.fillColor = nil
        shape.lineWidth = 4
        shape.lineCap = .round
        shape.lineJoin = .round
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func update(color: UIColor, paused: Bool) {
        shape.strokeColor = color.cgColor
        if paused != self.paused {
            self.paused = paused
            builtSize = nil
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if builtSize != bounds.size || (builtAnimated && shape.animation(forKey: "wave") == nil) { rebuild() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Animazioni tolte da UIKit (es. fuori dalla finestra): si rimettono.
        if window != nil, builtAnimated, shape.animation(forKey: "wave") == nil { setNeedsLayout() }
    }

    /// La fase segue l'orologio, come la `TimelineView` di prima: più onde restano allineate.
    private func rebuild() {
        let rect = bounds
        builtSize = rect.size
        shape.removeAnimation(forKey: "wave")
        let amplitude = Self.amplitude * WaveRamp.scale(length: Double(rect.width), wavelength: Double(Self.wavelength))
        let now = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period)
        shape.path = Self.path(in: rect, phase: now / Self.period, amplitude: amplitude)
        builtAnimated = !paused && rect.width > 4 && amplitude > 0
        guard builtAnimated else { return }
        let animation = CAKeyframeAnimation(keyPath: "path")
        animation.values = (0...Self.steps).map {
            Self.path(in: rect, phase: Double($0) / Double(Self.steps), amplitude: amplitude)
        }
        animation.calculationMode = .linear
        animation.duration = Self.period
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.beginTime = shape.convertTime(CACurrentMediaTime(), from: nil) - now
        shape.add(animation, forKey: "wave")
    }

    private static func path(in rect: CGRect, phase: Double, amplitude: CGFloat) -> CGPath {
        WaveShape(phase: phase, amplitude: amplitude, wavelength: wavelength).path(in: rect).cgPath
    }
}

/// Onda orizzontale (avanzamento e separatori degli intervalli).
struct WaveShape: Shape {
    var phase: Double = 0
    var amplitude: CGFloat
    var wavelength: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = rect.midY
        let step: CGFloat = 1
        var x: CGFloat = 0
        let start = rect.minX + 2
        let end = rect.maxX - 2
        guard end > start else { return path }
        x = start
        path.move(to: CGPoint(x: x, y: mid - amplitude * sin((x / wavelength - phase) * 2 * .pi)))
        while x < end {
            x = min(end, x + step)
            path.addLine(to: CGPoint(x: x, y: mid - amplitude * sin((x / wavelength - phase) * 2 * .pi)))
        }
        return path
    }
}

/// Linea ondulata orizzontale (separatori degli intervalli dell'orario).
struct WavyRule: View {
    var color: Color = Theme.onSurfaceVariant.opacity(0.55)

    var body: some View {
        WaveShape(amplitude: 1.8, wavelength: 11)
            .stroke(color, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            .frame(minWidth: 12, maxWidth: .infinity)
            .frame(height: 6)
    }
}

// MARK: - Materie

/// Nome di una materia con il rombo del suo colore.
struct SubjectTag: View {
    let name: String
    let id: Int?
    var font: Font = .m3(15, weight: 600)

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Theme.subjectColor(id))
                .frame(width: 10, height: 10)
                .rotationEffect(.degrees(45))
            Text(name)
                .font(font)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
    }
}

// MARK: - Sezioni comprimibili

/// Contenuto di una sezione comprimibile, con l'espansione di Material 3: il contenitore si
/// allunga e si accorcia con la molla spaziale (dentro `withAnimation`), il contenuto compare in
/// dissolvenza mentre si apre e svanisce in fretta chiudendo; resta ritagliato dal contenitore.
/// Da chiusa il contenuto non viene costruito.
struct CollapsibleContent<Content: View>: View {
    let isExpanded: Bool
    /// Spazio tra intestazione e contenuto: fa parte dell'area che si comprime.
    var spacing: CGFloat = 0
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                content()
                    .padding(.top, spacing)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.expand)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
    }
}

// MARK: - Riquadri

/// Riquadro con un numero (assenze, ritardi, medie…): l'icona sta in una forma. In una griglia
/// collegata (`corners`) solo l'angolo verso l'esterno è ampio, gli altri sono piccoli.
struct StatTile: View {
    let title: String
    let value: String
    var icon: String
    var tint: Color = Theme.accent
    var shape: MaterialShapeName = .cookie4Sided
    /// Riempie l'altezza disponibile.
    var fillsHeight = false
    /// Angolo ampio in una griglia collegata (gli altri piccoli): un angolo, oppure un lato
    /// (`.leading`, `.trailing`) in una riga collegata; `.center` tutti piccoli. Senza, tutti ampi.
    var corners: UnitPoint?
    /// Icona sopra il numero (riquadri stretti, es. tre per riga).
    var vertical = false
    /// Righe del titolo nei riquadri con l'icona sopra.
    var titleLines = 1

    var body: some View {
        if vertical {
            VStack(alignment: .leading, spacing: 10) {
                Shaped(shape: shape, fill: tint.mix(Theme.surfaceContainerHigh, 0.18), size: 40) {
                    Icon(icon, size: 20)
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(value)
                        .font(.numeral(28))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text(title)
                        .font(.m3(13, weight: 550))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(titleLines)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(16)
            // In alto: con un titolo su una riga accanto a uno su due, icone e numeri restano alla stessa altezza.
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
            .background(Theme.card, in: tileShape)
            .contentShape(tileShape)
        } else {
            horizontal
        }
    }

    private var horizontal: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.numeral(30))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                Text(title)
                    .font(.m3(13, weight: 550))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Shaped(shape: shape, fill: tint.mix(Theme.surfaceContainerHigh, 0.18), size: 40) {
                Icon(icon, size: 20)
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.card, in: tileShape)
        .contentShape(tileShape)
    }

    private var tileShape: UnevenRoundedRectangle {
        let wide = Theme.radii.li
        guard let corners else {
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: wide, bottomLeading: wide,
                                                             bottomTrailing: wide, topTrailing: wide), style: .continuous)
        }
        let small = Theme.radii.xs
        func radius(_ corner: UnitPoint, _ side: UnitPoint) -> CGFloat { corners == corner || corners == side ? wide : small }
        return UnevenRoundedRectangle(cornerRadii: .init(
            topLeading: radius(.topLeading, .leading),
            bottomLeading: radius(.bottomLeading, .leading),
            bottomTrailing: radius(.bottomTrailing, .trailing),
            topTrailing: radius(.topTrailing, .trailing)), style: .continuous)
    }
}

/// Icona in un cerchio tinto (voci delle liste, sezioni di Tu), come le liste di M3 Expressive.
struct IconBadge: View {
    let icon: String
    var tint: Color = Theme.accent
    var size: CGFloat = 40

    var body: some View {
        Icon(icon, size: size * 0.58)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16), in: .circle)
    }
}

/// Iniziali in una forma (biscotto, cerchio…), nel colore indicato.
struct Avatar: View {
    let initials: String
    var size: CGFloat = 64
    var shape: MaterialShapeName = .circle
    var tint: Color?
    var rotation: Angle = .zero

    var body: some View {
        Shaped(shape: shape, fill: tint.map { $0.mix(Theme.surfaceContainerHighest, 0.28) } ?? Theme.primaryContainer,
               size: size, rotation: rotation) {
            Text(initials)
                .font(.m3(size * 0.4, weight: 650, rounded: true))
                .foregroundStyle(tint == nil ? Theme.onPrimaryContainer : Theme.ink)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(size * 0.12)
        }
    }
}

// MARK: - BCW+ sull'avatar

extension PlusStore {
    /// Ha acquistato BCW+ (solo la build dell'App Store: in quella GitHub è tutto sbloccato senza acquisto).
    var isSupporter: Bool { BuildVariant.isAppStore && isPurchased }
}

/// Con BCW+ acquistato: un bordo nel colore primario attorno all'avatar, che ne segue la forma
/// (`MaterialShapeOutline`). Con `emblem` attorno al bordo c'è anche l'emblema di BCW+ (`PlusEmblem`: un
/// cerchio in due archi con le scritte "BCW+" e "SBLOCCATO"). In Tu l'aspetto si sceglie in Impostazioni ›
/// Generale › BCW+ (`Preferences.plusAvatarStyle`); sull'iPad in alto a destra c'è sempre solo il bordo.
/// Senza BCW+ l'avatar non cambia.
struct PlusAvatarRing: ViewModifier {
    let shape: MaterialShapeName
    let size: CGFloat
    var rotation: Angle = .zero
    var style: PlusAvatarStyle = .outline
    var enabled = true

    /// Spessore del bordo e spazio dall'avatar (usati anche dall'emblema).
    static func line(for size: CGFloat) -> CGFloat { max(2, (size * 0.022).rounded()) }
    static func gap(for size: CGFloat) -> CGFloat { max(2.5, (size * 0.04).rounded()) }

    func body(content: Content) -> some View {
        if enabled && style != .plain && PlusStore.shared.isSupporter {
            let line = Self.line(for: size)
            let gap = Self.gap(for: size)
            let outer = size + 2 * (gap + line)
            // Il tracciato sta a metà del tratto: a `gap` dall'avatar comincia il bordo.
            let outline = MaterialShapeOutline(shape, distance: gap + line / 2)
            let ring = content
                .frame(width: outer, height: outer)
                .overlay {
                    outline
                        .stroke(Theme.primary, style: StrokeStyle(lineWidth: line, lineJoin: .round))
                        .padding(line / 2)
                        .rotationEffect(rotation)
                }
            if style == .emblem {
                ring
                    .modifier(PlusEmblemDecoration(size: size))
                    .transition(.opacity)
            } else {
                ring.transition(.opacity)
            }
        } else {
            content
        }
    }
}

/// L'emblema (`PlusEmblem`) attorno a una vista con il bordo di BCW+, fermo e senza tocchi. In Tu sta fuori
/// dal pulsante dell'avatar: così premendo sbiadiscono e girano solo l'avatar e il bordo (richiesta
/// dell'utente, 4.1).
struct PlusEmblemDecoration: ViewModifier {
    let size: CGFloat
    var enabled = true

    func body(content: Content) -> some View {
        if enabled && PlusStore.shared.isSupporter {
            let emblem = PlusEmblem(avatarSize: size, line: PlusAvatarRing.line(for: size))
            content
                .frame(width: emblem.diameter, height: emblem.diameter)
                .background { emblem.allowsHitTesting(false) }
        } else {
            content
        }
    }
}

/// L'emblema di BCW+ attorno all'avatar in Tu (disegno dell'utente, 4.1): un cerchio nel colore primario
/// interrotto in alto da "BCW+" e in basso da "SBLOCCATO", scritte che seguono la curva (in alto dritte
/// verso l'esterno, in basso leggibili da sinistra a destra). Le estremità dei due archi sono arrotondate e
/// stanno a `padding` dalle scritte. Le misure sono in proporzione all'avatar (112 punti in Tu).
struct PlusEmblem: View {
    let avatarSize: CGFloat
    /// Spessore del tratto, lo stesso del bordo ondulato.
    let line: CGFloat

    /// Raggio del cerchio (al centro del tratto) e delle scritte (al centro delle maiuscole).
    private var radius: CGFloat { (avatarSize * 0.685).rounded() }
    private var fontSize: CGFloat { (avatarSize * 0.165).rounded() }
    /// "BCW+" un po' più grande di "SBLOCCATO", come nel disegno (richiesta dell'utente): la base delle maiuscole
    /// resta dov'era, il testo cresce verso l'esterno.
    private var topFontSize: CGFloat { (avatarSize * 0.195).rounded() }
    private func ctFont(_ size: CGFloat) -> CTFont { Typography.ctFont(size: size, weight: 850, rond: 100) }
    private var capHeight: CGFloat { CTFontGetCapHeight(ctFont(fontSize)) }
    private var topCapHeight: CGFloat { CTFontGetCapHeight(ctFont(topFontSize)) }
    /// Raggio del centro delle maiuscole di "BCW+": la base sta a `radius - capHeight / 2`, come per "SBLOCCATO".
    private var topRadius: CGFloat { radius - capHeight / 2 + topCapHeight / 2 }
    /// Lato della vista: fino alla cima di "BCW+", più un margine.
    var diameter: CGFloat { (2 * (topRadius + topCapHeight / 2 + 2)).rounded(.up) }

    var body: some View {
        let ink = Theme.ink
        let primary = Theme.primary
        let font = Font(ctFont(fontSize))
        let topFont = Font(ctFont(topFontSize))
        let radius = radius
        let topRadius = topRadius
        let capHeight = capHeight
        let topCapHeight = topCapHeight
        let line = line
        let tracking = fontSize * 0.08
        let topTracking = topFontSize * 0.08
        let padding = max(3, avatarSize * 0.035)
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            // Le lettere una per una, con la larghezza di ciascuna.
            func letters(_ text: String, font: Font, tracking: CGFloat)
                -> (glyphs: [(GraphicsContext.ResolvedText, CGSize, CGFloat)], width: CGFloat) {
                var glyphs: [(GraphicsContext.ResolvedText, CGSize, CGFloat)] = []
                var width: CGFloat = 0
                for (index, character) in text.enumerated() {
                    let resolved = context.resolve(Text(String(character)).font(font).foregroundStyle(ink))
                    let measured = resolved.measure(in: CGSize(width: 200, height: 200))
                    let baseline = resolved.firstBaseline(in: CGSize(width: 200, height: 200))
                    glyphs.append((resolved, measured, baseline))
                    width += measured.width + (index > 0 ? tracking : 0)
                }
                return (glyphs, width)
            }
            /// Scrive il testo lungo il cerchio, centrato in alto (`top`) o in basso; restituisce metà
            /// dell'angolo occupato, in radianti.
            func draw(_ text: String, top: Bool) -> CGFloat {
                let tracking = top ? topTracking : tracking
                let capHeight = top ? topCapHeight : capHeight
                let radius = top ? topRadius : radius
                let (glyphs, width) = letters(text, font: top ? topFont : font, tracking: tracking)
                var offset = -width / 2
                for (resolved, measured, baseline) in glyphs {
                    // Angolo del centro della lettera, da sinistra a destra.
                    let angle = (offset + measured.width / 2) / radius
                    offset += measured.width + tracking
                    let point = top
                        ? CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
                        : CGPoint(x: center.x + radius * sin(angle), y: center.y + radius * cos(angle))
                    var glyph = context
                    glyph.translateBy(x: point.x, y: point.y)
                    glyph.rotate(by: .radians(top ? angle : -angle))
                    // Il centro delle maiuscole sul cerchio.
                    let anchorY = (baseline - capHeight / 2) / max(measured.height, 1)
                    glyph.draw(resolved, at: .zero, anchor: UnitPoint(x: 0.5, y: anchorY))
                }
                return width / 2 / radius
            }
            let topHalf = draw("BCW+", top: true)
            let bottomHalf = draw("SBLOCCATO", top: false)
            // Gli archi: lo spazio delle scritte più il margine e la punta arrotondata del tratto.
            let extra = (padding + line / 2) / radius
            let topGap = topHalf + extra
            let bottomGap = bottomHalf + extra
            let sweep = Double.pi - topGap - bottomGap
            guard sweep > 0 else { return }
            // A destra dall'alto in basso, a sinistra dal basso in alto (angoli da +x in senso orario). Due
            // tracciati: in uno solo il secondo arco veniva unito al primo da una linea dritta.
            for start in [-Double.pi / 2 + topGap, Double.pi / 2 + bottomGap] {
                var arc = Path()
                arc.addRelativeArc(center: center, radius: radius, startAngle: .radians(start), delta: .radians(sweep))
                context.stroke(arc, with: .color(primary), style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement()
        .accessibilityLabel("BCW+ sbloccato")
    }
}

// MARK: - Righe comuni

struct AbsenceRow: View {
    let absence: AbsenceEvent
    /// Mostra il motivo della giustificazione sotto il dettaglio.
    var showsReason = false

    var body: some View {
        HStack(spacing: 14) {
            Shaped(shape: .cookie6Sided, fill: tone.container, size: 40) {
                Text(absence.kind.letter)
                    .font(.numeral(15))
                    .foregroundStyle(tone.onContainer)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(absence.kind.title)
                    .font(.m3(16, weight: 550))
                    .foregroundStyle(Theme.ink)
                Text(absence.detail)
                    .font(.m3(14))
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if showsReason, let reason = absence.justificationReason {
                    Text(reason)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            // Il testo ha la precedenza: se non c'è spazio è la pillola ad abbreviarsi.
            .layoutPriority(1)
            Spacer(minLength: 4)
            if absence.isJustified {
                Icon("checkSealFill")
                    .foregroundStyle(Theme.good)
                    .accessibilityLabel("Giustificata")
            } else if absence.isAwaitingApproval {
                // Giustificata online: manca l'approvazione della scuola.
                Pill(text: "In approvazione", short: "In appr.", color: Theme.fair)
            } else if absence.isRejected {
                Pill(text: "Respinta", short: "Resp.", color: Theme.poor)
            } else {
                Pill(text: "Da giustificare", short: "Da giust.", color: Theme.poor)
            }
        }
    }

    private var tone: Theme.Tone {
        switch absence.kind {
        case .absence: .poor
        case .late, .shortLate: .fair
        case .earlyExit: .neutral
        }
    }
}

struct LessonRow: View {
    let lesson: Lesson

    var body: some View {
        let tint = Theme.subjectColor(lesson.subjectId)
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text("\(lesson.hour)")
                    .font(.numeral(20))
                Text("ORA")
                    .font(.m3(10, weight: 600))
                    .tracking(0.6)
            }
            .foregroundStyle(tint)
            .frame(width: 44, height: 48)
            .background(tint.opacity(0.16), in: .rect(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    SubjectTag(name: lesson.subjectName, id: lesson.subjectId)
                    if lesson.duration > 1 {
                        Text("\(Int(lesson.duration)) ore")
                            .font(.m3(12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
                if !lesson.topic.isEmpty {
                    Text(lesson.topic)
                        .font(.m3(15))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let meta = [lesson.type, lesson.authorName].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Stati

/// Avviso di stato (es. dati non aggiornati), nel contenitore "sufficiente".
struct StatusBanner: View {
    let message: String
    var icon = "wifiOff"
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Icon(icon, size: 20)
                Text(message)
                    .font(.m3(14))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.m3(.filled, size: .xs))
                    .padding(.leading, 32)
            }
        }
        .foregroundStyle(Theme.onFairContainer)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fairContainer, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
    }
}

/// L'avviso dell'ultimo aggiornamento in cima a Dashboard e Voti: senza rete, le sezioni che Classeviva non ha
/// aggiornato, o un accesso con SPID o CIE scaduto, che da qui si rifà.
struct RefreshBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let message = model.refreshMessage {
            StatusBanner(message: message, icon: model.isOffline ? "wifiOff" : "alertTriangle",
                         actionTitle: model.identityExpired ? "Accedi di nuovo" : nil) {
                IdentityLoginPresenter.shared.isPresented = true
            }
        }
    }
}

struct LoadingCard: View {
    var text = "Caricamento…"

    var body: some View {
        HStack(spacing: 14) {
            LoadingIndicator(size: 36)
            Text(text)
                .font(.m3(14))
                .foregroundStyle(Theme.secondaryInk)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .card()
    }
}

/// Indicatore di caricamento dentro righe e pulsanti.
struct InlineProgress: View {
    var tint: Color?
    var size: CGFloat = 22

    var body: some View {
        LoadingIndicator(size: size, color: tint)
    }
}

/// Riga "chiave: valore" per le schede di dettaglio.
struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(Theme.secondaryInk)
            Spacer(minLength: 16)
            Text(value)
                .fontWeight(.medium)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.trailing)
        }
        .font(.m3(14))
    }
}

/// Stato vuoto (al posto di `ContentUnavailableView`): l'icona sta in una forma espressiva.
struct EmptyState<Actions: View>: View {
    let title: String
    let icon: String
    var description: String?
    @ViewBuilder var actions: () -> Actions

    private static var shapes: [MaterialShapeName] {
        [.cookie12Sided, .clover4Leaf, .softBurst, .sunny, .cookie7Sided, .flower, .puffy, .gem]
    }

    var body: some View {
        let hash = title.unicodeScalars.reduce(UInt32(0)) { ($0 &* 31 &+ $1.value) }
        VStack(spacing: 8) {
            Shaped(shape: Self.shapes[Int(hash % UInt32(Self.shapes.count))], fill: Theme.secondaryContainer, size: 88) {
                Icon(icon, size: 40)
                    .foregroundStyle(Theme.onSecondaryContainer)
            }
            .padding(.bottom, 10)
            Text(title)
                .font(.m3(22, weight: 500, rounded: true))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            if let description, !description.isEmpty {
                Text(description)
                    .font(.m3(14))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                actions()
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(_ title: String, icon: String, description: String? = nil) {
        self.title = title
        self.icon = icon
        self.description = description
        self.actions = { EmptyView() }
    }
}

extension EmptyState {
    init(_ title: String, icon: String, description: String? = nil, @ViewBuilder actions: @escaping () -> Actions) {
        self.title = title
        self.icon = icon
        self.description = description
        self.actions = actions
    }
}
