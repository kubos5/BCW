import Foundation

/// Le funzioni intelligenti che si accendono e si spengono in Impostazioni › Funzioni intelligenti, con il nome
/// che hanno nelle impostazioni sincronizzate (lo stesso di BCW per Android).
enum SmartFeature: String, CaseIterable, Identifiable {
    /// Verifiche segnate come eventi, materie mancanti e spostamenti (`SmartAgenda`).
    case events = "smartEvents"
    /// Il riassunto della giornata in cima alla Dashboard.
    case summary = "smartSummary"
    /// "Cosa studiare" e il piano di studio.
    case study = "smartStudy"
    /// Dove sta andando la media.
    case forecast = "smartForecast"
    /// La ricerca capisce le frasi e corregge gli errori di battitura.
    case search = "smartSearch"
    /// Le scadenze e gli appuntamenti nelle circolari (i promemoria scelti restano sul dispositivo: `NoticeDates`).
    case notices = "smartNotices"

    var id: String { rawValue }
}

/// Le scelte delle funzioni intelligenti come stanno nelle impostazioni sincronizzate con l'account BCW: stesso
/// formato di BCW per Android. Ciò che non si capisce si salta.
extension JSONValue {
    /// Quante correzioni e quante verifiche con le sessioni di studio si tengono: le altre sono di mesi fa.
    static let smartLimit = 300

    // MARK: Correzioni degli eventi

    /// Id dell'evento → `{kind, day, asIs, subject}`.
    init(corrections: [Int: EventCorrection]) {
        self = .object(corrections.reduce(into: [:]) { result, item in
            var fields: [String: JSONValue] = [:]
            if let kind = item.value.kind { fields["kind"] = .string(kind.rawValue) }
            if let day = item.value.day { fields["day"] = .string(day.key) }
            if item.value.asIs { fields["asIs"] = .bool(true) }
            if let subject = item.value.subjectId { fields["subject"] = .number(Double(subject)) }
            result[String(item.key)] = .object(fields)
        })
    }

    /// `nil` se non è un elenco di correzioni.
    var corrections: [Int: EventCorrection]? {
        guard let object, object.count <= 1000 else { return nil }
        var result: [Int: EventCorrection] = [:]
        for (key, value) in object {
            guard let fields = value.object else { return nil }
            let correction = EventCorrection(kind: fields["kind"]?.string.flatMap(AgendaEvent.Kind.init(rawValue:)),
                                             day: fields["day"]?.string.flatMap(LocalDay.init(key:)),
                                             asIs: fields["asIs"]?.bool == true,
                                             subjectId: fields["subject"]?.number.flatMap { Int(exactly: $0) })
            if let id = Int(key), !correction.isEmpty { result[id] = correction }
        }
        return result
    }

    // MARK: Sessioni di studio

    /// Id della verifica → giorni in cui si è studiato.
    init(studyLog: [Int: Set<LocalDay>]) {
        self = .object(studyLog.reduce(into: [:]) { result, item in
            result[String(item.key)] = .array(item.value.sorted().map { .string($0.key) })
        })
    }

    var studyLog: [Int: Set<LocalDay>]? {
        guard let object, object.count <= 1000 else { return nil }
        var result: [Int: Set<LocalDay>] = [:]
        for (key, value) in object {
            guard let list = value.array else { return nil }
            let days = Set(list.compactMap { $0.string.flatMap(LocalDay.init(key:)) })
            if let id = Int(key), !days.isEmpty { result[id] = days }
        }
        return result
    }

    // MARK: Nomi delle materie e giorni senza studio

    /// Nome del registro, normalizzato → nome scelto. Tutto o niente, come su Android.
    var subjectNames: [String: String]? {
        guard let object, object.count <= 200 else { return nil }
        let names = object.compactMapValues(\.string).filter { (1...SubjectNames.maxLength).contains($0.value.count) }
        return names.count == object.count ? names : nil
    }

    /// Giorni della settimana, 1 = lunedì. Senza nemmeno un giorno per studiare non ci sarebbe un piano.
    var studyDaysOff: Set<Int>? {
        guard let array else { return nil }
        let days = Set(array.compactMap { $0.number.flatMap { Int(exactly: $0) } })
        return days.count < 7 && days.allSatisfy((1...7).contains) ? days : nil
    }

    // MARK: Su disco

    init?(saved data: Data?) {
        guard let data, let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        self = value
    }

    var saved: Data? { try? JSONEncoder().encode(self) }
}

extension Dictionary where Key == Int {
    /// Senza le voci più vecchie, se sono troppe: gli id di Classeviva crescono (quelli dei compiti del modulo
    /// Compiti, negativi, scendono).
    func keepingRecent(_ limit: Int = JSONValue.smartLimit) -> [Int: Value] {
        guard count > limit else { return self }
        let kept = Set(keys.sorted { abs($0) > abs($1) }.prefix(limit))
        return filter { kept.contains($0.key) }
    }
}
