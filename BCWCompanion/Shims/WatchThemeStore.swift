import SwiftUI

// Aspetto di BCW Companion: stesse impostazioni e stessi nomi dell'app per iPhone (`ThemeStore` in
// `BCW/Design/ThemeStore.swift`, che qui non si compila perché usa JavaScriptCore e UIKit), così il
// codice comune (`Preferences`, `CloudSync`, `CompanionLink`, `Motion`, `Typography`) resta uguale.
//
// L'orologio è sempre scuro: si usano solo i ruoli scuri. Apple Watch non ha JavaScriptCore, quindi i
// colori dei temi proposti in Aspetto sono già calcolati in `WatchThemes.json`
// (`Config/Companion/generate-watch-themes.js`); per un colore scelto a mano sull'iPhone arrivano dal
// telefono (`CompanionLink`), altrimenti si usa il tema proposto più vicino.

/// Colori d'accento proposti (il primo è quello di BCW), come nell'app per iPhone.
let accentPresets: [(hex: String, name: String)] = [
    ("#a23e2f", "Mattone (BCW)"),
    ("#c0661b", "Arancio"),
    ("#9a7b12", "Oro"),
    ("#2f7d55", "Verde"),
    ("#1f7a80", "Petrolio"),
    ("#2f6db5", "Blu"),
    ("#5b5bb0", "Indaco"),
    ("#8a4fb0", "Viola"),
    ("#b8456f", "Rosa"),
    ("#5f6b7a", "Ardesia"),
]

let defaultAccent = "#a23e2f"

enum ColorStyle: String, CaseIterable, Identifiable {
    case tonalSpot, vibrant, expressive, fidelity, neutral, rainbow, fruitSalad
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tonalSpot: "Tonale"
        case .vibrant: "Vivace"
        case .expressive: "Espressivo"
        case .fidelity: "Fedele"
        case .neutral: "Neutro"
        case .rainbow: "Arcobaleno"
        case .fruitSalad: "Macedonia"
        }
    }
}

enum ContrastLevel: String, CaseIterable, Identifiable {
    case standard, medium, high
    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .medium: "Medio"
        case .high: "Alto"
        }
    }
}

enum CornerStyle: String, CaseIterable, Identifiable {
    case square, standard, round
    var id: String { rawValue }
}

enum MotionStyle: String, CaseIterable, Identifiable {
    case expressive, standard, reduced
    var id: String { rawValue }
}

enum RoundedText: String, CaseIterable, Identifiable {
    case titles, all, none
    var id: String { rawValue }
}

/// Valori esadecimali dei ruoli di Material 3 per un tema.
struct SchemeValues: Codable, Equatable {
    var roles: [String: String]

    func color(_ role: String) -> Int {
        guard let hex = roles[role] else { return 0x808080 }
        return Int(hex.dropFirst(), radix: 16) ?? 0x808080
    }
}

/// Raggi degli angoli (`--r-*`), come nell'app per iPhone.
struct CornerRadii: Equatable {
    let xs, s, m, l, li, xl, xli, xxl: CGFloat

    static func of(_ style: CornerStyle) -> CornerRadii {
        switch style {
        case .square: CornerRadii(xs: 2, s: 4, m: 8, l: 10, li: 12, xl: 16, xli: 20, xxl: 28)
        case .standard: CornerRadii(xs: 4, s: 8, m: 12, l: 16, li: 20, xl: 28, xli: 32, xxl: 48)
        case .round: CornerRadii(xs: 6, s: 12, m: 16, l: 22, li: 26, xl: 34, xli: 38, xxl: 56)
        }
    }
}

@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Avvisato quando cambia un'impostazione sincronizzata (`CloudSync`, `CompanionLink`).
    @ObservationIgnored var onSyncedChange: (() -> Void)?
    @ObservationIgnored private var applyingRemote = false

    /// Ruoli in uso (solo scuri: `light` è uguale, serve all'istantanea delle complicazioni).
    private(set) var values: (light: SchemeValues, dark: SchemeValues)
    private(set) var radii: CornerRadii

    var accentColor: String {
        didSet { defaults.set(accentColor, forKey: "accentColor"); regenerate(); syncedChanged() }
    }
    var colorStyle: ColorStyle {
        didSet { defaults.set(colorStyle.rawValue, forKey: "colorStyle"); regenerate(); syncedChanged() }
    }
    var contrast: ContrastLevel {
        didSet { defaults.set(contrast.rawValue, forKey: "contrast"); regenerate(); syncedChanged() }
    }
    var corners: CornerStyle {
        didSet { defaults.set(corners.rawValue, forKey: "corners"); radii = .of(corners); syncedChanged() }
    }
    var motion: MotionStyle {
        didSet { defaults.set(motion.rawValue, forKey: "motion"); syncedChanged() }
    }
    var roundedText: RoundedText {
        didSet { defaults.set(roundedText.rawValue, forKey: "roundedText"); syncedChanged() }
    }

    var rond: CGFloat { roundedText == .none ? 0 : 100 }
    var rondBody: CGFloat {
        switch roundedText {
        case .titles: 30
        case .all: 100
        case .none: 0
        }
    }

    /// Temi proposti già calcolati (`accento|stile|contrasto` → ruoli scuri).
    private static let table: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "WatchThemes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return table
    }()

    private static let rolesKey = "companionThemeRoles"
    private static let defaultSignature = [defaultAccent, ColorStyle.tonalSpot.rawValue, ContrastLevel.standard.rawValue]
        .joined(separator: "|")

    private init() {
        let defaults = UserDefaults.standard
        let corners = CornerStyle(rawValue: defaults.string(forKey: "corners") ?? "") ?? .standard
        let dark = SchemeValues(roles: ThemeDefaults.dark)
        values = (dark, dark)
        radii = .of(corners)
        accentColor = defaults.string(forKey: "accentColor") ?? defaultAccent
        colorStyle = ColorStyle(rawValue: defaults.string(forKey: "colorStyle") ?? "") ?? .tonalSpot
        contrast = ContrastLevel(rawValue: defaults.string(forKey: "contrast") ?? "") ?? .standard
        self.corners = corners
        motion = MotionStyle(rawValue: defaults.string(forKey: "motion") ?? "") ?? .expressive
        roundedText = RoundedText(rawValue: defaults.string(forKey: "roundedText") ?? "") ?? .titles
        regenerate()
    }

    private func syncedChanged() {
        if !applyingRemote { onSyncedChange?() }
    }

    /// Firma delle impostazioni che decidono i colori.
    var signature: String {
        [Self.normalize(accentColor) ?? defaultAccent, colorStyle.rawValue, contrast.rawValue].joined(separator: "|")
    }

    /// Un colore proposto è quello in uso.
    func isSelected(_ accent: String) -> Bool { Self.normalize(accentColor) == Self.normalize(accent) }

    private func regenerate() {
        let roles = roles(for: signature)
        let scheme = SchemeValues(roles: roles)
        values = (scheme, scheme)
    }

    /// Ruoli scuri di un tema: quello di BCW, uno proposto, uno arrivato dall'iPhone o il proposto più vicino.
    func roles(for signature: String) -> [String: String] {
        if signature == Self.defaultSignature { return ThemeDefaults.dark }
        if let roles = Self.table[signature] { return roles }
        if let stored = (defaults.dictionary(forKey: Self.rolesKey) as? [String: [String: String]])?[signature] { return stored }
        let parts = signature.split(separator: "|").map(String.init)
        guard parts.count == 3 else { return ThemeDefaults.dark }
        let nearest = Self.nearestPreset(to: parts[0])
        return Self.table[[nearest, parts[1], parts[2]].joined(separator: "|")] ?? ThemeDefaults.dark
    }

    /// Colori di un tema calcolati dall'iPhone (per un colore d'accento scelto a mano). Se ne tengono pochi.
    func storeRoles(_ roles: [String: String], signature: String) {
        guard Self.table[signature] == nil, signature != Self.defaultSignature else { return }
        var stored = defaults.dictionary(forKey: Self.rolesKey) as? [String: [String: String]] ?? [:]
        guard stored[signature] != roles else { return }
        if stored.count >= 8 { stored = [:] }
        stored[signature] = roles
        defaults.set(stored, forKey: Self.rolesKey)
        if signature == self.signature { regenerate() }
    }

    /// Il colore proposto con la tinta più vicina (i quasi grigi vanno all'ardesia).
    static func nearestPreset(to accent: String) -> String {
        guard let value = ThemeDefaults.hexValue(normalize(accent)) else { return defaultAccent }
        let (hue, saturation) = hueSaturation(value)
        if saturation < 0.18 { return "#5f6b7a" }
        var best = defaultAccent
        var bestDistance = Double.infinity
        for preset in accentPresets where preset.hex != "#5f6b7a" {
            guard let other = ThemeDefaults.hexValue(preset.hex) else { continue }
            let distance = abs(hueSaturation(other).hue - hue)
            let wrapped = min(distance, 1 - distance)
            if wrapped < bestDistance {
                bestDistance = wrapped
                best = preset.hex
            }
        }
        return best
    }

    private static func hueSaturation(_ value: Int) -> (hue: Double, saturation: Double) {
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let maxValue = max(r, g, b), minValue = min(r, g, b)
        let delta = maxValue - minValue
        guard delta > 0 else { return (0, 0) }
        var hue: Double
        if maxValue == r {
            hue = (g - b) / delta
        } else if maxValue == g {
            hue = (b - r) / delta + 2
        } else {
            hue = (r - g) / delta + 4
        }
        hue = (hue / 6).truncatingRemainder(dividingBy: 1)
        if hue < 0 { hue += 1 }
        return (hue, delta / maxValue)
    }

    /// Un ruolo del tema in uso.
    func color(_ role: String) -> Color { Color(hex: values.dark.color(role)) }

    /// Anteprima di un colore proposto con lo stile e il contrasto in uso: primario e contenitore.
    func swatch(_ accent: String) -> (primary: Color, container: Color) {
        let signature = [Self.normalize(accent) ?? accent, colorStyle.rawValue, contrast.rawValue].joined(separator: "|")
        let scheme = SchemeValues(roles: roles(for: signature))
        return (Color(hex: scheme.color("primary")), Color(hex: scheme.color("primary-container")))
    }

    // MARK: Sincronizzazione

    /// Aspetto sincronizzato (gli stessi nomi dell'app per iPhone; l'icona dell'app non c'è).
    var syncedValues: [String: JSONValue] {
        [
            "accentColor": .string(Self.normalize(accentColor) ?? defaultAccent),
            "colorStyle": .string(colorStyle.rawValue),
            "contrast": .string(contrast.rawValue),
            "corners": .string(corners.rawValue),
            "motion": .string(motion.rawValue),
            "roundedText": .string(roundedText.rawValue),
        ]
    }

    func applySynced(_ values: [String: JSONValue]) {
        applyingRemote = true
        defer { applyingRemote = false }
        if let value = values["accentColor"]?.string.flatMap({ Self.normalize($0) }), value != Self.normalize(accentColor) {
            accentColor = value
        }
        if let value = values["colorStyle"]?.string.flatMap(ColorStyle.init(rawValue:)), value != colorStyle { colorStyle = value }
        if let value = values["contrast"]?.string.flatMap(ContrastLevel.init(rawValue:)), value != contrast { contrast = value }
        if let value = values["corners"]?.string.flatMap(CornerStyle.init(rawValue:)), value != corners { corners = value }
        if let value = values["motion"]?.string.flatMap(MotionStyle.init(rawValue:)), value != motion { motion = value }
        if let value = values["roundedText"]?.string.flatMap(RoundedText.init(rawValue:)), value != roundedText {
            roundedText = value
        }
    }

    static func normalize(_ value: String) -> String? {
        let text = value.trimmingCharacters(in: .whitespaces).lowercased()
        let hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard hex.allSatisfy(\.isHexDigit) else { return nil }
        if hex.count == 6 { return "#" + hex }
        if hex.count == 3 { return "#" + hex.map { "\($0)\($0)" }.joined() }
        return nil
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
