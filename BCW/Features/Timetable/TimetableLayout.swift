import SwiftUI
import UIKit

// MARK: - Colori

extension Theme {
    /// Colore di un evento dell'orario. Senza un colore scelto si usa quello della materia nella
    /// sezione Lezioni (o, senza materia collegata, uno stabile ricavato dal nome). I valori stanno in
    /// `TimetableTint`, comune all'istantanea dei widget e a BCW Companion.
    static func timetableColor(_ entry: TimetableEntry, store: TimetableStore) -> Color {
        dynamic(TimetableTint.pair(entry, store: store))
    }

    static func defaultTimetableColor(_ entry: TimetableEntry) -> Color {
        dynamic(TimetableTint.defaultPair(entry))
    }

    static let breakColor = dynamic(TimetableTint.breakTint)

    /// Colore scelto dall'utente: al buio si schiarisce un po', come le varianti scure dei
    /// colori delle materie, altrimenti sullo sfondo grafite i colori scuri sparirebbero.
    static func timetableHex(_ hex: Int) -> Color {
        dynamic(TimetableTint.custom(hex))
    }

    static func lightened(_ hex: Int, by amount: Double) -> Int {
        TimetableTint.lightened(hex, by: amount)
    }
}

extension Color {
    /// Valore RGB esadecimale (per salvare i colori scelti con il selettore di sistema).
    var rgbHex: Int? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    init(hex: Int) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Sfondo pastello di un evento: il colore molto attenuato sopra la superficie del tema.
struct EntryFill: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let tint: Color
    var isDraft = false

    func body(content: Content) -> some View {
        content.background {
            // Come `.tt-block` della versione web: la tinta al 18% sul contenitore basso (in anteprima
            // di più, con l'onda di luce sopra).
            tint.mix(Theme.surfaceContainerLow, isDraft ? 0.28 : 0.18)
        }
    }
}

/// Righe diagonali per gli intervalli, che stanno sopra le lezioni.
struct DiagonalStripes: Shape {
    var spacing: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = -rect.height
        while x < rect.width {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return path
    }
}
