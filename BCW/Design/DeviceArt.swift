import SwiftUI

// Disegni di Apple Watch e iPhone in stile Material 3 Expressive (4.2, dagli schizzi dell'utente): in cima a
// Impostazioni › Companion, nel dialogo "Accedere su Apple Watch?" e nell'attesa di "Accedi con l'iPhone"
// sull'orologio. Comuni ai due target: solo nomi di `Theme` che ci sono da tutte e due le parti.

/// Colori dei due dispositivi: sempre quelli del tema scuro, come i loro schermi, anche in tema chiaro.
enum DeviceArt {
    static func role(_ name: String) -> Color { Color(hex: ThemeStore.shared.values.dark.color(name)) }

    static var body: Color { role("outline-variant") }
    static var edge: Color { role("outline") }

    /// Lo sfondo degli schermi: dal nero al colore del tema, come le pagine di BCW Companion.
    static func screen(_ accent: Color? = nil) -> LinearGradient {
        LinearGradient(stops: [
            .init(color: .black, location: 0.1),
            .init(color: (accent ?? role("primary-container")).opacity(accent == nil ? 0.75 : 0.5), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Apple Watch

/// Apple Watch visto di fronte, largo `width` (cassa, senza corona) e alto `width * WatchArt.aspect` con i due
/// pezzi di cinturino. `ghost`: nessun orologio, solo la sagoma tratteggiata.
struct WatchArt<Screen: View>: View {
    let width: CGFloat
    var ghost = false
    /// Colore della sfumatura dello schermo (`nil`: il contenitore primario del tema).
    var accent: Color?
    /// Colore del cinturino.
    var band: Color?
    @ViewBuilder var screen: () -> Screen

    static var aspect: CGFloat { 1.18 + 2 * bandHeight }
    private static var bandHeight: CGFloat { 0.32 }

    var body: some View {
        let height = width * 1.18
        let radius = width * 0.31
        let bezel = width * 0.07
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            strap
            if ghost {
                shape
                    .strokeBorder(Theme.outline, style: StrokeStyle(lineWidth: width * 0.035, lineCap: .round,
                                                                    dash: [width * 0.085, width * 0.085]))
                    .background(Theme.surfaceContainerHigh, in: shape)
                    .frame(width: width, height: height)
            } else {
                buttons(height: height)
                ZStack {
                    shape.fill(DeviceArt.body)
                    shape.strokeBorder(DeviceArt.edge.opacity(0.7), lineWidth: max(0.8, width * 0.014))
                    let inner = RoundedRectangle(cornerRadius: radius - bezel, style: .continuous)
                    inner.fill(.black)
                        .overlay(inner.fill(DeviceArt.screen(accent)))
                        .padding(bezel)
                }
                .frame(width: width, height: height)
            }
            screen()
                .environment(\.colorScheme, ghost ? colorScheme : .dark)
                .frame(width: width - 2 * bezel, height: height - 2 * bezel)
        }
        .frame(width: width, height: width * Self.aspect)
        .accessibilityHidden(true)
    }

    @Environment(\.colorScheme) private var colorScheme

    /// Due pezzi di cinturino, un po' più stretti lontano dalla cassa.
    private var strap: some View {
        let part = width * (Self.bandHeight + 0.2)
        let color = band ?? Theme.outlineVariant
        return VStack(spacing: 0) {
            StrapShape().fill(color.gradient)
                .frame(width: width * 0.76, height: part)
            Spacer(minLength: 0)
            StrapShape().fill(color.gradient)
                .frame(width: width * 0.76, height: part)
                .scaleEffect(y: -1)
        }
        .opacity(ghost ? 0.45 : 1)
    }

    /// Corona digitale e tasto laterale.
    private func buttons(height: CGFloat) -> some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(DeviceArt.body.gradient)
                .overlay(Capsule(style: .continuous).strokeBorder(DeviceArt.edge.opacity(0.7), lineWidth: max(0.6, width * 0.01)))
                .frame(width: width * 0.12, height: height * 0.2)
                .offset(x: width * 0.5, y: -height * 0.16)
            Capsule(style: .continuous)
                .fill(DeviceArt.edge)
                .frame(width: width * 0.07, height: height * 0.24)
                .offset(x: width * 0.49, y: height * 0.14)
        }
    }
}

extension WatchArt where Screen == EmptyView {
    init(width: CGFloat, ghost: Bool = false, accent: Color? = nil, band: Color? = nil) {
        self.init(width: width, ghost: ghost, accent: accent, band: band) { EmptyView() }
    }
}

/// Il pezzo di cinturino in alto: largo in basso (alla cassa), un po' più stretto in cima, angoli arrotondati.
private struct StrapShape: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.width * 0.09
        let radius = rect.width * 0.13
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.minX + inset, y: rect.minY),
                    tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX - inset, y: rect.minY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - iPhone

/// iPhone visto di fronte (largo `width`, alto `width * PhoneArt.aspect`), con la Dynamic Island e
/// l'indicatore della schermata Home.
struct PhoneArt<Screen: View>: View {
    let width: CGFloat
    var accent: Color?
    @ViewBuilder var screen: () -> Screen

    static var aspect: CGFloat { 1.96 }

    var body: some View {
        let height = width * Self.aspect
        let radius = width * 0.23
        let bezel = width * 0.05
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: radius - bezel, style: .continuous)
        ZStack {
            // Tasto laterale.
            Capsule(style: .continuous)
                .fill(DeviceArt.edge)
                .frame(width: width * 0.06, height: height * 0.13)
                .offset(x: width * 0.49, y: -height * 0.14)
            shape.fill(DeviceArt.body)
            shape.strokeBorder(DeviceArt.edge.opacity(0.7), lineWidth: max(0.8, width * 0.016))
            inner.fill(.black)
                .overlay(inner.fill(DeviceArt.screen(accent)))
                .padding(bezel)
            VStack {
                Capsule(style: .continuous)
                    .fill(DeviceArt.role("surface-container-highest"))
                    .frame(width: width * 0.3, height: width * 0.085)
                Spacer()
                Capsule(style: .continuous)
                    .fill(.white.opacity(0.55))
                    .frame(width: width * 0.34, height: max(1.5, width * 0.028))
            }
            .padding(.top, bezel + width * 0.07)
            .padding(.bottom, bezel + width * 0.055)
            screen()
                .environment(\.colorScheme, .dark)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

extension PhoneArt where Screen == EmptyView {
    init(width: CGFloat, accent: Color? = nil) {
        self.init(width: width, accent: accent) { EmptyView() }
    }
}

// MARK: - Stato sullo schermo dell'orologio

/// Toni dei distintivi sugli schermi disegnati (sempre scuri).
enum DeviceTone: Equatable {
    case good, fair, poor, neutral, accent
    /// Sulla sagoma tratteggiata, che non è uno schermo: segue il tema in uso.
    case muted

    var fill: Color {
        switch self {
        case .good: Color(hex: ThemeDefaults.good.dark)
        case .fair: Color(hex: ThemeDefaults.fair.dark)
        case .poor: DeviceArt.role("error")
        case .neutral: Color(hex: ThemeDefaults.neutral.dark)
        case .accent: DeviceArt.role("primary")
        case .muted: Theme.outlineVariant
        }
    }

    var ink: Color {
        switch self {
        case .good: Color(hex: ThemeDefaults.onGood.dark)
        case .fair: Color(hex: ThemeDefaults.onFair.dark)
        case .poor: DeviceArt.role("on-error")
        case .neutral: Color(hex: ThemeDefaults.onNeutral.dark)
        case .accent: DeviceArt.role("on-primary")
        case .muted: Theme.secondaryInk
        }
    }
}

/// Il segno al centro dello schermo: una forma di Material nel suo tono con un'icona. Cambiando stato la forma
/// si trasforma e l'icona lascia il posto alla nuova.
struct DeviceBadge: View {
    let icon: String
    let tone: DeviceTone
    var shape: MaterialShapeName = .circle
    let size: CGFloat

    var body: some View {
        ZStack {
            MorphShape(shape).fill(tone.fill)
            Group {
                if icon == "?" {
                    // `help` ha già un cerchio attorno: nella forma serve il segno da solo.
                    Text("?").font(.m3(size * 0.62, weight: 750, rounded: true))
                } else {
                    Icon(icon, size: size * 0.6)
                }
            }
            .foregroundStyle(tone.ink)
            .id(icon)
            .transition(.scale(scale: 0.4).combined(with: .opacity))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
