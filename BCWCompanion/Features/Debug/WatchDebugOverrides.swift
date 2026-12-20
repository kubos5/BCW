#if !APPSTORE
import Foundation
import SwiftUI
import UserNotifications
import WatchKit
import WidgetKit

/// Le prove del menu di debug di BCW Companion (Impostazioni › Debug), solo nella build GitHub come quello
/// dell'iPhone (richiesta dell'utente, dicembre 2026). Stesso nome e stesse proprietà di `DebugOverrides`
/// dell'app per iPhone, che il codice comune legge. Si cambiano anche dall'iPhone (Impostazioni › Debug ›
/// Prove su Apple Watch, `CompanionLink`).
///
/// Restano salvate solo BCW+, la lezione in corso nelle complicazioni e la voce del menu; le altre valgono
/// finché l'app resta aperta.
@Observable
final class DebugOverrides {
    static let shared = DebugOverrides()

    /// La voce Debug nelle Impostazioni: di serie nascosta. Si mostra da Impostazioni › Build GitHub, con 7
    /// tocchi su "Versione" o dal menu di debug dell'iPhone.
    var menuVisible: Bool {
        didSet { UserDefaults.standard.set(menuVisible, forKey: Keys.menuVisible) }
    }
    var plus: PlusState {
        didSet { UserDefaults.standard.set(plus.rawValue, forKey: Keys.plus) }
    }
    /// Le complicazioni mostrano la prima lezione di oggi come iniziata da 20 minuti (`WidgetExporter`).
    var widgetNowLesson: Bool {
        didSet { UserDefaults.standard.set(widgetNowLesson, forKey: Keys.widgetNowLesson) }
    }
    var network = Network.normal
    /// Cosa mostra la pagina Adesso (`sceneEvent`).
    var scene = NowScene.automatic {
        didSet { sceneStart = .now }
    }
    /// Ora simulata meno ora vera: l'ora simulata va avanti da sola. `nil` con l'ora vera.
    var clockOffset: TimeInterval?

    /// Solo nell'app per iPhone (giustificazioni dei genitori).
    let demoParent = false

    private var sceneStart = Date.now

    private enum Keys {
        static let menuVisible = "debug.menuVisible"
        static let plus = "debug.plus"
        static let widgetNowLesson = "debug.widgetNowLesson"
    }

    private init() {
        let defaults = UserDefaults.standard
        menuVisible = defaults.bool(forKey: Keys.menuVisible)
        plus = defaults.string(forKey: Keys.plus).flatMap(PlusState.init(rawValue:)) ?? .automatic
        widgetNowLesson = defaults.bool(forKey: Keys.widgetNowLesson)
        #if DEBUG
        // Per gli screenshot: `-BCWNowScene lesson|longName|long|ending|pause|empty`.
        if let scene = defaults.string(forKey: "BCWNowScene").flatMap(NowScene.init(rawValue:)) { self.scene = scene }
        #endif
    }

    /// BCW Companion si comporta come nella build dell'App Store.
    var simulatesAppStore: Bool { plus != .automatic }

    /// Minuto del giorno che l'orario usa al posto di quello vero (`TimeOfDay.nowMinutes`).
    var nowMinute: Int? {
        clockOffset.map { TimeOfDay.minutes(of: Date().addingTimeInterval($0)) }
    }

    /// Fa come se adesso fosse questo minuto di oggi.
    func setClock(minute: Int?) {
        clockOffset = minute.map { minute in
            BCWShared.date(BCWShared.calendar.startOfDay(for: .now), minute: min(max(minute, 0), 24 * 60 - 1)).timeIntervalSinceNow
        }
    }

    var isActive: Bool {
        plus != .automatic || widgetNowLesson || network != .normal || scene != .automatic || clockOffset != nil
    }

    /// Toglie tutte le prove (il menu resta com'è).
    func reset() {
        plus = .automatic
        widgetNowLesson = false
        network = .normal
        scene = .automatic
        clockOffset = nil
    }

    // MARK: iPhone

    var state: CompanionDebugState {
        CompanionDebugState(menuVisible: menuVisible, plus: plus.rawValue, scene: scene.rawValue,
                            network: network.rawValue, widgetNowLesson: widgetNowLesson, clockMinute: nowMinute)
    }

    /// Prende le prove scelte sull'iPhone.
    func apply(_ state: CompanionDebugState) {
        if let menuVisible = state.menuVisible { self.menuVisible = menuVisible }
        plus = PlusState(rawValue: state.plus) ?? .automatic
        if let scene = NowScene(rawValue: state.scene), scene != self.scene { self.scene = scene }
        network = Network(rawValue: state.network) ?? .normal
        widgetNowLesson = state.widgetNowLesson
        if state.clockMinute != nowMinute { setClock(minute: state.clockMinute) }
    }

    // MARK: Adesso

    /// L'evento finto della pagina Adesso, cominciato quando si è scelta la prova. `nil`: nessun evento.
    func sceneEvent(at now: Date) -> TimetableActivityPhase? {
        let left: TimeInterval
        let elapsed: TimeInterval
        switch scene {
        case .automatic, .empty: return nil
        case .lesson, .longName: (elapsed, left) = (22 * 60, 38 * 60)
        case .long: (elapsed, left) = (25 * 60, 95 * 60)
        case .ending: (elapsed, left) = (59 * 60, 60)
        case .pause: (elapsed, left) = (4 * 60, 6 * 60)
        }
        let origin = sceneStart.addingTimeInterval(clockOffset ?? 0)
        let start = origin.addingTimeInterval(-elapsed)
        let end = origin.addingTimeInterval(left)
        guard start <= now, now < end else { return nil }
        if scene == .pause {
            return TimetableActivityPhase(kind: .pause, start: start, end: end, title: "Intervallo", position: 1, breakID: "debug")
        }
        func lesson(_ title: String, _ room: String, _ teacher: String, tint index: Int, isTest: Bool = false) -> TimetableActivityLesson {
            let pair = TimetableTint.subject(index: index)
            return TimetableActivityLesson(title: title, room: room, teacher: teacher, start: start, end: end,
                                           tint: WidgetSnapshot.Tint(light: pair.light, dark: pair.dark), isTest: isTest)
        }
        let current = switch scene {
        case .longName: lesson("Lingua e cultura straniera (inglese)", "Laboratorio 2", "Alessandra Bianchi Colombo", tint: 3, isTest: true)
        case .long: lesson("Scienze motorie", "Palestra", "Marco Ferri", tint: 8)
        default: lesson("Matematica", "Aula 12", "Giulia Conti", tint: 5)
        }
        return TimetableActivityPhase(kind: .lesson, start: start, end: end, lesson: current, position: 1)
    }
}

/// Stato e diagnostica di BCW Companion, per il menu di debug dell'orologio e dell'iPhone.
enum WatchDiagnostics {
    static var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))"
    }

    /// Identificativo del modello (es. `Watch7,18`; sul simulatore quello simulato).
    static var deviceModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated + " (sim)" }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    static var screen: String {
        let bounds = WKInterfaceDevice.current().screenBounds
        return "\(Int(bounds.width)) × \(Int(bounds.height))" + (WatchScreen.isSmall ? " (piccolo)" : "")
    }

    static func account(_ model: AppModel?) -> String {
        guard let model else { return "?" }
        if model.isDemo { return "Demo" }
        if model.isCloud { return "Account BCW · \(model.accounts.count) Classeviva" }
        return model.accounts.isEmpty ? "Nessuno" : "Classeviva · \(model.accounts.count)"
    }

    static var phone: String {
        let link = CompanionLink.shared
        if !link.isActivated { return "Non attivo" }
        if !link.isCompanionAppInstalled { return "BCW non installata" }
        return link.isReachable ? "Raggiungibile" : "Non raggiungibile"
    }

    static func snapshot(_ model: AppModel?) -> String {
        guard let snapshot = model?.widgets.current else { return "Nessuna" }
        let time = snapshot.generatedAt.formatted(date: .omitted, time: .shortened)
        if snapshot.isLocked { return "\(time), bloccata" }
        return snapshot.signedIn ? time : "\(time), senza account"
    }

    /// Testo per le segnalazioni: niente nomi, credenziali o dati del registro.
    static func text(model: AppModel?) -> String {
        let debug = DebugOverrides.shared
        let theme = ThemeStore.shared
        return [
            "BCW Companion \(appVersion), build \(BuildVariant.compiled.title)"
                + (debug.simulatesAppStore ? ", simulata: \(debug.plus.title)" : ""),
            "watchOS \(WKInterfaceDevice.current().systemVersion), \(deviceModel), schermo \(screen)",
            "Accesso: \(account(model))",
            "iPhone: \(phone)",
            "Impostazioni uguali all'iPhone: \(model?.preferences.companionSharesSettings == true ? "sì" : "no")",
            "Aspetto: \(theme.colorStyle.title), contrasto \(theme.contrast.title.lowercased())",
            "Complicazioni: istantanea \(snapshot(model).lowercased()), App Group \(AppGroup.isAvailable ? "sì" : "no")",
            "Notifiche: \(model?.preferences.newsNotifications.count ?? 0) tipi di novità",
        ].joined(separator: "\n")
    }

    static func reloadComplications(model: AppModel) {
        model.widgets.export()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func notificationPermission() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized: "Concesso"
        case .denied: "Negato"
        case .notDetermined: "Non chiesto"
        case .provisional: "Provvisorio"
        default: "?"
        }
    }
}
#endif
