import Foundation

extension TimetableEntry {
    /// `true` se l'evento dell'agenda è della materia di questa lezione.
    func matches(_ event: AgendaEvent) -> Bool {
        if let subjectId, let other = event.subjectId { return subjectId == other }
        let entryName = matchKey
        guard !entryName.isEmpty else { return false }
        // Con un nome scelto dall'utente l'evento dell'orario può avere ancora quello del registro, o viceversa.
        return [event.subjectName, event.registerSubject].contains { name in
            let eventName = TimetableEntry.normalized(name ?? "")
            guard !eventName.isEmpty else { return false }
            // "Inglese" e "Lingua e cultura straniera (inglese)".
            return entryName == eventName || (entryName.count >= 4 && eventName.contains(entryName))
                || (eventName.count >= 4 && entryName.contains(eventName))
        }
    }

    /// Collega le verifiche agli eventi della stessa materia: alla lezione scritta nel testo ("alla terza ora", dalla
    /// 4.2), a quella in corso all'ora della verifica o alla prima della giornata. Senza una materia vale solo l'ora
    /// scritta, se indica una lezione sola.
    static func match(_ tests: [AgendaEvent], to entries: [TimetableEntry]) -> (matched: [UUID: [AgendaEvent]], unmatched: [AgendaEvent]) {
        var matched: [UUID: [AgendaEvent]] = [:]
        var unmatched: [AgendaEvent] = []
        let lessons = entries.filter { !$0.isBreak }.sorted(by: order)
        for test in tests {
            let hinted = test.smart?.hours?.lessons(in: lessons) ?? []
            var candidates = lessons.filter { $0.matches(test) }
            if candidates.isEmpty, test.subjectId == nil, test.subjectName == nil, hinted.count == 1 { candidates = hinted }
            guard let first = candidates.first else {
                unmatched.append(test)
                continue
            }
            let minute = TimeOfDay.minutes(of: test.begin)
            let written = candidates.first { candidate in hinted.contains { $0.id == candidate.id } }
            let timed = !test.isFullDay && minute > 0 ? candidates.first { $0.start <= minute && minute < $0.end } : nil
            matched[(written ?? timed ?? first).id, default: []].append(test)
        }
        return (matched, unmatched)
    }

    /// L'ordine degli eventi in una giornata.
    nonisolated static func order(_ a: TimetableEntry, _ b: TimetableEntry) -> Bool {
        (a.start, a.end, a.displayTitle) < (b.start, b.end, b.displayTitle)
    }
}
