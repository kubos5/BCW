import SwiftUI

/// Le funzioni dell'account BCW che girano attorno alla nuvola nell'introduzione (richiesta dell'utente,
/// 4.1, dallo schema con le orbite concentriche): tre sull'orbita interna e tre su quella esterna, che
/// girano in versi opposti. Toccandone una (o i puntini sotto la spiegazione) la spiegazione cambia;
/// finché non si tocca nulla le funzioni si alternano da sole.
enum BCWFeature: Int, CaseIterable, Identifiable {
    case accounts, timetable, appearance, homework, devices, security

    var id: Int { rawValue }

    var icon: String {
        switch self {
        case .accounts: "users"
        case .timetable: "timetable"
        case .appearance: "palette"
        case .homework: "doneAll"
        case .devices: "globe"
        case .security: "lock"
        }
    }

    var title: String {
        switch self {
        case .accounts: "Tutti i tuoi account insieme"
        case .timetable: "L'orario ti segue"
        case .appearance: "Impostazioni e aspetto"
        case .homework: "Compiti fatti"
        case .devices: "Su ogni dispositivo"
        case .security: "Credenziali cifrate"
        }
    }

    var detail: String {
        switch self {
        case .accounts: "Abbina più account Classeviva e passa dall'uno all'altro con un solo accesso."
        case .timetable: "Eventi, note, colori e file dell'orario sono uguali ovunque, e al sicuro se cambi telefono."
        case .appearance: "Colori, tema e preferenze si sincronizzano. Scegli tu cosa tenere solo su questo dispositivo."
        case .homework: "Quello che segni come fatto resta fatto anche sugli altri dispositivi."
        case .devices: "Entra con lo stesso account da iPhone, iPad e dalla versione web di BCW."
        case .security: "Le password di Classeviva sono salvate cifrate sul server di BCW."
        }
    }

    /// La forma di M3 Expressive attorno all'icona.
    var shape: MaterialShapeName {
        switch self {
        case .accounts: .cookie6Sided
        case .timetable: .clover4Leaf
        case .appearance: .flower
        case .homework: .pentagon
        case .devices: .gem
        case .security: .cookie9Sided
        }
    }

    /// Orbita interna (le prime tre) o esterna, e posizione di partenza (gradi dall'alto, in senso orario):
    /// quelle esterne a metà tra quelle interne.
    var isInner: Bool { rawValue < 3 }
    var angle: Double { isInner ? Double(rawValue) * 120 : 60 + Double(rawValue - 3) * 120 }

    var next: BCWFeature { BCWFeature(rawValue: (rawValue + 1) % Self.allCases.count) ?? .accounts }
    var previous: BCWFeature {
        BCWFeature(rawValue: (rawValue + Self.allCases.count - 1) % Self.allCases.count) ?? .accounts
    }
}

/// Stato dell'orbita, condiviso tra la forma in cima (dove gira l'orbita) e il passaggio (dove c'è la
/// spiegazione): sono in due rami diversi dell'introduzione.
@Observable
final class BCWOrbitModel {
    /// Ogni quanto le funzioni si alternano da sole (secondi): la pillola dei puntini si riempie in questo tempo.
    static let interval: Double = 4.5

    var selected: BCWFeature = .accounts
    /// Verso dell'ultimo cambio: la spiegazione scorre come un carosello (avanti = la nuova entra da destra).
    private(set) var forward = true
    /// L'utente ha scelto una funzione (icona, puntini, tocco o scorrimento sulla card): le funzioni non si
    /// alternano più da sole finché non tocca la nuvola (`resume`).
    var userPicked = false
    /// Niente orbita (modulo per creare l'account o accedere aperto, account già aperto): al suo posto torna
    /// la forma di sempre.
    var hidden = false

    /// Mostra una funzione. `forward` di serie dall'ordine delle funzioni; `byUser` ferma l'alternanza.
    /// `alongside` cambia altro nella stessa animazione (lo spostamento del dito sulla card).
    func show(_ feature: BCWFeature, forward: Bool? = nil, byUser: Bool = true, alongside: (() -> Void)? = nil) {
        if byUser {
            Haptics.selection()
            userPicked = true
        }
        guard feature != selected else {
            withAnimation(Motion.spatial) { alongside?() }
            return
        }
        let forward = forward ?? (feature.rawValue > selected.rawValue)
        let change = {
            withAnimation(Motion.spatial) {
                self.selected = feature
                alongside?()
            }
        }
        if self.forward == forward {
            change()
        } else {
            // Il verso va fissato un giro prima: la spiegazione che esce prende la transizione dal suo
            // ultimo aggiornamento (come il cambio di giorno, `DaySwipe`).
            self.forward = forward
            DispatchQueue.main.async(execute: change)
        }
    }

    /// Toccando la nuvola le funzioni riprendono ad alternarsi da sole (richiesta dell'utente, 4.1).
    func resume() {
        guard userPicked else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { userPicked = false }
    }

    /// Le funzioni possono alternarsi da sole (non con il movimento ridotto).
    static func autoAdvanceAllowed(reduceMotion: Bool) -> Bool {
        !reduceMotion && ThemeStore.shared.motion != .reduced
    }
}

/// Le orbite con le funzioni (la nuvola al centro la disegna `OnboardingHero`, così si trasforma dalla forma
/// del passaggio prima). Le icone partono dal centro e si sistemano sulle orbite; poi girano piano.
struct BCWOrbit: View {
    let diameter: CGFloat
    @Environment(BCWOrbitModel.self) private var orbit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var spinning = false
    /// Quando sono partite le rotazioni: con le animazioni di SwiftUI la posizione toccabile resta quella di
    /// partenza, quindi il tocco cerca la funzione più vicina dove si trova davvero in quell'istante.
    @State private var spinStart = UnobservedValue<Date?>(nil)

    /// Giro completo delle due orbite (secondi), in versi opposti.
    private static let innerPeriod: Double = 54
    private static let outerPeriod: Double = 80

    private var chip: CGFloat { (diameter * 0.15).rounded() }
    private var innerRadius: CGFloat { diameter * 0.285 }
    private var outerRadius: CGFloat { diameter * 0.5 - chip * 0.58 }

    var body: some View {
        // L'orbita della funzione scelta sta sopra l'altra: dove due icone si sovrappongono, quella scelta
        // resta davanti anche se è nell'orbita interna (4.1.2, come Android; prima l'esterna copriva sempre
        // l'interna).
        ZStack {
            ring(inner: true)
                .zIndex(orbit.selected.isInner ? 1 : 0)
            ring(inner: false)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(.circle)
        .gesture(SpatialTapGesture().onEnded { value in tap(at: value.location) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Funzioni dell'account BCW")
        .accessibilityChildren {
            ForEach(BCWFeature.allCases) { feature in
                Button(feature.title) { orbit.show(feature) }
                    .accessibilityAddTraits(orbit.selected == feature ? .isSelected : [])
            }
            if orbit.userPicked, BCWOrbitModel.autoAdvanceAllowed(reduceMotion: reduceMotion) {
                Button("Riprendi lo scorrimento automatico") { orbit.resume() }
            }
        }
        .onAppear {
            withAnimation(Motion.spatialSlow) { appeared = true }
            guard !reduceMotion, ThemeStore.shared.motion != .reduced else { return }
            spinStart.value = Date()
            spinning = true
        }
    }

    /// Un'orbita: il cerchio (ondulato quello esterno) e le sue tre funzioni, che girano insieme; le icone
    /// girano al contrario e restano dritte.
    private func ring(inner: Bool) -> some View {
        let radius = inner ? innerRadius : outerRadius
        let turn: Double = spinning ? (inner ? 360 : -360) : 0
        let period = inner ? Self.innerPeriod : Self.outerPeriod
        return ZStack {
            Group {
                if inner {
                    Circle()
                        .stroke(Theme.outlineVariant, lineWidth: 1.5)
                } else {
                    WavyCircle(waves: 18, amplitude: max(1.5, diameter * 0.008))
                        .stroke(Theme.outlineVariant, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
            .frame(width: radius * 2, height: radius * 2)
            .scaleEffect(appeared ? 1 : 0.4)
            .opacity(appeared ? 1 : 0)

            ForEach(BCWFeature.allCases.filter { $0.isInner == inner }) { feature in
                let angle = feature.angle * .pi / 180
                let distance = appeared ? radius : 0
                FeatureChip(feature: feature, size: chip, selected: orbit.selected == feature, inner: inner)
                    // L'animazione senza fine vale solo per le rotazioni (anche quella dell'orbita, sotto):
                    // comparsa, scelta e misure seguono le loro molle.
                    .animation(.linear(duration: period).repeatForever(autoreverses: false)) {
                        $0.rotationEffect(.degrees(-turn))
                    }
                    .scaleEffect(appeared ? 1 : 0.3)
                    .opacity(appeared ? 1 : 0)
                    .offset(x: distance * sin(angle), y: -distance * cos(angle))
                    .animation(Motion.spatialSlow.delay(0.08 + Double(feature.rawValue) * 0.05), value: appeared)
            }
        }
        .animation(.linear(duration: period).repeatForever(autoreverses: false)) {
            $0.rotationEffect(.degrees(turn))
        }
    }

    /// La funzione più vicina al tocco, dove si trova ora (le orbite girano da `spinStart`). La nuvola al
    /// centro (larga il 30% dell'orbita) fa riprendere l'alternanza.
    private func tap(at location: CGPoint) {
        let point = CGPoint(x: location.x - diameter / 2, y: location.y - diameter / 2)
        if hypot(point.x, point.y) < diameter * 0.17 {
            if BCWOrbitModel.autoAdvanceAllowed(reduceMotion: reduceMotion) { orbit.resume() }
            return
        }
        let elapsed = spinStart.value.map { Date().timeIntervalSince($0) } ?? 0
        var best: (feature: BCWFeature, distance: CGFloat)?
        for feature in BCWFeature.allCases {
            let inner = feature.isInner
            let turn = spinStart.value == nil ? 0
                : (inner ? 1 : -1) * 360 * elapsed / (inner ? Self.innerPeriod : Self.outerPeriod)
            let angle = (feature.angle + turn) * .pi / 180
            let radius = inner ? innerRadius : outerRadius
            let position = CGPoint(x: radius * sin(angle), y: -radius * cos(angle))
            let distance = hypot(point.x - position.x, point.y - position.y)
            if distance < (best?.distance ?? .infinity) { best = (feature, distance) }
        }
        guard let best, best.distance < chip * 1.1 else { return }
        orbit.show(best.feature)
    }
}

/// Una funzione sull'orbita: l'icona in una forma, piena nel primario quando è quella spiegata.
private struct FeatureChip: View {
    let feature: BCWFeature
    let size: CGFloat
    let selected: Bool
    let inner: Bool

    var body: some View {
        ZStack {
            if selected {
                MaterialShapeOutline(feature.shape, distance: 4)
                    .stroke(Theme.primary.opacity(0.4), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .frame(width: size + 8, height: size + 8)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            MaterialShape(feature.shape)
                .fill(selected ? Theme.primary : (inner ? Theme.secondaryContainer : Theme.tertiaryContainer))
                .frame(width: size, height: size)
            Icon(feature.icon, size: size * 0.46)
                .foregroundStyle(selected ? Theme.onPrimary : (inner ? Theme.onSecondaryContainer : Theme.onTertiaryContainer))
        }
        .scaleEffect(selected ? 1.18 : 1)
        .animation(Motion.spatial, value: selected)
    }
}

/// Un cerchio con onde lungo il bordo (l'orbita esterna), come le linee ondulate di M3 Expressive.
struct WavyCircle: Shape {
    var waves: Int
    var amplitude: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - amplitude
        let steps = max(90, waves * 16)
        for step in 0...steps {
            let t = Double(step) / Double(steps) * 2 * .pi
            let r = radius + amplitude * CGFloat(sin(t * Double(waves)))
            let point = CGPoint(x: center.x + r * CGFloat(cos(t)), y: center.y + r * CGFloat(sin(t)))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// La spiegazione della funzione scelta, sotto il titolo del passaggio: l'icona nella sua forma, titolo e
/// testo. È alta quanto la spiegazione più lunga, così cambiando funzione nulla si sposta. Funziona come un
/// carosello (richiesta dell'utente, 4.1): si scorre di lato tra le funzioni, un tocco passa alla
/// successiva e la spiegazione scorre nel verso del cambio.
struct BCWFeatureCard: View {
    /// Le funzioni si alternano da sole: la pillola dei puntini si riempie nel tempo che resta.
    var autoAdvance = false
    @Environment(BCWOrbitModel.self) private var orbit
    /// Spostamento del dito sulla card: la spiegazione lo segue e, lasciata, esce da lì.
    @State private var drag: CGFloat = 0
    /// Il dito si muove di lato (gli scorrimenti in verticale restano alla pagina).
    @State private var swiping = false

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                ForEach(BCWFeature.allCases) { feature in
                    content(feature).hidden()
                }
                // Lo spostamento sta dentro l'`id`: la spiegazione che esce resta dove l'ha lasciata il dito.
                content(orbit.selected)
                    .offset(x: drag)
                    .id(orbit.selected)
                    .transition(.sharedAxisX(forward: orbit.forward, distance: 56))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surfaceContainerLow, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
            .clipShape(.rect(cornerRadius: Theme.radii.xl, style: .continuous))
            .contentShape(.rect(cornerRadius: Theme.radii.xl))
            // Toccando la card si passa alla funzione dopo.
            .onTapGesture { orbit.show(orbit.selected.next, forward: true) }
            .simultaneousGesture(swipe)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Tocca per la funzione successiva")
            .accessibilityAddTraits(.isButton)
            .accessibilityScrollAction { edge in
                switch edge {
                case .leading: orbit.show(orbit.selected.previous, forward: false)
                case .trailing: orbit.show(orbit.selected.next, forward: true)
                default: break
                }
            }

            HStack(spacing: 12) {
                // Sempre lo stesso, anche dopo aver toccato un'icona (richiesta dell'utente, 4.1).
                Text("Tocca le icone per saperne di più")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                FeatureDots(autoAdvance: autoAdvance)
            }
            .padding(.horizontal, 4)
        }
    }

    /// Scorrendo di lato: verso sinistra la funzione dopo, verso destra quella prima (in giro).
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if !swiping {
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.2 else { return }
                    swiping = true
                }
                drag = value.translation.width
            }
            .onEnded { value in
                guard swiping else { return }
                swiping = false
                let distance = value.translation.width
                let predicted = value.predictedEndTranslation.width
                let direction = abs(distance) > 56 ? distance : (abs(predicted) > 140 ? predicted : 0)
                guard direction != 0 else {
                    withAnimation(Motion.spatial) { drag = 0 }
                    return
                }
                let forward = direction < 0
                orbit.show(forward ? orbit.selected.next : orbit.selected.previous, forward: forward) { drag = 0 }
            }
    }

    private func content(_ feature: BCWFeature) -> some View {
        LeadingColumnLayout(spacing: 14) {
            Shaped(shape: feature.shape, fill: Theme.primaryContainer, size: 44) {
                Icon(feature.icon, size: 22)
                    .foregroundStyle(Theme.onPrimaryContainer)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.m3(16, weight: 600))
                    .foregroundStyle(Theme.ink)
                Text(feature.detail)
                    .font(.m3(14))
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }
}

/// Quale funzione è spiegata, tra tutte: la scelta è una pillola, che mentre le funzioni si alternano da
/// sole si riempie nel tempo che resta (richiesta dell'utente, 4.1). Si toccano anche i puntini.
private struct FeatureDots: View {
    let autoAdvance: Bool
    @Environment(BCWOrbitModel.self) private var orbit

    private static let dot: CGFloat = 6
    private static let pill: CGFloat = 24

    var body: some View {
        TimedFill(autoAdvance: autoAdvance, key: orbit.selected) { fill in
            HStack(spacing: 6) {
                ForEach(BCWFeature.allCases) { feature in
                    let selected = orbit.selected == feature
                    Capsule()
                        .fill(Theme.outlineVariant)
                        .overlay(alignment: .leading) {
                            if selected {
                                Capsule()
                                    .fill(Theme.primary)
                                    .frame(width: Self.dot + (Self.pill - Self.dot) * fill)
                            }
                        }
                        .frame(width: selected ? Self.pill : Self.dot, height: Self.dot)
                        .frame(height: 24)
                        .contentShape(.rect)
                        .onTapGesture { orbit.show(feature) }
                }
            }
            .animation(Motion.spatial, value: orbit.selected)
        }
        .accessibilityHidden(true)
    }
}

/// Riempimento a tempo della funzione spiegata (da 0 a 1): riparte da vuoto a ogni cambio (`key`) e si
/// riempie in `BCWOrbitModel.interval`, a tempo (non una molla: segna il tempo che manca al cambio). Con
/// l'alternanza ferma è pieno.
private struct TimedFill<Content: View>: View {
    let autoAdvance: Bool
    let key: BCWFeature
    let content: (CGFloat) -> Content
    @State private var fill: CGFloat
    /// Ultimo riempimento avviato: uno vecchio, in arrivo al giro dopo, non riparte.
    @State private var run = UnobservedValue(0)

    init(autoAdvance: Bool, key: BCWFeature, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.autoAdvance = autoAdvance
        self.key = key
        self.content = content
        // Comparendo mentre si alternano parte vuoto: pieno, per un fotogramma si vedrebbe tutto.
        _fill = State(initialValue: autoAdvance ? 0 : 1)
    }

    var body: some View {
        content(fill)
            .onAppear(perform: restart)
            .onChange(of: key) { restart() }
            .onChange(of: autoAdvance) { restart() }
    }

    private func restart() {
        run.value += 1
        guard autoAdvance else {
            withAnimation(Motion.spatial) { fill = 1 }
            return
        }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { fill = 0 }
        let current = run.value
        // Al giro dopo, altrimenti si unirebbe allo svuotamento senza animazione.
        DispatchQueue.main.async {
            guard run.value == current else { return }
            withAnimation(.linear(duration: BCWOrbitModel.interval)) { fill = 1 }
        }
    }
}

/// Sull'iPad largo, al posto della card con una funzione alla volta (richiesta dell'utente, 4.1: la colonna
/// a destra restava vuota): tutte le funzioni una sotto l'altra in una lista segmentata. Quella spiegata
/// nell'orbita è evidenziata e, mentre si alternano da sole, attorno alla sua forma si disegna un contorno
/// nel tempo che resta (con l'alternanza ferma è intero). Toccando una voce la si sceglie e l'alternanza si
/// ferma, come toccando le icone; la nuvola la fa ripartire.
struct BCWFeatureList: View {
    var autoAdvance = false
    @Environment(BCWOrbitModel.self) private var orbit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let shape: CGFloat = 44
    /// Distanza del contorno dalla forma.
    private static let contourGap: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 2) {
                ForEach(BCWFeature.allCases) { feature in
                    row(feature)
                }
            }
            // Sempre lo stesso, anche dopo aver toccato una funzione (richiesta dell'utente, 4.1).
            if BCWOrbitModel.autoAdvanceAllowed(reduceMotion: reduceMotion) {
                Text("Tocca una funzione per fermarti lì")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func row(_ feature: BCWFeature) -> some View {
        let selected = orbit.selected == feature
        let large = Theme.radii.li, small = Theme.radii.xs
        let first = feature == BCWFeature.allCases.first, last = feature == BCWFeature.allCases.last
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? large : small,
                                           bottomLeadingRadius: last ? large : small,
                                           bottomTrailingRadius: last ? large : small,
                                           topTrailingRadius: first ? large : small,
                                           style: .continuous)
        return Button {
            orbit.show(feature)
        } label: {
            LeadingColumnLayout(spacing: 14) {
                // Scelta: piena nel primario, come la sua icona nell'orbita, con il contorno del tempo.
                Shaped(shape: feature.shape, fill: selected ? Theme.primary : Theme.surfaceContainerHighest, size: Self.shape) {
                    Icon(feature.icon, size: 22)
                        .foregroundStyle(selected ? Theme.onPrimary : Theme.onSurfaceVariant)
                }
                .overlay {
                    if selected {
                        TimedFill(autoAdvance: autoAdvance, key: feature) { fill in
                            MaterialShapeContour(name: feature.shape, distance: Self.contourGap)
                                .trim(from: 0, to: fill)
                                .stroke(Theme.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        }
                        .frame(width: Self.shape + 2 * Self.contourGap, height: Self.shape + 2 * Self.contourGap)
                        .transition(.opacity)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(feature.title)
                        .font(.m3(16, weight: 600))
                        .foregroundStyle(selected ? Theme.onSecondaryContainer : Theme.ink)
                    Text(feature.detail)
                        .font(.m3(14))
                        .foregroundStyle(selected ? Theme.onSecondaryContainer.opacity(0.8) : Theme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Theme.secondaryContainer : Theme.surfaceContainerLow, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Contorno di una forma di Material 3 a `distance` punti (la forma gonfiata, come `MaterialShapeOutline`)
/// come un solo tracciato, in senso orario dal punto più in alto: con `trim` si disegna a poco a poco.
/// `MaterialShapeOutline` è un'unione: il suo tracciato ha punto di partenza, verso e pezzi che capitano (preso
/// così, il contorno partiva con un ricciolo e aveva tratti staccati). Qui il bordo si cerca lungo raggi dal
/// centro a passi uguali, quindi i punti sono in ordine; le forme sono tutte stellate rispetto al centro.
private struct MaterialShapeContour: Shape {
    let name: MaterialShapeName
    let distance: CGFloat

    private static let count = 240
    private static var cache: [String: [CGPoint]] = [:]

    func path(in rect: CGRect) -> Path {
        // `trim` animato chiede il tracciato a ogni fotogramma: i punti si calcolano una volta per misura.
        let key = "\(name)-\(distance)-\(rect.width)x\(rect.height)"
        let points: [CGPoint]
        if let cached = Self.cache[key] {
            points = cached
        } else {
            let local = CGRect(origin: .zero, size: rect.size)
            points = Self.sample(MaterialShapeOutline(name, distance: distance).path(in: local), in: local)
            Self.cache[key] = points
        }
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// Il bordo più esterno lungo `count` raggi, dal raggio verso l'alto in senso orario sullo schermo.
    private static func sample(_ region: Path, in rect: CGRect) -> [CGPoint] {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let reach = hypot(rect.width, rect.height) / 2 + 1
        var points: [CGPoint] = []
        points.reserveCapacity(count)
        for index in 0..<count {
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi
            let direction = CGVector(dx: sin(angle), dy: -cos(angle))
            func point(_ t: CGFloat) -> CGPoint {
                CGPoint(x: center.x + direction.dx * t, y: center.y + direction.dy * t)
            }
            // Dall'esterno verso il centro fino al primo punto dentro, poi per bisezione.
            var outside = reach, within = reach - 1
            while within > 0, !region.contains(point(within)) {
                outside = within
                within -= 1
            }
            for _ in 0..<10 {
                let middle = (within + outside) / 2
                if region.contains(point(middle)) { within = middle } else { outside = middle }
            }
            points.append(point((within + outside) / 2))
        }
        return points
    }
}
