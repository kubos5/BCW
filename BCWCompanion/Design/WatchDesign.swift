import CoreText
import SwiftUI
import WatchKit

// Componenti di BCW Companion: lo stile delle attività in diretta dell'app per iPhone (Google Sans Flex,
// forme di Material 3 Expressive, accenti del tema di BCW) adattato all'orologio.

// MARK: - Sfondo

extension View {
    /// Sfondo delle pagine: una sfumatura che parte dal nero puro, per lo schermo OLED, e arriva in basso
    /// al colore del tema (o di una lezione). Il nero puro è una scelta dell'utente per l'orologio:
    /// nell'app per iPhone e sul web gli sfondi non sono mai neri.
    func watchBackground(_ tint: Color? = nil) -> some View {
        containerBackground(for: .navigation) { WatchGradient(tint: tint ?? Theme.primaryContainer) }
    }

    /// Lo stesso sfondo per le pagine della `TabView` verticale.
    func watchPageBackground(_ tint: Color? = nil) -> some View {
        containerBackground(for: .tabView) { WatchGradient(tint: tint ?? Theme.primaryContainer) }
    }
}

struct WatchGradient: View {
    let tint: Color

    var body: some View {
        LinearGradient(stops: [
            .init(color: .black, location: 0),
            .init(color: .black, location: 0.3),
            .init(color: tint.opacity(0.5), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

// MARK: - Schermo

enum WatchScreen {
    /// Schermi bassi (40 mm, 197 punti): qualche pagina si stringe perché ciò che conta si veda senza scorrere.
    static let isSmall = WKInterfaceDevice.current().screenBounds.height < 210
}

// MARK: - Testo

/// Margini comuni.
enum WatchMetrics {
    /// Distanza del testo dal bordo delle card e delle righe. La usano anche le etichette, le note e i testi
    /// fuori dalle card, così in una pagina i testi cominciano tutti dalla stessa linea e stanno dentro la
    /// curva degli angoli.
    static let inset: CGFloat = 12
}

/// Testo che non spezza le parole: se la parola più lunga non sta nella larghezza, il carattere si
/// rimpicciolisce (fino a 4 punti). Con un `Text` "Matematica" diventava "Matematic/a" sui 40 mm.
struct WordText: View {
    let text: String
    let size: CGFloat
    var weight: CGFloat = 600
    var rounded = false

    init(_ text: String, size: CGFloat, weight: CGFloat = 600, rounded: Bool = false) {
        self.text = text
        self.size = size
        self.weight = weight
        self.rounded = rounded
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            candidate(size)
            candidate(size - 1)
            candidate(size - 2)
            candidate(size - 3)
            candidate(size - 4)
        }
    }

    private func candidate(_ size: CGFloat) -> some View {
        LongestWordLayout(width: longestWord(size)) {
            Text(text).font(.m3(size, weight: weight, rounded: rounded))
        }
    }

    private func longestWord(_ size: CGFloat) -> CGFloat {
        let store = ThemeStore.shared
        let font = Typography.ctFont(size: size, weight: weight, rond: rounded ? store.rond : store.rondBody)
        let key = NSAttributedString.Key(kCTFontAttributeName as String)
        let widths = text.split(whereSeparator: \.isWhitespace).map { word in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(word), attributes: [key: font]))
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        return (widths.max() ?? 0).rounded(.up)
    }
}

/// Dichiara come larghezza ideale quella della parola più lunga: `ViewThatFits` sceglie così il primo
/// carattere con cui nessuna parola si spezza. Per il resto è il testo com'è.
private struct LongestWordLayout: Layout {
    let width: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        guard proposal.width == nil else { return text.sizeThatFits(proposal) }
        return CGSize(width: width, height: text.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Due informazioni su una riga, separate da un punto; se non ci stanno, una sotto l'altra (senza il
/// punto rimasto in fondo alla prima riga).
struct PairText: View {
    let first: String
    let second: String
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        if second.isEmpty {
            Text(first)
        } else {
            ViewThatFits(in: .horizontal) {
                Text("\(first) · \(second)").lineLimit(1)
                VStack(alignment: alignment, spacing: 0) {
                    Text(first).lineLimit(1).minimumScaleFactor(0.85)
                    Text(second)
                }
            }
        }
    }
}

extension Font {
    /// Titoli delle pagine e numeri grandi.
    static func watchTitle(_ size: CGFloat = 20) -> Font { .m3(size, weight: 600, rounded: true) }
}

/// Etichetta piccola sopra un gruppo ("OGGI", "VOTI RECENTI").
struct WatchEyebrow: View {
    let text: String
    var color: Color = Theme.secondaryInk

    init(_ text: String, color: Color = Theme.secondaryInk) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.m3(11, weight: 650))
            .tracking(0.6)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WatchMetrics.inset)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Nota sotto un gruppo o una card.
struct WatchFootnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.m3(11))
            .foregroundStyle(Theme.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WatchMetrics.inset)
    }
}

// MARK: - Card e liste segmentate

extension View {
    /// Card di Material sopra lo sfondo sfumato.
    func watchCard(_ color: Color = Theme.card, vertical: CGFloat = 11) -> some View {
        self.padding(.horizontal, WatchMetrics.inset)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: .rect(cornerRadius: Theme.radii.li, style: .continuous))
    }
}

/// Lista segmentata di Material 3 Expressive: voci staccate di 2 punti, la prima e l'ultima con gli
/// angoli ampi, quelle in mezzo con gli angoli stretti (come `ListGroup` dell'app per iPhone).
struct WatchListGroup<Content: View>: View {
    /// Angoli sopra la prima voce e sotto l'ultima (`nil`: ampi).
    var top: CGFloat? = nil
    var bottom: CGFloat? = nil
    @ViewBuilder var content: Content

    var body: some View {
        Group(subviews: content) { subviews in
            VStack(spacing: 2) {
                ForEach(subviews.indices, id: \.self) { index in
                    let first = index == 0
                    let last = index == subviews.count - 1
                    let above = first ? top ?? Theme.radii.li : Theme.radii.xs
                    let below = last ? bottom ?? Theme.radii.li : Theme.radii.xs
                    subviews[index]
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.card, in: UnevenRoundedRectangle(
                            topLeadingRadius: above, bottomLeadingRadius: below,
                            bottomTrailingRadius: below, topTrailingRadius: above, style: .continuous))
                }
            }
        }
    }
}

/// Riga di una lista: contenuto con i margini, tutta toccabile.
struct WatchRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, WatchMetrics.inset)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
    }
}

/// Stile dei pulsanti dentro le liste: nessuna piattaforma di sistema, solo un velo alla pressione.
struct WatchRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.effectsFast, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == WatchRowButtonStyle {
    static var watchRow: WatchRowButtonStyle { WatchRowButtonStyle() }
}

/// Pulsante pieno di Material (pillola nel primario o in un contenitore). Gli angoli restano quelli di una
/// riga anche con il testo su due: in una pillola alta il doppio la prima parola finiva sulla curva.
struct WatchFilledButtonStyle: ButtonStyle {
    var fill: Color = Theme.primary
    var ink: Color = Theme.onPrimary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.m3(WatchScreen.isSmall ? 14 : 15, weight: 600))
            .foregroundStyle(isEnabled ? ink : Theme.ink.opacity(0.5))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            // Spento come in Material 3: contenitore e testo nel colore del testo, così si legge.
            .background(isEnabled ? fill : Theme.ink.opacity(0.14), in: .rect(cornerRadius: 20, style: .circular))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.spatialFast, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == WatchFilledButtonStyle {
    static var watchFilled: WatchFilledButtonStyle { WatchFilledButtonStyle() }
    static var watchTonal: WatchFilledButtonStyle {
        WatchFilledButtonStyle(fill: Theme.secondaryContainer, ink: Theme.onSecondaryContainer)
    }
}

// MARK: - Forme, chip e anelli

/// Forma di Material 3 Expressive con una sigla (come nell'attività in diretta).
struct ShapeBadge: View {
    let text: String
    var shape: MaterialShapeName = .cookie9Sided
    var fill: Color
    var ink: Color = .black
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            MaterialShape(shape).fill(fill)
            Text(text)
                .font(.m3(size * 0.42, weight: 700, rounded: true))
                .foregroundStyle(ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(size * 0.12)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Forma con un'icona di Material Symbols.
struct ShapeIcon: View {
    let icon: String
    var shape: MaterialShapeName = .cookie9Sided
    var fill: Color = Theme.primaryContainer
    var ink: Color = Theme.onPrimaryContainer
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            MaterialShape(shape).fill(fill)
            Icon(icon, size: size * 0.55).foregroundStyle(ink)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Testo con un'icona di Material Symbols della stessa misura del testo (le `Label` di sistema
/// lascerebbero le icone a 24 punti).
struct WatchLabel: View {
    let text: String
    let icon: String
    var size: CGFloat = 14

    init(_ text: String, icon: String, size: CGFloat = 14) {
        self.text = text
        self.icon = icon
        self.size = size
    }

    var body: some View {
        HStack(spacing: 5) {
            Icon(icon, size: size)
            Text(text).multilineTextAlignment(.leading)
        }
    }
}

/// Chip di stato pieno ("Verifica", "In corso").
struct WatchChip: View {
    let text: String
    var icon: String?
    var fill: Color = Theme.secondaryContainer
    var ink: Color = Theme.onSecondaryContainer

    var body: some View {
        HStack(spacing: 3) {
            if let icon { Icon(icon, size: 12) }
            Text(text).lineLimit(1)
        }
        .font(.m3(11, weight: 650))
        .foregroundStyle(ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(fill, in: .capsule)
    }
}

/// Anello di avanzamento di Material 3 Expressive (ondulato quando è abbastanza lungo).
struct WatchRing: View {
    let progress: Double
    var color: Color = Theme.primary
    var track: Color = Theme.secondaryContainer
    var lineWidth: CGFloat = 7

    var body: some View {
        let value = min(max(progress, 0), 1)
        ZStack {
            RingShape(progress: value, lineWidth: lineWidth, track: true, wavy: false)
                .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            RingShape(progress: value, lineWidth: lineWidth, track: false, wavy: true)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Barra di avanzamento lineare (traccia e parte piena staccate, come in Material 3 Expressive).
struct WatchProgressBar: View {
    let progress: Double
    var color: Color = Theme.primary
    var track: Color = Theme.secondaryContainer
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let value = min(max(progress, 0), 1)
            let gap: CGFloat = value > 0 && value < 1 ? 4 : 0
            let filled = proxy.size.width * value
            HStack(spacing: gap) {
                if value > 0 { Capsule().fill(color).frame(width: max(height, filled - gap / 2)) }
                if value < 1 { Capsule().fill(track) }
            }
        }
        .frame(height: height)
    }
}

/// Stato vuoto o di caricamento di una pagina.
struct WatchEmptyState: View {
    let icon: String
    let title: String
    var message: String?
    var shape: MaterialShapeName = .cookie9Sided

    var body: some View {
        VStack(spacing: 8) {
            ShapeIcon(icon: icon, shape: shape, fill: Theme.secondaryContainer, ink: Theme.onSecondaryContainer, size: 44)
            Text(title)
                .font(.m3(15, weight: 600))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, WatchMetrics.inset)
        .padding(.vertical, 12)
    }
}

/// Un voto nella forma di Material con il suo tono (bene, quasi, insufficiente). Solo per i voti: le medie
/// sono numeri grandi con una barra (`WatchAverage`).
struct GradeBadge: View {
    let text: String
    let tone: Theme.Tone
    var size: CGFloat = 34

    var body: some View {
        Text(text)
            .font(.numeral(size * 0.4))
            .foregroundStyle(tone.onContainer)
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            // Dentro le punte del biscotto.
            .padding(size * 0.17)
            .frame(width: size, height: size)
            .background(tone.container, in: MaterialShape(.cookie9Sided))
    }
}

/// Una media: numero grande nel suo tono. Sull'iPhone le medie stanno dentro un anello di avanzamento e i voti
/// in una forma; qui un anello con il numero dentro sarebbe illeggibile, quindi l'avanzamento è la barra sotto
/// la riga (`WatchProgressBar`) e il numero resta libero, senza forma: così non sembra un voto.
struct WatchAverage: View {
    let average: Double?
    var size: CGFloat = WatchScreen.isSmall ? 19 : 22

    var body: some View {
        Text(GradeFormat.average(average))
            .font(.numeral(size))
            .foregroundStyle(Theme.tone(value: average).color)
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Date

/// Date in italiano, nel fuso dell'orario scolastico (come nell'app e nei widget): con l'orologio in un
/// altro fuso "08:00" resta "08:00".
enum WatchDates {
    private static let locale = Locale(identifier: "it_IT")

    private static var style: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: BCWShared.calendar, timeZone: BCWShared.calendar.timeZone)
    }

    /// "Oggi", "Domani", "Ieri" o "Lunedì 22".
    static func dayTitle(_ day: Date, now: Date = .now) -> String {
        let calendar = CVDate.calendar
        if calendar.isDate(day, inSameDayAs: now) { return "Oggi" }
        if calendar.isDate(day, inSameDayAs: now.adding(days: 1)) { return "Domani" }
        if calendar.isDate(day, inSameDayAs: now.adding(days: -1)) { return "Ieri" }
        return day.formatted(style.weekday(.wide).day()).capitalized(with: locale)
    }

    /// "Oggi", "Domani", "Ieri" o "Mer 23": per il pulsante del giorno accanto all'ora sui 40 mm, dove "Mercoledì 23"
    /// non stava e l'ora spariva.
    static func shortDayTitle(_ day: Date, now: Date = .now) -> String {
        let calendar = CVDate.calendar
        if calendar.isDate(day, inSameDayAs: now) { return "Oggi" }
        if calendar.isDate(day, inSameDayAs: now.adding(days: 1)) { return "Domani" }
        if calendar.isDate(day, inSameDayAs: now.adding(days: -1)) { return "Ieri" }
        return day.formatted(style.weekday(.abbreviated).day()).capitalized(with: locale)
    }

    /// "22 dicembre".
    static func dayMonth(_ day: Date) -> String {
        day.formatted(style.day().month(.wide))
    }

    /// "lun 22 dic".
    static func short(_ day: Date) -> String {
        day.formatted(style.weekday(.abbreviated).day().month(.abbreviated))
    }

    static func time(_ date: Date) -> String {
        date.formatted(style.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }
}

extension String {
    /// Iniziale per le forme (la prima lettera o cifra).
    var initialLetter: String {
        guard let first = first(where: { $0.isLetter || $0.isNumber }) else { return "?" }
        return String(first).uppercased()
    }
}
