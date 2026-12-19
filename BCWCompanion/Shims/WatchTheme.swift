import SwiftUI

/// Colori e misure di BCW Companion, letti dal tema in uso (`ThemeStore`, sempre scuro). Stessi nomi
/// dell'app per iPhone dove possibile. Le viste che leggono un colore si ridisegnano da sole quando
/// cambia il tema (`ThemeStore` è osservabile).
enum Theme {
    private static var store: ThemeStore { ThemeStore.shared }

    static var primary: Color { store.color("primary") }
    static var onPrimary: Color { store.color("on-primary") }
    static var primaryContainer: Color { store.color("primary-container") }
    static var onPrimaryContainer: Color { store.color("on-primary-container") }
    static var secondary: Color { store.color("secondary") }
    static var secondaryContainer: Color { store.color("secondary-container") }
    static var onSecondaryContainer: Color { store.color("on-secondary-container") }
    static var tertiary: Color { store.color("tertiary") }
    static var tertiaryContainer: Color { store.color("tertiary-container") }
    static var onTertiaryContainer: Color { store.color("on-tertiary-container") }
    static var error: Color { store.color("error") }
    static var errorContainer: Color { store.color("error-container") }
    static var onErrorContainer: Color { store.color("on-error-container") }
    static var surface: Color { store.color("surface") }
    static var surfaceContainerLow: Color { store.color("surface-container-low") }
    static var surfaceContainer: Color { store.color("surface-container") }
    static var surfaceContainerHigh: Color { store.color("surface-container-high") }
    static var surfaceContainerHighest: Color { store.color("surface-container-highest") }
    static var ink: Color { store.color("on-surface") }
    static var secondaryInk: Color { store.color("on-surface-variant") }
    static var outline: Color { store.color("outline") }
    static var outlineVariant: Color { store.color("outline-variant") }
    static var brand: Color { store.color("brand") }

    /// Card: il contenitore del tema, un po' trasparente sopra lo sfondo sfumato.
    static var card: Color { surfaceContainerHigh.opacity(0.82) }

    static var radii: CornerRadii { store.radii }

    // Toni degli stati (scuri).
    static let good = Color(hex: ThemeDefaults.good.dark)
    static let goodContainer = Color(hex: ThemeDefaults.goodContainer.dark)
    static let onGoodContainer = Color(hex: ThemeDefaults.onGoodContainer.dark)
    static let fair = Color(hex: ThemeDefaults.fair.dark)
    static let fairContainer = Color(hex: ThemeDefaults.fairContainer.dark)
    static let onFairContainer = Color(hex: ThemeDefaults.onFairContainer.dark)
    static let poor = Color(hex: ThemeDefaults.poor.dark)
    static let poorContainer = Color(hex: ThemeDefaults.poorContainer.dark)
    static let onPoorContainer = Color(hex: ThemeDefaults.onPoorContainer.dark)
    static let neutral = Color(hex: ThemeDefaults.neutral.dark)
    static let neutralContainer = Color(hex: ThemeDefaults.neutralContainer.dark)
    static let onNeutralContainer = Color(hex: ThemeDefaults.onNeutralContainer.dark)

    /// Colore (scuro) di un evento dell'orario.
    static func timetableColor(_ entry: TimetableEntry, store: TimetableStore) -> Color {
        Color(hex: TimetableTint.pair(entry, store: store).dark)
    }

    /// Colore stabile di una materia.
    static func subjectColor(_ id: Int?) -> Color {
        guard let pair = TimetableTint.subject(id) else { return secondaryInk }
        return Color(hex: pair.dark)
    }

    /// Tono di una media o di un voto: bene, quasi, insufficiente, neutro (come nell'app per iPhone).
    enum Tone {
        case good, fair, poor, neutral

        var color: Color {
            switch self {
            case .good: Theme.good
            case .fair: Theme.fair
            case .poor: Theme.poor
            case .neutral: Theme.neutral
            }
        }

        var container: Color {
            switch self {
            case .good: Theme.goodContainer
            case .fair: Theme.fairContainer
            case .poor: Theme.poorContainer
            case .neutral: Theme.neutralContainer
            }
        }

        var onContainer: Color {
            switch self {
            case .good: Theme.onGoodContainer
            case .fair: Theme.onFairContainer
            case .poor: Theme.onPoorContainer
            case .neutral: Theme.onNeutralContainer
            }
        }
    }

    static func tone(value: Double?) -> Tone {
        guard let value else { return .neutral }
        if value >= 6 { return .good }
        if value >= 5.5 { return .fair }
        return .poor
    }

    static func tone(_ grade: Grade) -> Tone {
        if grade.canceled || !grade.countsTowardAverage { return .neutral }
        return tone(value: grade.value)
    }
}
