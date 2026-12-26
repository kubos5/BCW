import Foundation
import SwiftUI

enum DashboardMode: String, CaseIterable, Identifiable {
    case list, calendar
    var id: String { rawValue }
    var title: String { self == .list ? "Lista" : "Calendario" }
    var symbol: String { self == .list ? "list.bullet" : "calendar" }
    /// Icona di Material Symbols.
    var icon: String { self == .list ? "list" : "calendar" }
}

/// Aspetto dell'immagine profilo in Tu con BCW+ (Impostazioni › Generale › BCW+, richiesta dell'utente, 4.1).
enum PlusAvatarStyle: String, CaseIterable, Identifiable {
    /// L'emblema: contorno ondulato, cerchio esterno e le scritte "BCW+" e "SBLOCCATO".
    case emblem
    /// Solo il contorno ondulato attorno all'avatar.
    case outline
    /// L'avatar senza decorazioni.
    case plain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .emblem: "Emblema"
        case .outline: "Contorno"
        case .plain: "Semplice"
        }
    }
}

/// Vista della scheda Orario.
enum TimetableMode: String, CaseIterable, Identifiable {
    case list, calendar, day
    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: "Lista"
        case .calendar: "Calendario"
        case .day: "Giorno"
        }
    }

    /// Icona di Material Symbols.
    var icon: String {
        switch self {
        case .list: "list"
        case .calendar: "calendar"
        case .day: "dayView"
        }
    }

    var symbol: String {
        switch self {
        case .list: "list.bullet"
        case .calendar: "calendar"
        case .day: "calendar.day.timeline.left"
        }
    }

    /// Viste disponibili: la Calendario non c'è (il mese è già nella Dashboard).
    static var available: [TimetableMode] {
        [.list, .day]
    }
}

/// Quando abbreviare il titolo della Dashboard ("Giovedì 1 ottobre" → "Gio 1 ott").
enum TitleAbbreviation: String, CaseIterable, Identifiable {
    case automatic, always, never
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatica"
        case .always: "Sempre"
        case .never: "Mai"
        }
    }
}

/// Sezioni della Dashboard che si possono comprimere.
enum DashboardSection: String, CaseIterable {
    case testsAndEvents, homework, attendance, lessons, upcoming
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Automatico"
        case .light: "Chiaro"
        case .dark: "Scuro"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Cosa si sincronizza con l'account BCW (Impostazioni › Account › Da sincronizzare). La scelta
/// vale solo per questo dispositivo.
enum SyncCategory: String, CaseIterable, Identifiable {
    case settings, appearance, appIcon, homework, smart, timetable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settings: "Impostazioni"
        case .appearance: "Aspetto"
        case .appIcon: "Icona dell'app"
        case .homework: "Compiti fatti"
        case .smart: "Risposte del modello"
        case .timetable: "Orario"
        }
    }

    var subtitle: String {
        switch self {
        case .settings: "Voti, Dashboard e Orario"
        case .appearance: "Colori, tema chiaro o scuro, angoli, animazioni e testo"
        case .appIcon: "Colore dell'icona"
        case .homework: "Compiti segnati come fatti"
        case .smart: "Quello che ha capito degli avvisi, senza i loro testi"
        case .timetable: "Eventi, colori, note e file di ogni account abbinato"
        }
    }

    var icon: String {
        switch self {
        case .settings: "tune"
        case .appearance: "palette"
        case .appIcon: "sparkles"
        case .homework: "checkCircle"
        case .smart: "memory"
        case .timetable: "timetable"
        }
    }

    /// Voci che BCW Companion condivide con l'iPhone anche con le impostazioni separate.
    static let companionAlwaysShared: Set<SyncCategory> = [.homework, .timetable]
    /// Voci che all'orologio non servono: ha un'icona sola e usa solo le regole.
    static let companionNeverShared: Set<SyncCategory> = [.appIcon, .smart]

    /// La voce di un'impostazione sincronizzata (`Preferences.syncedValues`,
    /// `ThemeStore.syncedValues`); quelle nuove o sconosciute stanno in Impostazioni.
    static func of(key: String) -> SyncCategory {
        switch key {
        case "appearance", "accentColor", "colorStyle", "contrast", "corners", "motion", "roundedText": .appearance
        case "appIconColor", "appIconAppearance", "appIconShape", "appIconDarkBackground": .appIcon
        case "completedHomework": .homework
        case "smartReadings": .smart
        default: .settings
        }
    }
}

/// Impostazioni dell'app, salvate in `UserDefaults`.
@Observable
final class Preferences {
    private let defaults = UserDefaults.standard
    /// Avvisato quando cambia un'impostazione sincronizzata con l'account BCW (`CloudSync`).
    @ObservationIgnored var onSyncedChange: (() -> Void)?
    /// `true` mentre si applicano le impostazioni arrivate dal server: niente avvisi.
    @ObservationIgnored private var applyingRemote = false

    var averageMode: AverageMode { didSet { defaults.set(averageMode.rawValue, forKey: "averageMode"); syncedChanged() } }
    var weightedAverage: Bool { didSet { defaults.set(weightedAverage, forKey: "weightedAverage"); syncedChanged() } }
    var targetAverage: Double { didSet { defaults.set(targetAverage, forKey: "targetAverage"); syncedChanged() } }
    var useBiometrics: Bool { didSet { defaults.set(useBiometrics, forKey: "useBiometrics") } }
    var homeworkReminders: Bool { didSet { defaults.set(homeworkReminders, forKey: "homeworkReminders") } }
    var reminderHour: Int { didSet { defaults.set(reminderHour, forKey: "reminderHour") } }
    /// Vista della Dashboard nel layout mobile (iPhone in verticale, iPad stretto): `dashboardMode`, quella di
    /// sempre, che le versioni precedenti continuano a leggere.
    var dashboardMode: DashboardMode { didSet { defaults.set(dashboardMode.rawValue, forKey: "dashboardMode"); syncedChanged() } }
    /// Vista della Dashboard nel layout desktop (iPad largo, iPhone in orizzontale): dalla 4.1.2 si sceglie a
    /// parte (richiesta dell'utente, come Android). Aggiornando parte da quella scelta finora.
    var dashboardModeDesktop: DashboardMode {
        didSet { defaults.set(dashboardModeDesktop.rawValue, forKey: "dashboardModeDesktop"); syncedChanged() }
    }
    /// Verifiche nella vista Lista dell'orario (accese di serie: si nascondono solo su richiesta).
    var timetableShowsTests: Bool { didSet { defaults.set(timetableShowsTests, forKey: "timetableShowsTests"); syncedChanged() } }
    /// Card "Adesso" (evento in corso o prossimo) in cima all'orario di oggi (accesa di serie).
    var timetableShowsNowCard: Bool {
        didSet { defaults.set(timetableShowsNowCard, forKey: "timetableShowsNowCard"); syncedChanged() }
    }
    var timetableMode: TimetableMode { didSet { defaults.set(timetableMode.rawValue, forKey: "timetableMode"); syncedChanged() } }
    var appearance: AppearanceMode { didSet { defaults.set(appearance.rawValue, forKey: "appearance"); syncedChanged() } }
    var hideCompletedHomework: Bool { didSet { defaults.set(hideCompletedHomework, forKey: "hideCompletedHomework"); syncedChanged() } }
    var showUpcomingDays: Bool { didSet { defaults.set(showUpcomingDays, forKey: "showUpcomingDays"); syncedChanged() } }
    var titleAbbreviation: TitleAbbreviation {
        didSet { defaults.set(titleAbbreviation.rawValue, forKey: "titleAbbreviation"); syncedChanged() }
    }
    var collapsedSections: Set<String> {
        didSet { defaults.set(Array(collapsedSections), forKey: "collapsedSections"); syncedChanged() }
    }
    var completedHomework: Set<Int> {
        didSet { defaults.set(Array(completedHomework), forKey: "completedHomework"); syncedChanged() }
    }
    /// Attività in diretta "Orario di oggi" avviata da sola nei giorni con lezioni (solo su questo
    /// dispositivo, come le notifiche).
    var liveActivities: Bool { didSet { defaults.set(liveActivities, forKey: "liveActivities") } }
    /// Tempo in formato esteso ("1:23:45") nella Dynamic Island, ai lati della fotocamera; di serie è
    /// compatto ("1h23", "45min", "15s"). Richiesta dell'utente (4.1): prima l'interruttore era il
    /// contrario ("Tempo in formato compatto", `liveActivityCompactTime`, spento di serie). Solo su
    /// questo dispositivo, come le attività in diretta.
    var liveActivityExtendedTime: Bool {
        didSet { defaults.set(liveActivityExtendedTime, forKey: "liveActivityExtendedTime") }
    }
    /// Cosa fa un tocco sull'attività in diretta (di serie l'Orario sul giorno, come prima). Solo su
    /// questo dispositivo.
    var liveActivityTapAction: LiveActivityTapAction {
        didSet { defaults.set(liveActivityTapAction.rawValue, forKey: "liveActivityTapAction") }
    }
    /// Cosa segue la barra dell'attività in diretta: di serie la fase in corso, altrimenti tutta la giornata
    /// (4.2, come BCW per Android). Solo su questo dispositivo.
    var liveActivityProgress: LiveActivityProgress {
        didSet { defaults.set(liveActivityProgress.rawValue, forKey: "liveActivityProgress") }
    }
    /// Tipi di novità per cui arriva una notifica (`NewsNotifications`).
    var newsNotifications: Set<NewsKind> {
        didSet { defaults.set(newsNotifications.map(\.rawValue), forKey: "newsNotifications") }
    }
    /// Notifiche senza i dettagli (voti, testi, docenti): dicono solo cosa c'è di nuovo, per la privacy
    /// o per non rovinarsi la sorpresa (richiesta dell'utente, 4.1). Solo su questo dispositivo, come le
    /// notifiche.
    var notificationsHideDetails: Bool {
        didSet { defaults.set(notificationsHideDetails, forKey: "notificationsHideDetails") }
    }
    /// La scheda Orario nella barra delle schede (Impostazioni › Orario). Nascosta, l'orario resta
    /// per widget e attività in diretta.
    var showsTimetableTab: Bool {
        didSet { defaults.set(showsTimetableTab, forKey: "showsTimetableTab"); syncedChanged() }
    }
    /// Banner di BCW+ (o della build GitHub) in cima alle Impostazioni. Si nasconde solo dopo
    /// l'acquisto o nella build GitHub; si rimostra da Impostazioni › Generale (solo su questo dispositivo).
    var showsPlusBanner: Bool { didSet { defaults.set(showsPlusBanner, forKey: "showsPlusBanner") } }
    /// Aspetto dell'immagine profilo in Tu con BCW+ (sincronizzato come impostazione). Non tocca il bordo
    /// dell'avatar in alto a destra sull'iPad.
    var plusAvatarStyle: PlusAvatarStyle {
        didSet { defaults.set(plusAvatarStyle.rawValue, forKey: "plusAvatarStyle"); syncedChanged() }
    }
    /// Build GitHub: avviso quando su GitHub c'è una versione nuova (Impostazioni › Generale, solo su
    /// questo dispositivo). La build dell'App Store non avvisa: si aggiorna da sola.
    var updateAlerts: Bool { didSet { defaults.set(updateAlerts, forKey: "updateAlerts") } }
    /// Assenze consentite scelte a mano in Tu › Assenze e ritardi, per account (`AppModel.cacheOwner`:
    /// l'id dell'account o `demo` → giorni). Senza una scelta vale un quarto dei giorni di lezione
    /// (`Attendance`). Si sincronizza (gli account abbinati hanno lo stesso id ovunque). 4.1.2, come Android.
    var absenceLimits: [String: Int] {
        didSet { defaults.set(absenceLimits, forKey: "absenceLimits"); syncedChanged() }
    }
    /// Funzioni intelligenti accese (4.2, Impostazioni › Funzioni intelligenti), tutte di serie. Si sincronizzano
    /// una per una. Per sapere se una funzione c'è davvero, cioè anche con BCW+: `uses(_:)`.
    private(set) var smartFeatures: Set<SmartFeature>
    /// Correzioni dell'utente agli eventi dell'agenda (id dell'evento → tipo, giorno, materia o "com'è sul
    /// registro"). Si sincronizzano.
    private(set) var eventCorrections: [Int: EventCorrection] {
        didSet { defaults.set(JSONValue(corrections: eventCorrections).saved, forKey: "eventCorrections"); syncedChanged() }
    }
    /// Nomi scelti per le materie in Tu › Materie e docenti (nome del registro → nome). Si sincronizzano.
    private(set) var subjectNames: SubjectNaming {
        didSet { defaults.set(subjectNames.names, forKey: "subjectNames"); syncedChanged() }
    }
    /// Piano di studio: i giorni della settimana senza studio, se si può (1 = lunedì). Si sincronizzano.
    private(set) var studyDaysOff: Set<Int> {
        didSet { defaults.set(studyDaysOff.sorted(), forKey: "studyDaysOff"); syncedChanged() }
    }
    /// Piano di studio: le sessioni segnate come fatte (id della verifica → giorni). Si sincronizzano.
    private(set) var studyLog: [Int: Set<LocalDay>] {
        didSet { defaults.set(JSONValue(studyLog: studyLog).saved, forKey: "studyLog"); syncedChanged() }
    }
    #if os(iOS)
    /// Le risposte dei modelli arrivate con l'account BCW, e quelle date qui (`SmartAssistant`, che è l'unico a usarle).
    /// BCW Companion non le vede: sul server restano quelle degli altri dispositivi.
    var smartReadings: SmartReadings {
        didSet { defaults.set(smartReadings.json.saved, forKey: SmartReadings.key); syncedChanged() }
    }
    #endif
    /// La proposta dei nomi corti delle materie è già stata accettata o chiusa (solo su questo dispositivo).
    var subjectProposalsClosed: Bool {
        didSet { defaults.set(subjectProposalsClosed, forKey: "subjectProposalsHidden") }
    }
    /// L'orario dalle lezioni si ricava con il modello che scrive, se c'è (solo su questo dispositivo).
    var timetableUsesModel: Bool { didSet { defaults.set(timetableUsesModel, forKey: "timetableUsesModel") } }
    /// L'orario dalle lezioni prende i nomi corti delle materie (solo su questo dispositivo).
    var timetableShortNames: Bool { didSet { defaults.set(timetableShortNames, forKey: "timetableShortNames") } }
    /// BCW Companion su Apple Watch usa le stesse impostazioni dell'iPhone (di serie). Separate, l'orologio
    /// tiene le sue (tranne i compiti fatti e l'orario) e non le sincronizza neanche con l'account BCW.
    /// Non va all'account BCW: la porta `CompanionLink` tra iPhone e orologio (Impostazioni › Companion e
    /// Account › Da sincronizzare sull'iPhone, Impostazioni sull'orologio).
    var companionSharesSettings: Bool {
        didSet { defaults.set(companionSharesSettings, forKey: "companionSharesSettings"); onCompanionChange?() }
    }
    /// Avvisato quando cambia `companionSharesSettings` (`CompanionLink`).
    @ObservationIgnored var onCompanionChange: (() -> Void)?
    /// Voci che non si sincronizzano con l'account BCW (solo su questo dispositivo).
    private(set) var unsyncedCategories: Set<SyncCategory> {
        didSet { defaults.set(unsyncedCategories.map(\.rawValue).sorted(), forKey: "unsyncedCategories") }
    }

    init() {
        let defaults = UserDefaults.standard
        // Dalla 4.1.2 la media delle medie è il calcolo di serie (richiesta dell'utente, come Android). Chi
        // aveva salvata la media di tutti i voti passa al nuovo valore una volta sola per dispositivo
        // (`averageModeDefaults412`, come `testRuleDefaults41` dell'orario); le scelte fatte dopo restano.
        // La sincronizzazione lo vede come una modifica fatta qui. Prima del primo sblocco le preferenze
        // sembrano vuote: il passaggio aspetta l'avvio successivo.
        if ProtectedData.isAvailableAtLaunch, !defaults.bool(forKey: "averageModeDefaults412") {
            defaults.set(true, forKey: "averageModeDefaults412")
            if defaults.string(forKey: "averageMode") == AverageMode.allGrades.rawValue {
                defaults.set(AverageMode.subjectAverages.rawValue, forKey: "averageMode")
            }
        }
        averageMode = AverageMode(rawValue: defaults.string(forKey: "averageMode") ?? "") ?? .subjectAverages
        weightedAverage = defaults.bool(forKey: "weightedAverage")
        let target = defaults.double(forKey: "targetAverage")
        targetAverage = target == 0 ? 7 : target
        useBiometrics = defaults.bool(forKey: "useBiometrics")
        homeworkReminders = defaults.bool(forKey: "homeworkReminders")
        let hour = defaults.integer(forKey: "reminderHour")
        reminderHour = hour == 0 ? 18 : hour
        let mobileMode = DashboardMode(rawValue: defaults.string(forKey: "dashboardMode") ?? "") ?? .list
        dashboardMode = mobileMode
        // Aggiornando alla 4.1.2 la vista del layout desktop parte da quella scelta finora, così un iPad resta
        // com'era.
        if let desktop = DashboardMode(rawValue: defaults.string(forKey: "dashboardModeDesktop") ?? "") {
            dashboardModeDesktop = desktop
        } else {
            dashboardModeDesktop = mobileMode
            if ProtectedData.isAvailableAtLaunch, defaults.string(forKey: "dashboardMode") != nil {
                defaults.set(mobileMode.rawValue, forKey: "dashboardModeDesktop")
            }
        }
        timetableShowsTests = defaults.object(forKey: "timetableShowsTests") == nil || defaults.bool(forKey: "timetableShowsTests")
        timetableShowsNowCard = defaults.object(forKey: "timetableShowsNowCard") == nil || defaults.bool(forKey: "timetableShowsNowCard")
        timetableMode = TimetableMode(rawValue: defaults.string(forKey: "timetableMode") ?? "") ?? .list
        appearance = AppearanceMode(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        hideCompletedHomework = defaults.bool(forKey: "hideCompletedHomework")
        completedHomework = Set(defaults.array(forKey: "completedHomework") as? [Int] ?? [])
        showUpcomingDays = defaults.object(forKey: "showUpcomingDays") as? Bool ?? true
        titleAbbreviation = TitleAbbreviation(rawValue: defaults.string(forKey: "titleAbbreviation") ?? "") ?? .automatic
        collapsedSections = Set(defaults.stringArray(forKey: "collapsedSections") ?? [])
        newsNotifications = Set((defaults.stringArray(forKey: "newsNotifications") ?? []).compactMap(NewsKind.init(rawValue:)))
        notificationsHideDetails = defaults.bool(forKey: "notificationsHideDetails")
        // `bool(forKey:)` legge anche i valori passati come argomenti di avvio (`-liveActivities NO`).
        liveActivities = defaults.object(forKey: "liveActivities") == nil || defaults.bool(forKey: "liveActivities")
        liveActivityExtendedTime = defaults.bool(forKey: "liveActivityExtendedTime")
        liveActivityTapAction = LiveActivityTapAction(rawValue: defaults.string(forKey: "liveActivityTapAction") ?? "") ?? .timetable
        liveActivityProgress = LiveActivityProgress(rawValue: defaults.string(forKey: "liveActivityProgress") ?? "") ?? .lesson
        // L'interruttore del formato compatto (4.0) è stato invertito: si riparte dal compatto.
        defaults.removeObject(forKey: "liveActivityCompactTime")
        showsTimetableTab = defaults.object(forKey: "showsTimetableTab") == nil || defaults.bool(forKey: "showsTimetableTab")
        showsPlusBanner = defaults.object(forKey: "showsPlusBanner") == nil || defaults.bool(forKey: "showsPlusBanner")
        plusAvatarStyle = PlusAvatarStyle(rawValue: defaults.string(forKey: "plusAvatarStyle") ?? "") ?? .emblem
        updateAlerts = defaults.object(forKey: "updateAlerts") == nil || defaults.bool(forKey: "updateAlerts")
        // La barra di avanzamento della giornata (3.2.1) non c'è più.
        defaults.removeObject(forKey: "showsDayProgress")
        unsyncedCategories = Set((defaults.stringArray(forKey: "unsyncedCategories") ?? []).compactMap(SyncCategory.init(rawValue:)))
        companionSharesSettings = defaults.object(forKey: "companionSharesSettings") == nil
            || defaults.bool(forKey: "companionSharesSettings")
        absenceLimits = (defaults.dictionary(forKey: "absenceLimits") ?? [:]).compactMapValues { $0 as? Int }
        smartFeatures = Set(SmartFeature.allCases.filter {
            defaults.object(forKey: $0.rawValue) == nil || defaults.bool(forKey: $0.rawValue)
        })
        eventCorrections = JSONValue(saved: defaults.data(forKey: "eventCorrections"))?.corrections ?? [:]
        subjectNames = SubjectNaming(defaults.dictionary(forKey: "subjectNames") as? [String: String] ?? [:])
        studyDaysOff = Set(defaults.array(forKey: "studyDaysOff") as? [Int] ?? [])
        studyLog = JSONValue(saved: defaults.data(forKey: "studyLog"))?.studyLog ?? [:]
        #if os(iOS)
        smartReadings = SmartReadings(JSONValue(saved: defaults.data(forKey: SmartReadings.key))) ?? SmartReadings()
        #endif
        subjectProposalsClosed = defaults.bool(forKey: "subjectProposalsHidden")
        timetableUsesModel = defaults.object(forKey: "timetableUsesModel") == nil || defaults.bool(forKey: "timetableUsesModel")
        timetableShortNames = defaults.object(forKey: "timetableShortNames") == nil || defaults.bool(forKey: "timetableShortNames")
    }

    // MARK: Funzioni intelligenti

    /// Le funzioni intelligenti, con le regole o con un modello, fanno parte di BCW+: senza sono spente, e la
    /// scelta resta salvata.
    func uses(_ feature: SmartFeature) -> Bool { PlusStore.shared.isUnlocked && smartFeatures.contains(feature) }

    func setSmart(_ feature: SmartFeature, _ enabled: Bool) {
        guard smartFeatures.contains(feature) != enabled else { return }
        if enabled { smartFeatures.insert(feature) } else { smartFeatures.remove(feature) }
        defaults.set(enabled, forKey: feature.rawValue)
        syncedChanged()
    }

    /// `nil` toglie la correzione.
    func setEventCorrection(_ correction: EventCorrection?, of event: Int) {
        let correction = correction.flatMap { $0.isEmpty ? nil : $0 }
        guard eventCorrections[event] != correction else { return }
        var corrections = eventCorrections
        corrections[event] = correction
        eventCorrections = corrections.keepingRecent()
    }

    func clearEventCorrections() {
        if !eventCorrections.isEmpty { eventCorrections = [:] }
    }

    func setSubjectNames(_ names: [String: String]) {
        if names != subjectNames.names { subjectNames = SubjectNaming(names) }
    }

    /// Si propongono nomi più corti per le materie: con BCW+, finché non si accettano o si chiudono (a mano si
    /// rinominano comunque).
    var proposesSubjectNames: Bool { PlusStore.shared.isUnlocked && !subjectProposalsClosed }

    /// Senza nemmeno un giorno per studiare non ci sarebbe un piano: l'ultimo resta.
    func toggleStudyDayOff(_ weekday: Int) {
        let days = studyDaysOff.symmetricDifference([weekday])
        if days.count < 7 { studyDaysOff = days }
    }

    func toggleStudySession(_ test: Int, on day: LocalDay) {
        let days = studyLog[test, default: []].symmetricDifference([day])
        var log = studyLog
        log[test] = days.isEmpty ? nil : days
        studyLog = log.keepingRecent()
    }

    /// Vista della Dashboard nel layout desktop (iPad largo, iPhone in orizzontale) o mobile.
    func dashboardMode(desktop: Bool) -> DashboardMode {
        desktop ? dashboardModeDesktop : dashboardMode
    }

    func setDashboardMode(_ mode: DashboardMode, desktop: Bool) {
        if desktop { dashboardModeDesktop = mode } else { dashboardMode = mode }
    }

    /// Le assenze consentite scelte per un account (`nil`: quelle di serie).
    func absenceLimit(owner: String) -> Int? {
        absenceLimits[owner].flatMap { $0 >= 0 ? $0 : nil }
    }

    /// Sceglie le assenze consentite di un account (`nil` torna a quelle di serie).
    func setAbsenceLimit(_ limit: Int?, owner: String) {
        guard absenceLimits[owner] != limit else { return }
        absenceLimits[owner] = limit
    }

    /// La voce si sincronizza con l'account BCW. Su Apple Watch, con le impostazioni separate da quelle
    /// dell'iPhone, restano fuori anche impostazioni, aspetto e icona.
    func syncs(_ category: SyncCategory) -> Bool {
        #if os(watchOS)
        if !companionSharesSettings, !SyncCategory.companionAlwaysShared.contains(category) { return false }
        #endif
        return !unsyncedCategories.contains(category)
    }

    func setSyncs(_ category: SyncCategory, _ enabled: Bool) {
        if enabled { unsyncedCategories.remove(category) } else { unsyncedCategories.insert(category) }
    }

    private func syncedChanged() {
        if !applyingRemote { onSyncedChange?() }
    }

    // MARK: Sincronizzazione con l'account BCW

    /// Impostazioni che valgono su tutti i dispositivi, con gli stessi nomi della versione web.
    /// Restano sul dispositivo blocco, promemoria, notifiche e attività in diretta (vogliono un
    /// permesso ciascuno) e le voci da sincronizzare. Le voci spente le toglie `CloudSync`.
    var syncedValues: [String: JSONValue] {
        var values: [String: JSONValue] = [
            "averageMode": .string(averageMode.rawValue),
            "weightedAverage": .bool(weightedAverage),
            "targetAverage": .number(targetAverage),
            "dashboardMode": .string(dashboardMode.rawValue),
            "dashboardModeDesktop": .string(dashboardModeDesktop.rawValue),
            "hideCompletedHomework": .bool(hideCompletedHomework),
            "showUpcomingDays": .bool(showUpcomingDays),
            "completedHomework": .array(completedHomework.sorted().map { .number(Double($0)) }),
            "collapsedSections": .array(collapsedSections.sorted().map { .string($0) }),
            "timetableMode": .string(timetableMode.rawValue),
            "timetableShowsTests": .bool(timetableShowsTests),
            "timetableShowsNowCard": .bool(timetableShowsNowCard),
            "titleAbbreviation": .string(titleAbbreviation.rawValue),
            "appearance": .string(appearance.rawValue),
            "showsTimetableTab": .bool(showsTimetableTab),
            "plusAvatarStyle": .string(plusAvatarStyle.rawValue),
            "absenceLimits": .object(absenceLimits.mapValues { .number(Double($0)) }),
            "eventCorrections": JSONValue(corrections: eventCorrections),
            "subjectNames": .object(subjectNames.names.mapValues { .string($0) }),
            "studyDaysOff": .array(studyDaysOff.sorted().map { .number(Double($0)) }),
            "studyLog": JSONValue(studyLog: studyLog),
        ]
        for feature in SmartFeature.allCases { values[feature.rawValue] = .bool(smartFeatures.contains(feature)) }
        #if os(iOS)
        values[SmartReadings.key] = smartReadings.json
        #endif
        return values
    }

    /// Applica le impostazioni arrivate dall'account BCW (i valori non validi si saltano).
    func applySynced(_ values: [String: JSONValue]) {
        applyingRemote = true
        defer { applyingRemote = false }
        if let value = values["averageMode"]?.string.flatMap(AverageMode.init(rawValue:)), value != averageMode {
            averageMode = value
        }
        if let value = values["weightedAverage"]?.bool, value != weightedAverage { weightedAverage = value }
        if let value = values["targetAverage"]?.number, (1...10).contains(value), value != targetAverage {
            targetAverage = value
        }
        if let value = values["dashboardMode"]?.string.flatMap(DashboardMode.init(rawValue:)), value != dashboardMode {
            dashboardMode = value
        }
        if let value = values["dashboardModeDesktop"]?.string.flatMap(DashboardMode.init(rawValue:)), value != dashboardModeDesktop {
            dashboardModeDesktop = value
        }
        if let value = values["hideCompletedHomework"]?.bool, value != hideCompletedHomework { hideCompletedHomework = value }
        if let value = values["showUpcomingDays"]?.bool, value != showUpcomingDays { showUpcomingDays = value }
        if let list = values["completedHomework"]?.array {
            let value = Set(list.compactMap { $0.number.flatMap { Int(exactly: $0) } })
            if value != completedHomework { completedHomework = value }
        }
        if let list = values["collapsedSections"]?.array {
            let value = Set(list.compactMap(\.string))
            if value != collapsedSections { collapsedSections = value }
        }
        if let value = values["timetableMode"]?.string.flatMap(TimetableMode.init(rawValue:)),
           TimetableMode.available.contains(value), value != timetableMode {
            timetableMode = value
        }
        if let value = values["timetableShowsTests"]?.bool, value != timetableShowsTests { timetableShowsTests = value }
        if let value = values["timetableShowsNowCard"]?.bool, value != timetableShowsNowCard { timetableShowsNowCard = value }
        if let value = values["titleAbbreviation"]?.string.flatMap(TitleAbbreviation.init(rawValue:)), value != titleAbbreviation {
            titleAbbreviation = value
        }
        if let value = values["appearance"]?.string.flatMap(AppearanceMode.init(rawValue:)), value != appearance {
            appearance = value
        }
        if let value = values["showsTimetableTab"]?.bool, value != showsTimetableTab { showsTimetableTab = value }
        if let value = values["plusAvatarStyle"]?.string.flatMap(PlusAvatarStyle.init(rawValue:)), value != plusAvatarStyle {
            plusAvatarStyle = value
        }
        // Tutto o niente, come Android: ogni valore un numero intero di giorni tra 0 e 366.
        if let object = values["absenceLimits"]?.object {
            let value = object.compactMapValues { $0.number.flatMap { Int(exactly: $0) } }.filter { (0...366).contains($0.value) }
            if value.count == object.count, value != absenceLimits { absenceLimits = value }
        }
        for feature in SmartFeature.allCases {
            if let value = values[feature.rawValue]?.bool { setSmart(feature, value) }
        }
        if let value = values["eventCorrections"]?.corrections, value != eventCorrections { eventCorrections = value }
        if let value = values["subjectNames"]?.subjectNames { setSubjectNames(value) }
        if let value = values["studyDaysOff"]?.studyDaysOff, value != studyDaysOff { studyDaysOff = value }
        if let value = values["studyLog"]?.studyLog, value != studyLog { studyLog = value }
        #if os(iOS)
        if let value = SmartReadings(values[SmartReadings.key]), value != smartReadings { smartReadings = value }
        #endif
    }

    func isCollapsed(_ section: DashboardSection) -> Bool { collapsedSections.contains(section.rawValue) }

    func toggleCollapsed(_ section: DashboardSection) {
        if collapsedSections.contains(section.rawValue) {
            collapsedSections.remove(section.rawValue)
        } else {
            collapsedSections.insert(section.rawValue)
        }
    }

    func isCompleted(_ event: AgendaEvent) -> Bool { completedHomework.contains(event.id) }

    /// Compiti del modulo Compiti segnati come fatti su Classeviva: diventano fatti anche in BCW, una
    /// volta sola. Se poi si segnano da fare in BCW restano da fare (`classevivaDoneHomework`, solo su
    /// questo dispositivo, ricorda quelli già presi).
    func importDoneHomework(_ ids: [Int]) {
        guard !ids.isEmpty else { return }
        var imported = Set(defaults.array(forKey: "classevivaDoneHomework") as? [Int] ?? [])
        let fresh = ids.filter { !imported.contains($0) }
        guard !fresh.isEmpty else { return }
        imported.formUnion(fresh)
        defaults.set(Array(imported), forKey: "classevivaDoneHomework")
        let missing = fresh.filter { !completedHomework.contains($0) }
        if !missing.isEmpty { completedHomework.formUnion(missing) }
    }

    func toggleCompleted(_ event: AgendaEvent) {
        if completedHomework.contains(event.id) {
            completedHomework.remove(event.id)
        } else {
            completedHomework.insert(event.id)
        }
    }
}
