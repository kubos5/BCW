import Foundation
import UserNotifications
#if os(iOS)
import BackgroundTasks
import UIKit
#endif

/// Tipi di novità per cui si può ricevere una notifica (Impostazioni › Notifiche).
enum NewsKind: String, CaseIterable, Identifiable {
    case grades, notices, notes, absences, agenda

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grades: "Nuovi voti"
        case .notices: "Nuove comunicazioni"
        case .notes: "Note e annotazioni"
        case .absences: "Assenze e ritardi"
        case .agenda: "Nuovi compiti e verifiche"
        }
    }

    /// Icona di Material Symbols.
    var icon: String {
        switch self {
        case .grades: "graduationCap"
        case .notices: "megaphone"
        case .notes: "messageAlert"
        case .absences: "userClock"
        case .agenda: "checklist"
        }
    }

    var symbol: String {
        switch self {
        case .grades: "graduationcap"
        case .notices: "megaphone"
        case .notes: "exclamationmark.bubble"
        case .absences: "person.badge.clock"
        case .agenda: "checklist"
        }
    }
}

/// Notifiche delle novità: dopo ogni aggiornamento (in primo piano o, su iPhone, in background)
/// si confrontano voti, comunicazioni, note, assenze e agenda con quelli già visti per l'account e
/// si manda una notifica per quelli nuovi, solo per i tipi attivati. La prima volta che un tipo si
/// vede per un account si ricorda tutto senza notificare (altrimenti arriverebbe l'intero anno).
/// Gli id visti sono in `UserDefaults`, separati per account; la demo non manda notifiche.
///
/// Ogni tipo parte appena i suoi dati sono arrivati (`process(model:kinds:)` da `AppModel.refreshAll`),
/// senza aspettare il resto dell'aggiornamento: in background iOS concede pochi secondi, e prima una
/// fonte lenta (es. i compiti del modulo Compiti) faceva arrivare in ritardo, o mai, anche i voti.
///
/// Con "Nascondi i dettagli" (`Preferences.notificationsHideDetails`) le notifiche dicono solo cosa c'è
/// di nuovo: niente voti, testi, titoli o docenti (per la privacy o per non rovinarsi la sorpresa).
enum NewsNotifications {
    private static let prefix = "bcw.news."
    /// Le notifiche di un tipo partono da questo dispositivo. Su Apple Watch BCW Companion le lascia
    /// all'iPhone quando le ha già controllate da poco (iOS le inoltra all'orologio), così non arrivano
    /// due volte (`CompanionLink`).
    static var delivers: (NewsKind) -> Bool = { _ in true }
    /// Oltre questo numero di novità dello stesso tipo arriva una notifica sola, riassuntiva.
    private static let maxSingle = 4

    private struct Item {
        let id: Int
        let title: String
        let body: String
        /// Titolo senza dettagli (es. "Nuovo voto di matematica"), per "Nascondi i dettagli".
        let privateTitle: String
        /// Per il riepilogo senza dettagli (es. la materia), se c'è.
        var privateSummary: String?
    }

    /// Esempio di notifica per l'anteprima delle Impostazioni e dell'introduzione, con o senza dettagli.
    static func sample(_ kind: NewsKind, hidingDetails: Bool) -> (title: String, body: String) {
        switch kind {
        case .grades:
            hidingDetails ? ("Nuovo voto di matematica", privateBody(kind)) : ("Matematica: 8½", "Scritto · Equazioni di secondo grado")
        case .notices:
            hidingDetails ? ("Nuova comunicazione", privateBody(kind)) : ("Uscita didattica al museo", "Circolari")
        case .notes:
            hidingDetails ? ("Nuova annotazione", privateBody(kind)) : ("Annotazione · Rossi Maria", "Ha dimenticato il materiale")
        case .absences:
            hidingDetails ? ("Nuovo ritardo", privateBody(kind)) : ("Ritardo del 2 dic", "Da giustificare")
        case .agenda:
            hidingDetails ? ("Nuova verifica", privateBody(kind)) : ("Verifica di fisica · 4 dic", "Capitolo 5: la dinamica")
        }
    }

    /// Testo delle notifiche senza dettagli.
    private static func privateBody(_ kind: NewsKind) -> String {
        switch kind {
        case .grades: "Apri BCW per vederlo"
        case .notices, .notes: "Apri BCW per leggerla"
        case .absences: "Apri BCW per i dettagli"
        case .agenda: "Apri BCW per i dettagli"
        }
    }

    #if !APPSTORE
    /// Menu di debug: una notifica d'esempio di quel tipo tra `delay` secondi (con l'app aperta la mostra
    /// `NotificationPresenter`). `false` senza il permesso delle notifiche.
    static func sendTest(_ kind: NewsKind?, hidingDetails: Bool, delay: TimeInterval = 5) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return false }
        let content = UNMutableNotificationContent()
        if let kind {
            let text = sample(kind, hidingDetails: hidingDetails)
            content.title = text.title
            content.body = text.body
        } else {
            // Un promemoria della sera prima.
            content.title = hidingDetails ? "Domani: 1 verifica" : "Domani: verifica di fisica"
            content.body = hidingDetails ? "Apri BCW per i dettagli" : "Fisica: capitolo 5, la dinamica"
        }
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "bcw.debug.\(UUID().uuidString)", content: content, trigger: trigger))
        return true
    }

    /// Menu di debug: dimentica l'ultimo elemento visto di ogni tipo per l'account attivo, così al prossimo
    /// aggiornamento arriva di nuovo come novità (solo con un account vero e i tipi attivi). Quanti tipi.
    static func forgetLatest(model: AppModel) -> Int {
        guard !model.isDemo, let owner = model.activeAccountID else { return 0 }
        var count = 0
        for kind in NewsKind.allCases {
            let key = seenKey(kind, owner)
            guard var stored = UserDefaults.standard.array(forKey: key) as? [Int], !stored.isEmpty else { continue }
            stored.removeLast()
            UserDefaults.standard.set(stored, forKey: key)
            count += 1
        }
        return count
    }
    #endif

    /// Controlla le novità di tutti i tipi.
    @MainActor
    static func process(model: AppModel) async {
        await process(model: model, kinds: Set(NewsKind.allCases))
    }

    /// Controlla le novità dei tipi indicati (quelli i cui dati sono appena arrivati). Senza
    /// `establishingBaseline` un tipo mai visto per l'account resta com'è (non si ricorda nulla).
    @MainActor
    static func process(model: AppModel, kinds: Set<NewsKind>, establishingBaseline: Bool = true) async {
        #if DEBUG
        // Per provarle: `-BCWNewsDemo YES` le manda anche nella demo e, la seconda volta, finge
        // che l'ultimo elemento di ogni tipo sia nuovo.
        let debugDemo = model.isDemo && UserDefaults.standard.bool(forKey: "BCWNewsDemo")
        #else
        let debugDemo = false
        #endif
        guard !model.isDemo || debugDemo, let owner = debugDemo ? "demo" : model.activeAccountID else { return }
        let enabled = model.preferences.newsNotifications
        let items = currentItems(model: model, kinds: kinds)
        var toSend: [(NewsKind, [Item])] = []
        for kind in NewsKind.allCases where kinds.contains(kind) {
            let current = items[kind] ?? []
            let key = seenKey(kind, owner)
            if kind == .agenda { markFirstReading(model: model, owner: owner) }
            let stored = UserDefaults.standard.array(forKey: key) as? [Int]
            let ids = current.map(\.id)
            // Prima volta (o dati non ancora scaricati): si ricorda e basta.
            guard let stored else {
                if establishingBaseline, !ids.isEmpty { UserDefaults.standard.set(ids, forKey: key) }
                continue
            }
            var seen = Set(stored)
            if debugDemo, let last = current.last { seen.remove(last.id) }
            let fresh = current.filter { !seen.contains($0.id) }
            guard !fresh.isEmpty else { continue }
            // Si tengono gli ultimi `maxSeen` id: abbastanza per un anno scolastico.
            UserDefaults.standard.set(Array((stored + fresh.map(\.id)).suffix(maxSeen)), forKey: key)
            if enabled.contains(kind), delivers(kind) { toSend.append((kind, fresh)) }
        }
        guard !toSend.isEmpty else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let hidingDetails = model.preferences.notificationsHideDetails
        for (kind, fresh) in toSend {
            await send(kind: kind, items: fresh, account: model.displayName, multipleAccounts: model.accounts.count > 1,
                       hidingDetails: hidingDetails)
        }
    }

    // MARK: Ciò che non è una novità

    private static let maxSeen = 3000

    private static func seenKey(_ kind: NewsKind, _ owner: String) -> String { "seenNews.\(owner).\(kind.rawValue)" }

    /// Ricorda come già visti gli eventi dell'agenda indicati, se le novità dell'agenda sono già state viste una
    /// volta.
    @MainActor
    private static func markSeen(_ ids: [Int], owner: String) {
        let key = seenKey(.agenda, owner)
        guard let stored = UserDefaults.standard.array(forKey: key) as? [Int] else { return }
        let seen = Set(stored)
        let fresh = ids.filter { !seen.contains($0) }
        if !fresh.isEmpty { UserDefaults.standard.set(Array((stored + fresh).suffix(maxSeen)), forKey: key) }
    }

    /// Passando alla 5.0 BCW riconosce come verifiche eventi che c'erano già: la prima volta si ricordano senza
    /// notificarli (una volta per account).
    @MainActor
    private static func markFirstReading(model: AppModel, owner: String) {
        let flag = "smartNewsBaseline.\(owner)"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        UserDefaults.standard.set(true, forKey: flag)
        markRecognizedSeen(model: model)
    }

    /// Le verifiche che BCW riconosce negli eventi del registro c'erano già: non sono novità (anche quando arriva
    /// BCW+). Un avviso ancora in dubbio resta fuori: se poi si capisce che è una verifica, è una novità.
    @MainActor
    static func markRecognizedSeen(model: AppModel) {
        guard let owner = model.activeAccountID else { return }
        let read = Set(model.agenda.filter { $0.smart?.registerKind == .event }.map(\.id))
        markSeen(agendaItems(model: model).map(\.id).filter(read.contains), owner: owner)
    }

    /// Le prime risposte di un modello, di questo dispositivo o arrivate con l'account BCW, parlano di eventi che c'erano
    /// già (una volta per account). Quelle dopo valgono come novità: il docente ha appena scritto quell'avviso.
    @MainActor
    static func markFirstGuesses(model: AppModel) {
        guard !model.isDemo, !model.smartGuesses.isEmpty, let owner = model.activeAccountID else { return }
        let flag = "smartGuessBaseline.\(owner)"
        guard !UserDefaults.standard.bool(forKey: flag), UserDefaults.standard.array(forKey: seenKey(.agenda, owner)) != nil else { return }
        UserDefaults.standard.set(true, forKey: flag)
        markRecognizedSeen(model: model)
    }

    /// Dopo una correzione dell'utente (`AppModel.correct`): un evento diventato verifica a mano non è una novità.
    @MainActor
    static func markAgendaSeen(model: AppModel) {
        guard let owner = model.activeAccountID else { return }
        markSeen(agendaItems(model: model).map(\.id), owner: owner)
    }

    /// Solo compiti e verifiche futuri: quelli passati aggiunti in ritardo non servono.
    @MainActor
    private static func agendaItems(model: AppModel) -> [Item] {
        let today = Date().startOfDay
        return model.agenda.filter { $0.begin >= today }.compactMap { event in
            let subject = SubjectNames.inSentence(event.title)
            // L'avviso di una verifica spostata o annullata (dalla 5.0 non conta più come una verifica).
            if case let .notice(cancelled, to)? = event.smart?.change {
                let what = cancelled ? "annullata" : to.map { SmartText.elided("spostata al \($0.shortDay)") } ?? "rinviata"
                return Item(id: event.id, title: "Verifica di \(subject) \(what)", body: event.notes,
                            privateTitle: cancelled ? "Verifica annullata" : "Verifica spostata", privateSummary: event.begin.shortDay)
            }
            guard event.kind != .event else { return nil }
            let isTest = event.kind == .test
            return Item(id: event.id, title: "\(isTest ? "Verifica" : "Compiti") di \(subject) · \(event.begin.shortDay)",
                        body: event.notes, privateTitle: isTest ? "Nuova verifica" : "Nuovi compiti",
                        privateSummary: event.begin.shortDay)
        }
    }

    @MainActor
    private static func currentItems(model: AppModel, kinds: Set<NewsKind>) -> [NewsKind: [Item]] {
        var result: [NewsKind: [Item]] = [:]
        if kinds.contains(.grades) {
            result[.grades] = model.grades.filter { !$0.canceled }.map { grade in
                let subject = grade.subjectName
                return Item(id: grade.id, title: "\(subject): \(grade.displayValue)",
                            body: [grade.componentName, grade.notes].compactMap { $0?.nilIfEmpty }.joined(separator: " · "),
                            privateTitle: "Nuovo voto di \(SubjectNames.inSentence(subject))", privateSummary: subject)
            }
        }
        if kinds.contains(.notices) {
            result[.notices] = model.notices.map {
                Item(id: $0.id, title: $0.title, body: $0.category, privateTitle: "Nuova comunicazione")
            }
        }
        if kinds.contains(.notes) {
            result[.notes] = model.notes.map { note in
                let fresh = note.category == .warning ? "Nuovo" : "Nuova"
                return Item(id: note.id, title: "\(note.category.singular) · \(note.authorName)", body: note.text,
                            privateTitle: "\(fresh) \(note.category.singular.lowercased())")
            }
        }
        if kinds.contains(.absences) {
            result[.absences] = model.absences.map { absence in
                Item(id: absence.id, title: "\(absence.kind.title) del \(absence.date.shortDay)",
                     body: absence.isJustified ? "Giustificata" : "Da giustificare",
                     privateTitle: absence.kind == .absence ? "Nuova assenza" : "Nuovo evento in Assenze e ritardi")
            }
        }
        if kinds.contains(.agenda) { result[.agenda] = agendaItems(model: model) }
        return result
    }

    private static func send(kind: NewsKind, items: [Item], account: String, multipleAccounts: Bool,
                             hidingDetails: Bool) async {
        let center = UNUserNotificationCenter.current()
        let subtitle = multipleAccounts ? account : nil
        if items.count > maxSingle {
            let content = UNMutableNotificationContent()
            content.title = "\(kind.title): \(items.count)"
            if let subtitle { content.subtitle = subtitle }
            if hidingDetails {
                // Senza valori né testi: al più le materie dei voti, senza ripetizioni.
                var seen = Set<String>()
                let subjects = kind == .grades ? items.compactMap(\.privateSummary).filter { seen.insert($0).inserted } : []
                content.body = subjects.isEmpty ? privateBody(kind) : subjects.prefix(5).joined(separator: ", ")
                    + (subjects.count > 5 ? "…" : "")
            } else {
                content.body = items.prefix(5).map(\.title).joined(separator: "\n") + (items.count > 5 ? "\n…" : "")
            }
            content.sound = .default
            content.threadIdentifier = kind.rawValue
            content.interruptionLevel = .active
            try? await center.add(UNNotificationRequest(identifier: prefix + kind.rawValue + ".\(UUID().uuidString)",
                                                        content: content, trigger: nil))
            return
        }
        for item in items {
            let content = UNMutableNotificationContent()
            if hidingDetails {
                content.title = item.privateTitle
                content.body = privateBody(kind)
            } else {
                content.title = item.title
                content.body = item.body.isEmpty ? kind.title : item.body
            }
            if let subtitle { content.subtitle = subtitle }
            content.sound = .default
            content.threadIdentifier = kind.rawValue
            content.interruptionLevel = .active
            try? await center.add(UNNotificationRequest(identifier: prefix + kind.rawValue + ".\(item.id)",
                                                        content: content, trigger: nil))
        }
    }

    /// Chiede a iOS l'aggiornamento in background (unico per tutta l'app, vedi `BackgroundRefresh`).
    @MainActor
    static func scheduleBackgroundRefresh(model: AppModel) {
        BackgroundRefresh.schedule(model: model)
    }
}

/// Mostra le notifiche anche con BCW aperta: senza un delegato iOS le scarta (non
/// compaiono né come banner né nel Centro notifiche).
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()
    /// Il collegamento (`DeepLink`) che apre una notifica, tra le sue informazioni.
    nonisolated static let linkKey = "link"

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    #if os(iOS)
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo[Self.linkKey] as? String, let url = URL(string: link) else { return }
        await UIApplication.shared.open(url)
    }
    #endif
}
