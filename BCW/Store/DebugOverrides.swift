#if !APPSTORE
import SwiftUI
import UIKit

/// Le prove del menu di debug (Impostazioni › Debug), solo nella build GitHub (richiesta dell'utente, 4.1):
/// nella build dell'App Store questo file non viene compilato (condizione `APPSTORE`).
///
/// Cambiano come l'app si mostra, non i dati: niente arriva a Classeviva o al server BCW. Restano
/// salvate (prefisso `debug.` in UserDefaults) solo quelle che servono anche ai widget o dopo un
/// riavvio (BCW+, lezione in corso nei widget e demo come account genitore); le altre valgono finché l'app resta aperta, così una
/// rete "spenta" o un'ora finta non restano per sbaglio. Le scelte in comune con BCW Companion (BCW+ e rete)
/// sono in `CompanionDebug.swift`.
@Observable
final class DebugOverrides {
    static let shared = DebugOverrides()

    /// Classe della finestra sull'iPad (`WindowLayout.resolve`).
    enum WindowOverride: String, CaseIterable, Identifiable {
        case automatic, compact, regular
        var id: String { rawValue }

        var title: String {
            switch self {
            case .automatic: "Automatica"
            case .compact: "Come l'iPhone"
            case .regular: "Larga"
            }
        }
    }

    /// La voce Debug nelle Impostazioni (richiesta dell'utente, 4.1): di serie nascosta. Si mostra da
    /// Impostazioni › Generale › Build GitHub o, se quella voce non c'è (BCW+ simulata come nella build
    /// dell'App Store), toccando 7 volte "Versione" in Impostazioni › Generale › Informazioni.
    var menuVisible: Bool {
        didSet { UserDefaults.standard.set(menuVisible, forKey: Self.menuVisibleKey) }
    }
    var plus: PlusState {
        didSet { UserDefaults.standard.set(plus.rawValue, forKey: Self.plusKey) }
    }
    /// I widget mostrano la prima lezione di oggi come iniziata da 20 minuti (`WidgetExporter`).
    var widgetNowLesson: Bool {
        didSet { UserDefaults.standard.set(widgetNowLesson, forKey: Self.widgetNowLessonKey) }
    }
    /// La demo come account genitore (4.1.2, richiesta dell'utente, come Android; prima solo con
    /// `-BCWDemoParent YES`): tessera da genitore e giustificazioni online di assenze, ritardi e uscite.
    /// Resta salvata. Chi la cambia riapre la demo, se è aperta (`AppModel.restartDemo`).
    var demoParent: Bool {
        didSet { UserDefaults.standard.set(demoParent, forKey: Self.demoParentKey) }
    }
    /// L'orario fa come se fosse questo minuto del giorno (`TimeOfDay.nowMinutes`): evento in corso,
    /// card "Adesso", linea dell'ora.
    var nowMinute: Int?
    var network = Network.normal
    var windowClass = WindowOverride.automatic
    /// Stato di BCW Companion in Impostazioni › Companion (solo aspetto: niente parte per l'orologio).
    var companion: CompanionStatus?
    /// Animazioni rallentate di 5 volte (velocità dei livelli delle finestre).
    var slowAnimations = false {
        didSet { applyAnimationSpeed() }
    }

    private static let menuVisibleKey = "debug.menuVisible"
    private static let plusKey = "debug.plus"
    private static let widgetNowLessonKey = "debug.widgetNowLesson"
    static let demoParentKey = "debug.demoParent"

    private init() {
        let defaults = UserDefaults.standard
        menuVisible = defaults.bool(forKey: Self.menuVisibleKey)
        plus = defaults.string(forKey: Self.plusKey).flatMap(PlusState.init(rawValue:)) ?? .automatic
        widgetNowLesson = defaults.bool(forKey: Self.widgetNowLessonKey)
        demoParent = defaults.bool(forKey: Self.demoParentKey)
        #if DEBUG
        // `-BCWCompanionState connected|synced|…` (i nomi di `CompanionStatus`).
        companion = defaults.string(forKey: "BCWCompanionState").flatMap(CompanionStatus.init(rawValue:))
        #endif
    }

    /// L'app si comporta come la build dell'App Store.
    var simulatesAppStore: Bool { plus != .automatic }

    /// Qualche prova è attiva (per l'avviso in cima al menu).
    var isActive: Bool {
        plus != .automatic || widgetNowLesson || nowMinute != nil || network != .normal
            || windowClass != .automatic || slowAnimations || demoParent || companion != nil
    }

    /// Toglie tutte le prove (la demo da genitore torna studente: chi chiama riapre la demo).
    func reset() {
        plus = .automatic
        widgetNowLesson = false
        demoParent = false
        nowMinute = nil
        network = .normal
        windowClass = .automatic
        companion = nil
        slowAnimations = false
    }

    /// Rallenta (o riporta normali) le animazioni di tutte le finestre dell'app, anche di quelle che si
    /// apriranno: la velocità dei livelli vale per Core Animation, quindi anche per SwiftUI.
    func applyAnimationSpeed() {
        let speed: Float = slowAnimations ? 0.2 : 1
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            for window in scene.windows { window.layer.speed = speed }
        }
    }
}
#endif
