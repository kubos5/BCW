import Foundation

// MARK: - Giustificazioni online ("libretto web")
//
// Un genitore può giustificare assenze, ritardi e uscite anche online, se la scuola l'ha attivato
// (richiesta dell'utente, 4.1). Percorsi e campi sono quelli del sito di Classeviva (documentati da
// open-viva/endpoints e da BetterViva): la configurazione in `absences/librettowebconf`, l'invio con una
// POST JSON su `absences/librettoweb`. Lo stato arriva con le assenze: `webJustifStatus` 1 = in attesa
// che la scuola approvi, -1 = respinta. Non provato con un account genitore vero: solo con la demo.

/// Configurazione della scuola per le giustificazioni online.
struct JustificationConfig: Decodable {
    struct Causal: Decodable, Hashable, Identifiable {
        let code: String
        let title: String
        var id: String { code }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            code = c.string("code") ?? c.string("usercode") ?? ""
            title = (c.string("longdesc") ?? c.string("desc") ?? c.string("shortdesc") ?? c.string("description") ?? code)
                .sentenceCased
        }
    }

    /// Una voce di "Altre informazioni" (caselle da spuntare).
    struct OtherInfo: Decodable, Hashable, Identifiable {
        let id: Int
        let title: String

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            id = c.int("id") ?? -1
            title = c.string("desc") ?? c.string("description") ?? c.string("label") ?? ""
        }
    }

    let absences: Bool
    let lates: Bool
    let exits: Bool
    /// Giorni dopo i quali un evento non si giustifica più (99 = nessun limite).
    let absenceDays: Int?
    let lateDays: Int?
    let exitDays: Int?
    /// Durata massima di un'assenza da giustificare in una volta.
    let maxPeriodDays: Int
    let causals: [Causal]
    let otherInfo: [OtherInfo]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        absences = c.bool("enableJustA")
        lates = c.bool("enableJustR")
        exits = c.bool("enableJustU")
        absenceDays = c.int("numDaysStopA")
        lateDays = c.int("numDaysStopR")
        exitDays = c.int("numDaysStopU")
        maxPeriodDays = max(1, c.int("maxPeriodDays") ?? 15)
        causals = c.array("causals", of: Causal.self).filter { !$0.code.isEmpty }
        otherInfo = c.array("otherInfo", of: OtherInfo.self).filter { $0.id >= 0 && !$0.title.isEmpty }
    }

    /// L'evento si può giustificare online: il suo tipo è attivo e non è passato troppo tempo.
    func allows(_ event: AbsenceEvent, today: Date = Date()) -> Bool {
        guard !event.isJustified, !event.isAwaitingApproval, !causals.isEmpty else { return false }
        let (enabled, limit) = switch event.kind {
        case .absence: (absences, absenceDays)
        case .late, .shortLate: (lates, lateDays)
        case .earlyExit: (exits, exitDays)
        }
        guard enabled else { return false }
        guard let limit, limit < 99 else { return true }
        let days = CVDate.calendar.dateComponents([.day], from: event.date.startOfDay, to: today.startOfDay).day ?? 0
        return days <= limit
    }
}

/// Giustificazione da inviare (`absences/librettoweb`). I campi vuoti non si mandano.
struct JustificationRequest: Encodable {
    struct InfoID: Encodable { let id: Int }

    /// 0 = assenza, 1 = ritardo, 2 = uscita.
    var evtType: Int
    var causalCode: String
    /// "AAAA-MM-GG"; per ritardi e uscite inizio e fine sono lo stesso giorno.
    var dateStart: String
    var dateEnd: String
    /// "HH:MM", solo per ritardi e uscite.
    var time: String?
    var reason: String
    /// Chi accompagna, solo per le uscite.
    var pickup: String?
    /// Ora di lezione dell'evento, se c'è.
    var hPos: Int?
    var otherInfo: [InfoID]
}

extension AbsenceEvent {
    /// Giustificata online, in attesa che la scuola approvi.
    var isAwaitingApproval: Bool { !isJustified && webStatus == 1 }
    /// Giustificazione respinta dalla scuola (si può rimandare).
    var isRejected: Bool { !isJustified && webStatus == -1 }

    /// Tipo per le giustificazioni online: 0 = assenza, 1 = ritardo, 2 = uscita.
    var justificationType: Int {
        switch kind {
        case .absence: 0
        case .late, .shortLate: 1
        case .earlyExit: 2
        }
    }
}
