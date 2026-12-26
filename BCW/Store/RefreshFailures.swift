import Foundation

/// Le parti del registro che si aggiornano insieme, con il nome per dirle in una frase. Sono richieste
/// separate: se una non riesce le altre arrivano lo stesso.
enum RegisterSection: CaseIterable {
    case card, grades, periods, subjects, agenda, absences, notices, notes, calendar

    var label: String {
        switch self {
        case .card: "la tessera"
        case .grades: "i voti"
        case .periods: "i periodi"
        case .subjects: "le materie"
        case .agenda: "l'agenda"
        case .absences: "le assenze"
        case .notices: "la bacheca"
        case .notes: "le note"
        case .calendar: "il calendario"
        }
    }

    /// L'avviso per le sezioni non aggiornate (4.2, come BCW per Android): dice quali sono e perché. Prima si
    /// vedeva solo la risposta del server (es. "Anno Scolastico non valido: 0") e sembrava che non funzionasse
    /// niente. Con `finished` l'aggiornamento è finito e si può dire che il resto è a posto.
    static func failureMessage(_ failures: [RegisterSection: String], finished: Bool) -> String? {
        let failed = allCases.filter { failures[$0] != nil }
        guard let last = failed.last else { return nil }
        let all = failed.count == allCases.count
        let what = if all {
            "nessun dato"
        } else if failed.count == 1 {
            last.label
        } else {
            failed.dropLast().map(\.label).joined(separator: ", ") + " e " + last.label
        }
        var reasons: [String] = []
        for section in failed {
            var reason = (failures[section] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            while reason.hasSuffix(".") { reason.removeLast() }
            if !reason.isEmpty, !reasons.contains(reason) { reasons.append(reason) }
        }
        let why = reasons.isEmpty ? "." : ": " + reasons.map { "«\($0)»" }.joined(separator: ", ") + "."
        return "Classeviva non ha aggiornato \(what)\(why)" + (finished && !all ? " Il resto è aggiornato." : "")
    }
}
