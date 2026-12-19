import Foundation

/// Colori dell'orario come coppie di valori RGB (tema chiaro e scuro), senza SwiftUI né UIKit: li usano
/// `Theme` nell'app (che ne fa colori dinamici), l'istantanea dei widget, BCW Companion su Apple Watch,
/// che non ha i colori dinamici di UIKit, e le sue complicazioni. Una sola fonte, così un evento ha lo
/// stesso colore ovunque. Il colore di un evento (`pair(_:store:)`) è in `BCW/Store/TimetableTint.swift`.
nonisolated enum TimetableTint {
    /// Toni delle materie (`--subject-N` della versione web): chiaro e scuro.
    static let subjectTones: [ThemeDefaults.Pair] = [
        (0x9E412B, 0xFFB4A3), (0x29685F, 0x94D2C7), (0x5357A0, 0xBFC1FF), (0x7C5808, 0xEFBF6A),
        (0x854A78, 0xF8B0E4), (0x306388, 0x9CCCF6), (0x4C671D, 0xB1D27B), (0x99452F, 0xFFB4A2),
        (0x6B5C4A, 0xD7C3AE), (0x136779, 0x8BD1E5), (0x944555, 0xFFB2BE), (0x47663C, 0xACD19D),
    ]

    /// Colore degli intervalli.
    static let breakTint: ThemeDefaults.Pair = (0x9A8C78, 0xB8AC98)

    /// Colore stabile di una materia (`nil` senza materia: chi chiama sceglie il colore neutro).
    static func subject(_ id: Int?) -> ThemeDefaults.Pair? {
        guard let id else { return nil }
        return subjectTones[abs(id) % subjectTones.count]
    }

    /// La materia numero `index` (0–11), come `Theme.subject`.
    static func subject(index: Int) -> ThemeDefaults.Pair {
        subjectTones[abs(index) % subjectTones.count]
    }

    /// Colore scelto dall'utente: al buio si schiarisce un po', come le varianti scure dei colori delle
    /// materie, altrimenti sullo sfondo scuro i colori scuri sparirebbero.
    static func custom(_ hex: Int) -> ThemeDefaults.Pair {
        (hex, lightened(hex, by: 0.3))
    }

    static func lightened(_ hex: Int, by amount: Double) -> Int {
        var result = 0
        for shift in [16, 8, 0] {
            let value = Double((hex >> shift) & 0xFF)
            result |= Int((value + (255 - value) * amount).rounded()) << shift
        }
        return result
    }
}
