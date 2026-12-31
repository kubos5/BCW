import os
import SwiftUI
import UIKit

/// Livelli del tema: durante un cerchio dei colori (`ThemeReveal`) parti diverse dello schermo hanno colori diversi nello
/// stesso momento. Il livello sta nell'ambiente (`\.themeLayer`) e, come tratto di UIKit, arriva a chi risolve i colori di
/// `Theme`: un livello fermo tiene lo schema che aveva, gli altri seguono il tema.
///
/// Il livello di una vista non cambia mai: si ferma o si libera lo schema. Un colore già risolto non si aggiorna da solo,
/// quindi liberandone uno serve `ThemeStore.refreshColors()`.
nonisolated enum ThemeLayers {
    /// Ciò che non sta in un livello (dialoghi, fogli, UIKit) segue sempre il tema.
    static let base = 0
    static let app = 1
    static let onboarding = 2
    /// Da qui in poi le copie dell'introduzione con i colori di prima.
    static let firstCopy = 10

    struct Scheme {
        let light: [String: Int]
        let dark: [String: Int]
    }

    /// SwiftUI risolve i colori anche fuori dal thread principale.
    private static let held = OSAllocatedUnfairLock(initialState: [Int: Scheme]())

    /// Ferma il livello ai colori di `scheme`, o lo libera (`nil`).
    static func hold(_ layer: Int, _ scheme: Scheme?) {
        held.withLock { $0[layer] = scheme }
    }

    /// Il ruolo `role` nel livello di `traits`, se è fermo.
    static func color(_ role: String, in traits: UITraitCollection) -> Int? {
        let layer = traits[ThemeLayerTrait.self]
        guard layer != base else { return nil }
        return held.withLock { $0[layer].flatMap { (traits.userInterfaceStyle == .dark ? $0.dark : $0.light)[role] } }
    }
}

nonisolated struct ThemeLayerTrait: UITraitDefinition {
    static let defaultValue = ThemeLayers.base
    static let affectsColorAppearance = true
    static let identifier = "com.bcw.theme-layer"
}

private nonisolated struct ThemeLayerKey: UITraitBridgedEnvironmentKey {
    static let defaultValue = ThemeLayers.base
    static func read(from traitCollection: UITraitCollection) -> Int { traitCollection[ThemeLayerTrait.self] }
    static func write(to mutableTraits: inout UIMutableTraits, value: Int) { mutableTraits[ThemeLayerTrait.self] = value }
}

extension EnvironmentValues {
    nonisolated var themeLayer: Int {
        get { self[ThemeLayerKey.self] }
        set { self[ThemeLayerKey.self] = newValue }
    }
}
