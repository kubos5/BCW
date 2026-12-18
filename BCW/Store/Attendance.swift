import Foundation

/// Le assenze dell'anno in Tu › Calendario scolastico (4.1.2, richiesta dell'utente, come Android): quante
/// finora, la parte dei giorni di lezione passati in classe o da assente e quante se ne possono ancora fare.
///
/// Si contano i giorni di assenza intera (ritardi e uscite no: Classeviva non dice quante ore valgono). Il
/// limite di serie è un quarto dei giorni di lezione dell'anno: per la validità dell'anno serve la frequenza
/// di almeno tre quarti dell'orario annuale (DPR 122/2009, art. 14). La scuola può prevedere un numero
/// diverso, che si sceglie per ogni account (`Preferences.absenceLimits`).
struct Attendance: Equatable {
    /// Giorni di assenza fino a oggi compreso.
    let absences: Int
    /// Giorni di lezione fino a oggi compreso.
    let elapsed: Int
    /// Giorni di lezione di tutto l'anno.
    let schoolDays: Int
    /// Assenze consentite: quelle scelte, o un quarto dei giorni di lezione.
    let limit: Int
    /// Il limite è stato scelto a mano.
    let isCustomLimit: Bool

    /// La parte dei giorni di lezione passati da assente (0…1), `nil` prima del primo giorno di lezione.
    var absentShare: Double? {
        guard elapsed > 0 else { return nil }
        return min(max(Double(absences) / Double(elapsed), 0), 1)
    }

    /// La parte dei giorni di lezione passati in classe.
    var presentShare: Double? { absentShare.map { 1 - $0 } }

    /// Assenze che si possono ancora fare (negativo: limite superato di tanto).
    var remaining: Int { limit - absences }

    /// Il limite di serie: un quarto dei giorni di lezione dell'anno.
    static func defaultLimit(schoolDays: Int) -> Int { schoolDays / 4 }

    /// Il riepilogo, o `nil` senza il calendario della scuola.
    init?(days: [CalendarDay], absences: [AbsenceEvent], today: Date = Date(), customLimit: Int? = nil) {
        let school = days.filter(\.isSchoolDay)
        guard !school.isEmpty else { return nil }
        let end = today.startOfDay
        self.absences = Set(absences.filter { $0.kind == .absence && $0.day <= end }.map { CVDate.dayKey($0.date) }).count
        elapsed = school.filter { $0.date.startOfDay <= end }.count
        schoolDays = school.count
        let custom = customLimit.flatMap { $0 >= 0 ? $0 : nil }
        limit = custom ?? Self.defaultLimit(schoolDays: school.count)
        isCustomLimit = custom != nil
    }
}
