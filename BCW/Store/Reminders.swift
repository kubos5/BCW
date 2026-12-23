import Foundation
import UserNotifications

/// Promemoria locali: la sera prima di ogni compito o verifica.
/// Vengono ripianificati ogni volta che l'agenda viene aggiornata,
/// quindi non serve un server di notifiche push.
enum Reminders {
    private static let prefix = "bcw.agenda."

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Titolo e testo di un promemoria per i compiti, le verifiche e le circolari da ricordare di un giorno. Senza dettagli
    /// (`hidingDetails`) solo quanti sono, senza materie né testi.
    static func content(for items: [AgendaEvent], hidingDetails: Bool) -> (title: String, body: String) {
        let tests = items.filter { $0.kind == .test }
        let homework = items.filter { $0.kind == .homework }
        let notices = items.compactMap(\.notice)
        if hidingDetails {
            var parts: [String] = []
            if !tests.isEmpty { parts.append(tests.count == 1 ? "1 verifica" : "\(tests.count) verifiche") }
            if !homework.isEmpty { parts.append(homework.count == 1 ? "1 compito" : "\(homework.count) compiti") }
            if !notices.isEmpty { parts.append(notices.count == 1 ? "1 promemoria della Bacheca" : "\(notices.count) promemoria della Bacheca") }
            let list = parts.count < 3 ? parts.joined(separator: " e ") : "\(parts.dropLast().joined(separator: ", ")) e \(parts.last ?? "")"
            return ("Domani: \(list)", "Apri BCW per i dettagli")
        }
        let title = if !tests.isEmpty {
            tests.count == 1 ? "Domani: verifica di \(SubjectNames.inSentence(tests[0].title))" : "Domani: \(tests.count) verifiche"
        } else if homework.isEmpty, let notice = notices.first {
            noticeTitle(notice.date, count: notices.count)
        } else {
            homework.count == 1 ? "Compiti per domani" : "\(homework.count) compiti per domani"
        }
        let lines = items.map { event in
            guard let notice = event.notice else { return "\(event.title): \(event.notes)" }
            return items.count == 1 ? notice.noticeTitle : "\(notice.date.fullTitle): \(notice.noticeTitle)"
        }
        return (title, lines.joined(separator: "\n"))
    }

    /// "Entro domani: da pagare · € 18", "Domani: uscita didattica".
    private static func noticeTitle(_ date: NoticeDate, count: Int) -> String {
        if count > 1 { return "Domani: \(count) promemoria della Bacheca" }
        let what = date.fullTitle.prefix(1).lowercased() + date.fullTitle.dropFirst()
        return "\(date.action.isDeadline ? "Entro domani" : "Domani"): \(what)"
    }

    static func reschedule(events: [AgendaEvent], hour: Int, enabled: Bool, completed: Set<Int>,
                           hidingDetails: Bool = false) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
        guard enabled else { return }

        let now = Date()
        let horizon = now.adding(days: 14)
        let relevant = events
            .filter { ($0.kind != .event || $0.notice != nil) && $0.begin > now && $0.begin < horizon && !completed.contains($0.id) }
            .sorted { $0.begin < $1.begin }

        let byDay = Dictionary(grouping: relevant, by: \.day)
        for (day, items) in byDay.sorted(by: { $0.key < $1.key }).prefix(40) {
            guard let fireDate = CVDate.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day.adding(days: -1)),
                  fireDate > now else { continue }
            let content = UNMutableNotificationContent()
            let text = Self.content(for: items, hidingDetails: hidingDetails)
            content.title = text.title
            content.body = text.body
            content.sound = .default
            let comps = CVDate.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: prefix + CVDate.dayKey(day), content: content, trigger: trigger)
            try? await center.add(request)
        }
    }
}
