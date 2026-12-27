import Foundation

/// Colori predefiniti di BCW, comuni all'app (`ThemeStore`, `Theme`) e ai widget: i ruoli di
/// Material 3 dello schema Tonal Spot dal viola `#6750a4` (calcolati con `bcw-theme.js`) e i toni
/// fissi degli stati (bene, sufficiente, insufficiente, neutro).
nonisolated enum ThemeDefaults {
    static let light: [String: String] = [
        "primary": "#655789", "on-primary": "#fdf7ff", "primary-container": "#d4c3fd", "on-primary-container": "#493c6c",
        "secondary": "#625c71", "on-secondary": "#fdf7ff", "secondary-container": "#e8def8", "on-secondary-container": "#554f63",
        "tertiary": "#7b5270", "on-tertiary": "#fff7f9", "tertiary-container": "#f4bfe3", "on-tertiary-container": "#5f3956",
        "error": "#a8364b", "on-error": "#fff7f7", "error-container": "#f97386", "on-error-container": "#6e0523",
        "surface": "#fdf7fe", "surface-dim": "#ded8e4", "surface-bright": "#fdf7fe",
        "surface-container-lowest": "#fefcfe", "surface-container-low": "#f8f1fa", "surface-container": "#f2ecf5",
        "surface-container-high": "#ece6f0", "surface-container-highest": "#e7e0ec",
        "on-surface": "#34313a", "on-surface-variant": "#615d68", "outline": "#7d7983", "outline-variant": "#d6cfdb",
        "inverse-surface": "#322f35", "inverse-on-surface": "#f5eff7", "inverse-primary": "#d4c3fd",
        "brand": "#6750a4", "shadow": "#141317",
    ]

    static let dark: [String: String] = [
        "primary": "#cdc0ec", "on-primary": "#443a5f", "primary-container": "#574d72", "on-primary-container": "#e9deff",
        "secondary": "#cbc2db", "on-secondary": "#433d51", "secondary-container": "#3e384c", "on-secondary-container": "#dad0ea",
        "tertiary": "#ffcfef", "on-tertiary": "#69415f", "tertiary-container": "#6d4563", "on-tertiary-container": "#ffd7f1",
        "error": "#f97386", "on-error": "#490013", "error-container": "#871c34", "on-error-container": "#ffb2b9",
        "surface": "#0f0d12", "surface-dim": "#0f0d12", "surface-bright": "#2e2b34",
        "surface-container-lowest": "#0c0a0f", "surface-container-low": "#141218", "surface-container": "#1b181f",
        "surface-container-high": "#211e26", "surface-container-highest": "#27242d",
        "on-surface": "#eae3ef", "on-surface-variant": "#aea9b4", "outline": "#78737e", "outline-variant": "#3f3c46",
        "inverse-surface": "#e6e0e9", "inverse-on-surface": "#322f35", "inverse-primary": "#655789",
        "brand": "#a391d4", "shadow": "#08070b",
    ]

    /// Colore chiaro e scuro (RGB esadecimale).
    typealias Pair = (light: Int, dark: Int)

    // Stati (come `--good`, `--fair`, `--poor`, `--neutral` della versione web).
    static let good: Pair = (0x2B6A45, 0x94D5A7)
    static let onGood: Pair = (0xFFFFFF, 0x00391D)
    static let goodContainer: Pair = (0xAFF2C2, 0x0D512F)
    static let onGoodContainer: Pair = (0x00210F, 0xAFF2C2)
    static let fair: Pair = (0x855300, 0xFFB95F)
    static let onFair: Pair = (0xFFFFFF, 0x472A00)
    static let fairContainer: Pair = (0xFFDDB8, 0x653E00)
    static let onFairContainer: Pair = (0x2A1700, 0xFFDDB8)
    static let poor: Pair = (0xAB3429, 0xFFB4A9)
    static let onPoor: Pair = (0xFFFFFF, 0x690002)
    static let poorContainer: Pair = (0xFFDAD5, 0x8A1C14)
    static let onPoorContainer: Pair = (0x410001, 0xFFDAD5)
    static let neutral: Pair = (0x426182, 0xAAC9EF)
    static let onNeutral: Pair = (0xFFFFFF, 0x0F3251)
    static let neutralContainer: Pair = (0xD1E4FF, 0x2A4969)
    static let onNeutralContainer: Pair = (0x001D35, 0xD1E4FF)

    /// Toni degli stati come ruoli (`good`, `good-container`, `on-good-container`…), aggiunti ai
    /// ruoli del tema nell'istantanea dei widget.
    static var toneRoles: (light: [String: String], dark: [String: String]) {
        let tones: [(String, Pair)] = [
            ("good", good), ("on-good", onGood), ("good-container", goodContainer), ("on-good-container", onGoodContainer),
            ("fair", fair), ("on-fair", onFair), ("fair-container", fairContainer), ("on-fair-container", onFairContainer),
            ("poor", poor), ("on-poor", onPoor), ("poor-container", poorContainer), ("on-poor-container", onPoorContainer),
            ("neutral", neutral), ("on-neutral", onNeutral), ("neutral-container", neutralContainer),
            ("on-neutral-container", onNeutralContainer),
        ]
        var light: [String: String] = [:]
        var dark: [String: String] = [:]
        for (name, pair) in tones {
            light[name] = hexString(pair.light)
            dark[name] = hexString(pair.dark)
        }
        return (light, dark)
    }

    static func hexString(_ value: Int) -> String { String(format: "#%06x", value & 0xFFFFFF) }

    static func hexValue(_ string: String?) -> Int? {
        guard let string else { return nil }
        let digits = string.hasPrefix("#") ? String(string.dropFirst()) : string
        return Int(digits, radix: 16)
    }
}
