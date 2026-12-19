import Foundation

/// Colore di un evento dell'orario (le coppie di colori sono in `Shared/TimetableTones.swift`, comune alle
/// estensioni).
extension TimetableTint {
    /// Colore di un evento dell'orario. Senza un colore scelto si usa quello della materia nella sezione
    /// Lezioni (o, senza materia collegata, uno stabile ricavato dal nome).
    @MainActor
    static func pair(_ entry: TimetableEntry, store: TimetableStore) -> ThemeDefaults.Pair {
        if let color = entry.color {
            switch color {
            case let .pastel(index):
                return subject(index: index)
            case let .custom(hex):
                return custom(hex)
            case let .series(paletteID, index, count):
                if let palette = store.palette(id: paletteID) {
                    if palette.id == ColorPalette.pastelID { return subject(index: index) }
                    return custom(palette.color(at: index, of: count))
                }
            }
        }
        return defaultPair(entry)
    }

    static func defaultPair(_ entry: TimetableEntry) -> ThemeDefaults.Pair {
        if entry.isBreak { return breakTint }
        return subject(index: entry.subjectId ?? StableID.make(entry.matchKey))
    }
}
