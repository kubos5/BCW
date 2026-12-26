import SwiftUI

/// L'animazione dell'accesso con l'iPhone (4.2, dallo schizzo dell'utente): una copia dell'account (le sue
/// iniziali, che sull'iPhone restano) si stacca dall'iPhone, a sinistra, vola lungo un arco cambiando forma e
/// si posa sull'Apple Watch, a destra, dove diventa il segno di spunta. La usano il dialogo dell'iPhone e, più
/// piccola, l'attesa sull'orologio.
///
/// Un compito (`task`) passa da un momento all'altro e le molle di `Motion` fanno il resto: niente viste
/// ridisegnate a ogni fotogramma. Con il movimento ridotto è un disegno fermo.
struct AccountTransferArt: View {
    enum Mode: Equatable {
        /// In attesa della conferma: il volo si ripete, come un'anteprima.
        case asking
        /// Gli account sono partiti: l'account arriva sull'orologio e cambia forma finché non c'è la risposta.
        case sending
        /// L'orologio li ha ricevuti.
        case delivered
        /// Arriveranno all'apertura di BCW Companion.
        case queued
        /// Niente da inviare: fermo sull'iPhone.
        case idle
    }

    /// Iniziali dell'account (`nil`: un'icona, sull'orologio che non le conosce ancora).
    var initials: String?
    var icon = "person"
    var mode: Mode
    /// Altezza dell'iPhone; il resto è in proporzione.
    var height: CGFloat = 148

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 sull'iPhone, 1 sull'Apple Watch.
    @State private var flight: CGFloat = 0
    @State private var lifted = false
    @State private var visible = true
    @State private var shape: MaterialShapeName = .circle
    @State private var rotation = 0.0
    @State private var outcome: Outcome?
    /// Onda che parte dall'orologio quando l'account si posa.
    @State private var ripple = false

    private enum Outcome { case done, waiting }

    private var isStill: Bool { reduceMotion || ThemeStore.shared.motion == .reduced }
    private var phoneWidth: CGFloat { height / PhoneArt<EmptyView>.aspect }
    private var watchWidth: CGFloat { height / WatchArt<EmptyView>.aspect }
    private var badge: CGFloat { height * 0.27 }

    var body: some View {
        GeometryReader { proxy in
            // I due dispositivi verso il centro, con la freccia in mezzo: su una scheda larga non si allontanano
            // più di così.
            let gap = min(max(proxy.size.width - phoneWidth - watchWidth - watchWidth * 0.06, 0), height * 1.05)
            let side = (proxy.size.width - phoneWidth - watchWidth - gap) / 2
            let start = CGPoint(x: side + phoneWidth / 2, y: proxy.size.height / 2)
            let end = CGPoint(x: side + phoneWidth + gap + watchWidth / 2, y: proxy.size.height / 2)
            ZStack {
                PhoneArt(width: phoneWidth) { account.frame(width: badge, height: badge) }
                    .position(start)
                WatchArt(width: watchWidth, band: DeviceArt.role("primary-container")) { slot(filled: flight > 0.5 && visible) }
                    .position(end)
                TransferArrow(progress: flight)
                    .frame(width: max(gap - height * 0.2, 0), height: height * 0.12)
                    .position(x: side + phoneWidth + gap / 2, y: proxy.size.height / 2)
                Circle()
                    .stroke(DeviceTone.good.fill, lineWidth: ripple ? 0.5 : height * 0.03)
                    .frame(width: badge, height: badge)
                    .scaleEffect(ripple ? 2.1 : 1)
                    .opacity(ripple ? 0 : (outcome == .done ? 0.9 : 0))
                    .position(end)
                flyer
                    .modifier(FlightEffect(progress: flight, start: start, end: end, lift: height * 0.62))
            }
        }
        .frame(height: height)
        .task(id: mode) { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// L'account che resta sull'iPhone: quello che vola parte da qui sopra, identico.
    private var account: some View {
        ZStack {
            Circle().fill(DeviceTone.accent.fill)
            initialsLabel
        }
    }

    private var initialsLabel: some View {
        Group {
            if let initials {
                Text(initials)
                    .font(.m3(badge * 0.42, weight: 700, rounded: true))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(badge * 0.1)
            } else {
                Icon(icon, size: badge * 0.62)
            }
        }
        .foregroundStyle(DeviceTone.accent.ink)
    }

    /// Il posto dell'account sull'orologio, finché non arriva: un cerchio tratteggiato.
    private func slot(filled: Bool) -> some View {
        Circle()
            .strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: max(1, height * 0.011), lineCap: .round,
                                                                 dash: [height * 0.028, height * 0.03]))
            .frame(width: badge, height: badge)
            .opacity(filled ? 0 : 1)
            .animation(Motion.effects, value: filled)
    }

    private var flyer: some View {
        ZStack {
            MorphShape(shape)
                .fill(outcome.map { $0 == .done ? DeviceTone.good.fill : DeviceTone.fair.fill } ?? DeviceTone.accent.fill)
                .rotationEffect(.degrees(rotation))
            if let outcome {
                Icon(outcome == .done ? "check" : "schedule", size: badge * 0.62)
                    .foregroundStyle(outcome == .done ? DeviceTone.good.ink : DeviceTone.fair.ink)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                initialsLabel
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: badge, height: badge)
        .scaleEffect(lifted ? 1.24 : (visible ? 1 : 0.4))
        .opacity(visible ? 1 : 0)
        .shadow(color: .black.opacity(lifted ? 0.28 : 0), radius: height * 0.04, y: height * 0.03)
    }

    // MARK: Momenti

    private func play() async {
        if isStill {
            place(at: mode == .asking || mode == .idle ? 0 : 1,
                  outcome: mode == .delivered ? .done : mode == .queued ? .waiting : nil)
            return
        }
        switch mode {
        case .idle:
            place(at: 0, outcome: nil)
        case .asking:
            place(at: 0, outcome: nil)
            while await pause(0.75) {
                guard await fly(), await pause(0.12) else { return }
                land(.done)
                guard await pause(1.5) else { return }
                withAnimation(Motion.effects) { visible = false }
                guard await pause(0.3) else { return }
                place(at: 0, outcome: nil)
            }
        case .sending:
            // A metà di un giro dell'anteprima: si riparte dall'iPhone solo se l'account era già arrivato.
            if outcome != nil || !visible || flight > 0.5 {
                withAnimation(Motion.effects) { visible = false }
                guard await pause(0.2) else { return }
                place(at: 0, outcome: nil)
            }
            guard await fly() else { return }
            // Finché l'orologio non risponde la forma cambia, come l'indicatore di caricamento di Material.
            let shapes: [MaterialShapeName] = [.softBurst, .cookie9Sided, .pentagon, .sunny, .cookie4Sided, .clover4Leaf]
            var index = 0
            while await pause(0.6) {
                withAnimation(Motion.spatialSlow) {
                    shape = shapes[index % shapes.count]
                    rotation += 90
                }
                index += 1
            }
        case .delivered, .queued:
            if flight < 0.5 || !visible {
                place(at: 0, outcome: nil)
                guard await fly() else { return }
            }
            withAnimation(Motion.spatial) { lifted = false }
            land(mode == .delivered ? .done : .waiting)
        }
    }

    /// Mette l'account in un punto senza animazioni.
    private func place(at flight: CGFloat, outcome: Outcome?) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self.flight = flight
            self.outcome = outcome
            visible = true
            lifted = false
            shape = .circle
            rotation = 0
            ripple = false
        }
    }

    /// Dal telefono all'orologio. `false` se l'animazione è stata interrotta.
    private func fly() async -> Bool {
        withAnimation(Motion.spatial) {
            lifted = true
            shape = .cookie9Sided
        }
        guard await pause(0.28) else { return false }
        withAnimation(Motion.spatialSlow.speed(0.42)) {
            flight = 1
            rotation = 180
        }
        guard await pause(0.3) else { return false }
        withAnimation(Motion.spatialSlow) { shape = .clover4Leaf }
        guard await pause(0.36) else { return false }
        withAnimation(Motion.spatial) {
            lifted = false
            shape = .circle
        }
        return await pause(0.24)
    }

    private func land(_ outcome: Outcome) {
        withAnimation(Motion.spatialFast) {
            self.outcome = outcome
            shape = outcome == .done ? .circle : .cookie9Sided
        }
        guard outcome == .done else { return }
        ripple = false
        withAnimation(Motion.spatialSlow.speed(0.5)) { ripple = true }
    }

    /// Aspetta; `false` se nel frattempo il momento è cambiato o la vista è sparita.
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    private var accessibilityText: String {
        switch mode {
        case .asking, .idle: "Dall'iPhone all'Apple Watch"
        case .sending: "Invio all'Apple Watch"
        case .delivered: "Account arrivato sull'Apple Watch"
        case .queued: "In attesa dell'Apple Watch"
        }
    }
}

/// Lungo un arco tra i due schermi (curva di Bézier con il punto di controllo sopra la freccia).
private struct FlightEffect: ViewModifier, Animatable {
    var progress: CGFloat
    var start: CGPoint
    var end: CGPoint
    let lift: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let t = progress
        let control = CGPoint(x: (start.x + end.x) / 2, y: start.y - lift)
        let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
        content.position(x: a * start.x + b * control.x + c * end.x,
                         y: a * start.y + b * control.y + c * end.y)
    }
}

/// La freccia tra i due dispositivi, come una barra di avanzamento di M3 Expressive: la parte già percorsa è
/// ondulata e nel colore primario, quella che manca dritta e staccata.
private struct TransferArrow: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let line = max(2, proxy.size.height * 0.2)
            let style = StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)
            ZStack {
                ArrowShape(progress: progress, remaining: true, gap: line * 2.4).stroke(Theme.outlineVariant, style: style)
                ArrowShape(progress: progress).stroke(Theme.primary, style: style)
                    .opacity(progress > 0.02 ? 1 : 0)
            }
            .padding(line / 2)
        }
    }
}

private struct ArrowShape: Shape {
    var progress: CGFloat
    /// La parte che manca, dritta, a partire da `gap` dopo quella percorsa.
    var remaining = false
    var gap: CGFloat = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0 else { return path }
        let t = min(max(progress, 0), 1)
        let head = rect.height * 0.5
        let length = rect.width * t
        // La punta percorsa cresce alla fine, sopra quella chiara.
        let tip: CGFloat
        if remaining {
            let start = t > 0.02 ? length + gap : 0
            guard t < 0.999 else { return path }
            if start < rect.width {
                path.move(to: CGPoint(x: rect.minX + start, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
            tip = 1
        } else {
            let wavelength = rect.height * 1.9
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            var x: CGFloat = 0
            while x < length {
                x = min(x + 1, length)
                // L'onda si spegne verso la punta, dove la freccia è dritta.
                let fade = min(1, max(0, (rect.width - x) / (wavelength * 0.8))) * min(1, x / (wavelength * 0.4))
                path.addLine(to: CGPoint(x: rect.minX + x, y: rect.midY - sin(x / wavelength * 2 * .pi) * rect.height * 0.22 * fade))
            }
            tip = min(1, max(0, (t - 0.85) / 0.15))
        }
        if tip > 0 {
            path.move(to: CGPoint(x: rect.maxX - head * tip, y: rect.midY - head * tip))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - head * tip, y: rect.midY + head * tip))
        }
        return path
    }
}
