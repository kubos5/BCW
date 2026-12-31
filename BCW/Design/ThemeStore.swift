import SwiftUI
import JavaScriptCore

// MARK: - Opzioni dell'aspetto (Impostazioni › Aspetto, come nella versione web)

/// Colori d'accento proposti, nell'ordine della versione web. Quello di serie è il viola, che ha preso il
/// posto di quello di prima (`#8a4fb0`) e resta al suo posto nell'elenco (richiesta dell'utente, 5.0).
let accentPresets: [(hex: String, name: String)] = [
    ("#a23e2f", "Mattone"),
    ("#c0661b", "Arancio"),
    ("#9a7b12", "Oro"),
    ("#2f7d55", "Verde"),
    ("#1f7a80", "Petrolio"),
    ("#2f6db5", "Blu"),
    ("#5b5bb0", "Indaco"),
    ("#6750a4", "Viola (BCW)"),
    ("#b8456f", "Rosa"),
    ("#5f6b7a", "Ardesia"),
]

/// Il colore di serie dalla 5.0, quello degli screenshot della pagina di BCW (richiesta dell'utente).
let defaultAccent = "#6750a4"

/// Stili degli schemi dinamici di Material 3.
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

    var subtitle: String {
        switch self {
        case .tonalSpot: "Toni pacati"
        case .vibrant: "Colori più saturi"
        case .expressive: "Accostamenti audaci"
        case .fidelity: "Vicino al colore scelto"
        case .neutral: "Toni quasi grigi"
        case .rainbow: "Superfici neutre"
        case .fruitSalad: "Tonalità diverse"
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
    var title: String {
        switch self {
        case .square: "Meno arrotondati"
        case .standard: "Standard"
        case .round: "Più arrotondati"
        }
    }
}

enum MotionStyle: String, CaseIterable, Identifiable {
    case expressive, standard, reduced
    var id: String { rawValue }
    var title: String {
        switch self {
        case .expressive: "Espressive"
        case .standard: "Standard"
        case .reduced: "Ridotte"
        }
    }
}

/// Spaziatura delle voci della barra di navigazione laterale (iPad con la finestra larga, senza Liquid
/// Glass), come Impostazioni › Aspetto › Barra laterale della versione web (4.0.1). Di serie la più
/// ampia, quella di sempre (sul web di serie è Normale): sull'iPad si tocca con le dita.
enum RailDensity: String, CaseIterable, Identifiable {
    case spacious, normal, compact
    var id: String { rawValue }

    var title: String {
        switch self {
        case .spacious: "Spaziosa"
        case .normal: "Normale"
        case .compact: "Compatta"
        }
    }

    var subtitle: String {
        switch self {
        case .spacious: "Più adatta al tocco"
        case .normal: "Più raccolta"
        case .compact: "Tutto a colpo d'occhio"
        }
    }

    /// Altezza delle voci della barra espansa (56, 44 e 36 punti, come sul web).
    var itemHeight: CGFloat {
        switch self {
        case .spacious: 56
        case .normal: 44
        case .compact: 36
        }
    }

    /// Spazio tra le voci della barra espansa.
    var itemSpacing: CGFloat { self == .spacious ? 2 : 0 }

    /// Spazio sopra e sotto il titolo di un gruppo della barra espansa.
    var headerInsets: (top: CGFloat, bottom: CGFloat) {
        switch self {
        case .spacious: (16, 6)
        case .normal: (12, 6)
        case .compact: (8, 4)
        }
    }

    /// Barra ridotta (solo icone): spazio sopra e sotto ogni voce e tra icona ed etichetta.
    var collapsedInsets: (top: CGFloat, bottom: CGFloat, gap: CGFloat) {
        switch self {
        case .spacious: (4, 6, 4)
        case .normal: (2, 4, 4)
        case .compact: (1, 3, 2)
        }
    }
}

enum RoundedText: String, CaseIterable, Identifiable {
    case titles, all, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .titles: "Solo i titoli"
        case .all: "Tutto il testo"
        case .none: "Nessuno"
        }
    }
}

// MARK: - Ruoli dei colori

/// Valori esadecimali dei ruoli di Material 3 per un tema (chiaro o scuro).
struct SchemeValues: Codable, Equatable {
    var roles: [String: String]

    func color(_ role: String) -> Int {
        guard let hex = roles[role] else { return 0x808080 }
        return Int(hex.dropFirst(), radix: 16) ?? 0x808080
    }
}

extension SchemeValues {
    /// Bianco e nero, senza alcun accento: l'app prima di scegliere i colori nell'introduzione.
    static func monochrome(dark: Bool) -> SchemeValues {
        if dark {
            return SchemeValues(roles: [
                "primary": "#ffffff", "on-primary": "#000000", "primary-container": "#2e2e2e", "on-primary-container": "#ffffff",
                "secondary": "#d4d4d4", "on-secondary": "#000000", "secondary-container": "#2a2a2a", "on-secondary-container": "#f2f2f2",
                "tertiary": "#bdbdbd", "on-tertiary": "#000000", "tertiary-container": "#363636", "on-tertiary-container": "#f2f2f2",
                "error": "#ffffff", "on-error": "#000000", "error-container": "#2e2e2e", "on-error-container": "#ffffff",
                "surface": "#000000", "surface-dim": "#000000", "surface-bright": "#2c2c2c",
                "surface-container-lowest": "#000000", "surface-container-low": "#111111", "surface-container": "#1a1a1a",
                "surface-container-high": "#232323", "surface-container-highest": "#2e2e2e",
                "on-surface": "#ffffff", "on-surface-variant": "#bdbdbd", "outline": "#8a8a8a", "outline-variant": "#444444",
                "inverse-surface": "#f0f0f0", "inverse-on-surface": "#1a1a1a", "inverse-primary": "#333333",
                "brand": "#ffffff", "shadow": "#000000",
            ])
        }
        return SchemeValues(roles: [
            "primary": "#000000", "on-primary": "#ffffff", "primary-container": "#e6e6e6", "on-primary-container": "#000000",
            "secondary": "#333333", "on-secondary": "#ffffff", "secondary-container": "#e9e9e9", "on-secondary-container": "#111111",
            "tertiary": "#4a4a4a", "on-tertiary": "#ffffff", "tertiary-container": "#dcdcdc", "on-tertiary-container": "#111111",
            "error": "#000000", "on-error": "#ffffff", "error-container": "#e6e6e6", "on-error-container": "#000000",
            "surface": "#ffffff", "surface-dim": "#e8e8e8", "surface-bright": "#ffffff",
            "surface-container-lowest": "#ffffff", "surface-container-low": "#f7f7f7", "surface-container": "#f1f1f1",
            "surface-container-high": "#ebebeb", "surface-container-highest": "#e3e3e3",
            "on-surface": "#000000", "on-surface-variant": "#4a4a4a", "outline": "#767676", "outline-variant": "#c8c8c8",
            "inverse-surface": "#1a1a1a", "inverse-on-surface": "#f5f5f5", "inverse-primary": "#cccccc",
            "brand": "#000000", "shadow": "#000000",
        ])
    }
}

/// Colori del tema in uso: ogni ruolo è un colore che cambia tra chiaro e scuro.
struct SchemeColors {
    let primary, onPrimary, primaryContainer, onPrimaryContainer: Color
    let secondary, onSecondary, secondaryContainer, onSecondaryContainer: Color
    let tertiary, onTertiary, tertiaryContainer, onTertiaryContainer: Color
    let error, onError, errorContainer, onErrorContainer: Color
    let surface, surfaceDim, surfaceBright: Color
    let surfaceContainerLowest, surfaceContainerLow, surfaceContainer, surfaceContainerHigh, surfaceContainerHighest: Color
    let onSurface, onSurfaceVariant, outline, outlineVariant: Color
    let inverseSurface, inverseOnSurface, inversePrimary: Color
    let brand: Color
    let shadow: Color
    let scrim: Color

    init(light: SchemeValues, dark: SchemeValues) {
        func c(_ role: String) -> Color { Theme.role(role, light: light.color(role), dark: dark.color(role)) }
        primary = c("primary"); onPrimary = c("on-primary")
        primaryContainer = c("primary-container"); onPrimaryContainer = c("on-primary-container")
        secondary = c("secondary"); onSecondary = c("on-secondary")
        secondaryContainer = c("secondary-container"); onSecondaryContainer = c("on-secondary-container")
        tertiary = c("tertiary"); onTertiary = c("on-tertiary")
        tertiaryContainer = c("tertiary-container"); onTertiaryContainer = c("on-tertiary-container")
        error = c("error"); onError = c("on-error")
        errorContainer = c("error-container"); onErrorContainer = c("on-error-container")
        surface = c("surface"); surfaceDim = c("surface-dim"); surfaceBright = c("surface-bright")
        surfaceContainerLowest = c("surface-container-lowest")
        surfaceContainerLow = c("surface-container-low")
        surfaceContainer = c("surface-container")
        surfaceContainerHigh = c("surface-container-high")
        surfaceContainerHighest = c("surface-container-highest")
        onSurface = c("on-surface"); onSurfaceVariant = c("on-surface-variant")
        outline = c("outline"); outlineVariant = c("outline-variant")
        inverseSurface = c("inverse-surface"); inverseOnSurface = c("inverse-on-surface")
        inversePrimary = c("inverse-primary")
        brand = c("brand")
        shadow = c("shadow")
        scrim = Theme.role("shadow", light: light.color("shadow"), dark: dark.color("shadow"), lightAlpha: 0.38, darkAlpha: 0.55)
    }
}

/// Colori predefiniti di BCW: schema Tonal Spot dal viola di serie, in `ThemeDefaults` (cartella
/// `Shared`, usata anche dai widget).
private enum DefaultScheme {
    static let light = SchemeValues(roles: ThemeDefaults.light)
    static let dark = SchemeValues(roles: ThemeDefaults.dark)
}

// MARK: - Raggi degli angoli

/// Raggi degli angoli (`--r-*` di `css/bcw.css`), che cambiano con Impostazioni › Aspetto › Angoli.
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

// MARK: - Archivio dell'aspetto

/// Aspetto scelto nelle Impostazioni: colori generati dal colore d'accento (schemi dinamici di
/// Material 3, come la versione web), angoli, animazioni, caratteri e Liquid Glass.
///
/// È osservabile: le viste che leggono un colore o un raggio (anche tramite `Theme`) si
/// ridisegnano da sole quando cambia l'aspetto.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Avvisato quando cambia un'impostazione sincronizzata con l'account BCW (`CloudSync`).
    @ObservationIgnored var onSyncedChange: (() -> Void)?
    /// `true` mentre si applicano le impostazioni arrivate dal server: niente avvisi.
    @ObservationIgnored private var applyingRemote = false

    private(set) var colors: SchemeColors
    /// Valori esadecimali dei ruoli in uso (chiaro e scuro), per l'istantanea dei widget.
    private(set) var values = (light: DefaultScheme.light, dark: DefaultScheme.dark)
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
        didSet { defaults.set(roundedText.rawValue, forKey: "roundedText"); configureSystemBars(); syncedChanged() }
    }
    /// Liquid Glass: barre e pulsanti dei menu di sistema invece di quelli di Material.
    var liquidGlass: Bool {
        didSet { defaults.set(liquidGlass, forKey: "liquidGlass") }
    }
    /// Spaziatura della barra di navigazione laterale dell'iPad (solo su questo dispositivo, come sul web).
    var railDensity: RailDensity {
        didSet { defaults.set(railDensity.rawValue, forKey: "railDensity") }
    }
    /// L'app in bianco e nero, nell'introduzione finché non si sceglie un colore. Non si salva e
    /// tocca solo l'interfaccia: i widget (`values`) e le scelte salvate restano quelli veri.
    var isMonochrome: Bool {
        didSet { if isMonochrome != oldValue { regenerate() } }
    }

    // Icona dell'app (Impostazioni › Aspetto › Icona dell'app), sincronizzata con l'account BCW.
    // La applica `AppIconController`.
    var appIconColor: AppIconColor {
        didSet { defaults.set(appIconColor.rawValue, forKey: "appIconColor"); syncedChanged() }
    }

    /// Icona scelta, con il colore del tema già risolto (quello del colore d'accento).
    var appIconChoice: AppIconChoice {
        AppIconChoice(color: appIconColor == .theme ? AppIconColor.nearest(to: accentColor) : appIconColor)
    }

    var appIconIsDefault: Bool { appIconColor == .theme }

    /// Ripristina l'icona di BCW (colore del tema).
    func resetAppIcon() {
        appIconColor = .theme
    }

    /// Asse ROND dei titoli e del testo.
    var rond: CGFloat { roundedText == .none ? 0 : 100 }
    var rondBody: CGFloat {
        switch roundedText {
        case .titles: 30
        case .all: 100
        case .none: 0
        }
    }

    /// Firma delle impostazioni che decidono i colori: se cambia, i colori vanno rigenerati.
    private var signature: String { [Self.normalize(accentColor) ?? defaultAccent, colorStyle.rawValue, contrast.rawValue].joined(separator: "|") }
    private static let defaultSignature = [defaultAccent, ColorStyle.tonalSpot.rawValue, ContrastLevel.standard.rawValue].joined(separator: "|")

    private init() {
        let defaults = UserDefaults.standard
        Self.adoptNewDefaultAccent(in: defaults)
        let corners = CornerStyle(rawValue: defaults.string(forKey: "corners") ?? "") ?? .standard
        colors = SchemeColors(light: DefaultScheme.light, dark: DefaultScheme.dark)
        radii = .of(corners)
        #if DEBUG
        // Per le prove: `-BCWAccent #2f6db5` usa un altro colore senza salvarlo. Va letto qui: una
        // seconda assegnazione nell'init passa da `didSet`, che configura le barre e rilegge `shared`
        // mentre si crea (crash all'avvio).
        accentColor = defaults.string(forKey: "BCWAccent") ?? defaults.string(forKey: "accentColor") ?? defaultAccent
        #else
        accentColor = defaults.string(forKey: "accentColor") ?? defaultAccent
        #endif
        colorStyle = ColorStyle(rawValue: defaults.string(forKey: "colorStyle") ?? "") ?? .tonalSpot
        contrast = ContrastLevel(rawValue: defaults.string(forKey: "contrast") ?? "") ?? .standard
        self.corners = corners
        motion = MotionStyle(rawValue: defaults.string(forKey: "motion") ?? "") ?? .expressive
        roundedText = RoundedText(rawValue: defaults.string(forKey: "roundedText") ?? "") ?? .titles
        liquidGlass = defaults.object(forKey: "liquidGlass") as? Bool ?? false
        railDensity = RailDensity(rawValue: defaults.string(forKey: "railDensity") ?? "") ?? .spacious
        isMonochrome = Onboarding.isFirstRun
        // Icona: un colore sconosciuto torna al tema. L'aspetto ("Sempre scuro", fino alla 3.2), la
        // forma e lo sfondo scuro (fino alla 3.1) non ci sono più: lo sfondo segue le icone di iOS.
        appIconColor = AppIconColor(stored: defaults.string(forKey: "appIconColor") ?? "") ?? .theme
        for key in ["appIconAppearance", "appIconShape", "appIconDarkBackground"] + AppIconColor.oldNearestKeys {
            defaults.removeObject(forKey: key)
        }
        #if DEBUG
        // Per le prove: `-BCWLiquidGlass YES` attiva Liquid Glass.
        if defaults.object(forKey: "BCWLiquidGlass") != nil { liquidGlass = defaults.bool(forKey: "BCWLiquidGlass") }
        #endif
        // Le barre di sistema si configurano dopo (`BCWApp.init`): qui leggerebbero `shared`,
        // che non esiste ancora.
        regenerate(configuringBars: false)
    }

    /// Dalla 5.0 il colore di serie è il viola: chi ha ancora Mattone, quello di prima, ci passa una volta sola
    /// (`accentColorDefaults42`, come `averageModeDefaults412`), anche se l'aveva scelto, come su Android; gli
    /// altri colori restano. Su un'installazione nuova il passaggio è già fatto, quindi Mattone scelto
    /// nell'introduzione resta. Con l'account BCW la sincronizzazione lo vede come una modifica fatta qui. Prima
    /// del primo sblocco le preferenze sembrano vuote: il passaggio aspetta l'avvio successivo.
    static func adoptNewDefaultAccent(in defaults: UserDefaults) {
        guard ProtectedData.isAvailableAtLaunch, !defaults.bool(forKey: "accentColorDefaults42") else { return }
        defaults.set(true, forKey: "accentColorDefaults42")
        if let stored = defaults.string(forKey: "accentColor"), normalize(stored) == "#a23e2f" {
            defaults.set(defaultAccent, forKey: "accentColor")
        }
    }

    private func syncedChanged() {
        if !applyingRemote { onSyncedChange?() }
    }

    /// Aspetto sincronizzato con l'account BCW (Liquid Glass resta del dispositivo).
    var syncedValues: [String: JSONValue] {
        [
            "accentColor": .string(Self.normalize(accentColor) ?? defaultAccent),
            "colorStyle": .string(colorStyle.rawValue),
            "contrast": .string(contrast.rawValue),
            "corners": .string(corners.rawValue),
            "motion": .string(motion.rawValue),
            "roundedText": .string(roundedText.rawValue),
            "appIconColor": .string(appIconColor.rawValue),
        ]
    }

    /// Applica l'aspetto arrivato dall'account BCW (i valori non validi si saltano).
    func applySynced(_ values: [String: JSONValue]) {
        applyingRemote = true
        defer { applyingRemote = false }
        if let value = values["accentColor"]?.string.flatMap(Self.normalize), value != Self.normalize(accentColor) {
            accentColor = value
        }
        if let value = values["colorStyle"]?.string.flatMap(ColorStyle.init(rawValue:)), value != colorStyle { colorStyle = value }
        if let value = values["contrast"]?.string.flatMap(ContrastLevel.init(rawValue:)), value != contrast { contrast = value }
        if let value = values["corners"]?.string.flatMap(CornerStyle.init(rawValue:)), value != corners { corners = value }
        if let value = values["motion"]?.string.flatMap(MotionStyle.init(rawValue:)), value != motion { motion = value }
        if let value = values["roundedText"]?.string.flatMap(RoundedText.init(rawValue:)), value != roundedText {
            roundedText = value
        }
        // Icona dell'app: i colori sconosciuti si saltano. `appIconAppearance`, `appIconShape` e
        // `appIconDarkBackground`, ancora sul server, non servono più.
        if let value = values["appIconColor"]?.string.flatMap(AppIconColor.init(stored:)), value != appIconColor {
            appIconColor = value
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

    /// Ripristina l'aspetto predefinito (colori, angoli, animazioni, caratteri).
    func reset() {
        accentColor = defaultAccent
        colorStyle = .tonalSpot
        contrast = .standard
        corners = .standard
        motion = .expressive
        roundedText = .titles
        railDensity = .spacious
    }

    var isDefault: Bool {
        signature == Self.defaultSignature && corners == .standard && motion == .expressive && roundedText == .titles
            && railDensity == .spacious
    }

    private func regenerate(configuringBars: Bool = true) {
        let signature = signature
        if signature == Self.defaultSignature {
            setScheme(light: DefaultScheme.light, dark: DefaultScheme.dark)
            defaults.removeObject(forKey: "themeCache")
        } else if let cached = cachedScheme(signature) {
            setScheme(light: cached.light, dark: cached.dark)
        } else if let built = ColorEngine.shared.build(signature: signature) {
            setScheme(light: built.light, dark: built.dark)
            if let data = try? JSONEncoder().encode(CachedScheme(signature: signature, light: built.light, dark: built.dark)) {
                defaults.set(data, forKey: "themeCache")
            }
        }
        if configuringBars { configureSystemBars() }
    }

    private func setScheme(light: SchemeValues, dark: SchemeValues) {
        colors = isMonochrome ? SchemeColors(light: .monochrome(dark: false), dark: .monochrome(dark: true))
            : SchemeColors(light: light, dark: dark)
        values = (light, dark)
    }

    /// I colori che si vedono adesso (anche in bianco e nero), per fermare un livello del tema (`ThemeLayers`).
    var shownScheme: ThemeLayers.Scheme {
        func roles(_ values: SchemeValues) -> [String: Int] { values.roles.keys.reduce(into: [:]) { $0[$1] = values.color($1) } }
        return isMonochrome ? .init(light: roles(.monochrome(dark: false)), dark: roles(.monochrome(dark: true)))
            : .init(light: roles(values.light), dark: roles(values.dark))
    }

    /// Gli stessi colori, da risolvere di nuovo: un livello del tema non è più fermo.
    func refreshColors() { setScheme(light: values.light, dark: values.dark) }

    /// Calcola in anticipo i colori di alcuni accenti: la scelta nell'introduzione parte senza attese.
    func prepareScheme(accents: [String]) {
        for accent in accents where accent != defaultAccent {
            _ = ColorEngine.shared.build(signature: [accent, colorStyle.rawValue, contrast.rawValue].joined(separator: "|"))
        }
    }

    private struct CachedScheme: Codable {
        let signature: String
        let light: SchemeValues
        let dark: SchemeValues
    }

    private func cachedScheme(_ signature: String) -> CachedScheme? {
        guard let data = defaults.data(forKey: "themeCache"),
              let cached = try? JSONDecoder().decode(CachedScheme.self, from: data),
              cached.signature == signature else { return nil }
        return cached
    }

    /// Colori dei campioni del colore d'accento (primario, secondario, terziario).
    func swatch(_ accent: String, dark: Bool) -> [Color] {
        ColorEngine.shared.swatch(accent: accent, style: colorStyle.rawValue, dark: dark)
            .map { Color(platformColor: PlatformColor(hex: Int($0.dropFirst(), radix: 16) ?? 0)) }
    }

    /// Font e colori delle barre di sistema (Liquid Glass).
    func configureSystemBars() {
        Theme.configureAppearance()
    }
}

// MARK: - Generazione dei colori (JavaScriptCore)

/// Esegue `material-color-utilities` (la stessa libreria della versione web) con JavaScriptCore,
/// così i colori sono identici a quelli del sito per lo stesso colore d'accento.
final class ColorEngine {
    static let shared = ColorEngine()

    private lazy var context: JSContext? = {
        guard let context = JSContext(),
              let libraryURL = Bundle.main.url(forResource: "material-color-utilities", withExtension: "js"),
              let themeURL = Bundle.main.url(forResource: "bcw-theme", withExtension: "js"),
              var library = try? String(contentsOf: libraryURL, encoding: .utf8),
              let theme = try? String(contentsOf: themeURL, encoding: .utf8) else { return nil }
        // Il file è un modulo ES: l'esportazione finale diventa un oggetto globale `MCU`.
        if let range = library.range(of: "export{", options: .backwards),
           let end = library[range.upperBound...].firstIndex(of: "}") {
            let names = library[range.upperBound..<end].split(separator: ",").map { pair -> String in
                let parts = pair.split(separator: " ")
                return parts.count == 3 ? "\(parts[2]):\(parts[0])" : "\(pair):\(pair)"
            }
            library.replaceSubrange(range.lowerBound...end, with: "var MCU={\(names.joined(separator: ","))};")
        }
        context.exceptionHandler = { _, exception in
            print("BCW-THEME JS:", exception?.toString() ?? "?")
        }
        context.evaluateScript(library)
        context.evaluateScript(theme)
        return context
    }()

    private var swatches: [String: [String]] = [:]
    private var builds: [String: (light: SchemeValues, dark: SchemeValues)] = [:]

    func build(signature: String) -> (light: SchemeValues, dark: SchemeValues)? {
        if let built = builds[signature] { return built }
        let parts = signature.split(separator: "|").map(String.init)
        guard parts.count == 3,
              let result = context?.evaluateScript("BCWTheme.build('\(parts[0])','\(parts[1])','\(parts[2])')")?.toString(),
              let data = result.data(using: .utf8),
              let json = try? JSONDecoder().decode([String: [String: String]].self, from: data),
              let light = json["light"], let dark = json["dark"] else { return nil }
        let built = (light: SchemeValues(roles: light), dark: SchemeValues(roles: dark))
        builds[signature] = built
        return built
    }

    private var hueChromas: [String: (hue: Double, chroma: Double)] = [:]

    /// Tonalità e croma (HCT di Material) di un colore `#rrggbb`.
    func hueChroma(_ hex: String) -> (hue: Double, chroma: Double)? {
        if let cached = hueChromas[hex] { return cached }
        guard hex.count == 7, hex.dropFirst().allSatisfy(\.isHexDigit),
              let result = context?.evaluateScript(
                "(function(){var h=MCU.Hct.fromInt(MCU.argbFromHex('\(hex)'));return h.hue+','+h.chroma})()")?.toString()
        else { return nil }
        let parts = result.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 2 else { return nil }
        hueChromas[hex] = (parts[0], parts[1])
        return (parts[0], parts[1])
    }

    func swatch(accent: String, style: String, dark: Bool) -> [String] {
        let key = "\(accent)|\(style)|\(dark)"
        if let cached = swatches[key] { return cached }
        guard let result = context?.evaluateScript("BCWTheme.swatch('\(accent)','\(style)',\(dark))")?.toString(),
              let data = result.data(using: .utf8),
              let colors = try? JSONDecoder().decode([String].self, from: data) else { return [accent, accent, accent] }
        swatches[key] = colors
        return colors
    }
}

extension Color {
    init(platformColor: PlatformColor) {
        self.init(uiColor: platformColor)
    }
}
