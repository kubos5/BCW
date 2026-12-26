import Foundation

/// Le risposte che si condividono. I nomi e il formato valgono anche per Android e web (`AGENTS.md` di BCW-android, 3.4).
enum ReadingKind: String, CaseIterable {
    /// Che cos'è un avviso dell'agenda (id dell'evento): una lettera, V verifica, C compito, E altro.
    case events
    /// I voti su argomenti vicini a quelli di una prova (id dell'evento): gli id dei voti, separati da spazi.
    case similar
    /// Che cosa chiedono le frasi in dubbio di una comunicazione (`pubId`): una lettera per frase, P C I E o "-".
    case notices

    fileprivate var limit: Int { self == .events ? 300 : 100 }
}

/// Una risposta: l'impronta (`fingerprint`) del testo letto, il giorno di cui parla e che cosa ha risposto il modello.
struct SmartReading: Equatable {
    let text: String
    let day: LocalDay
    let answer: String

    /// I voti indicati (`ReadingKind.similar`).
    var ids: Set<Int> { Set(answer.split(separator: " ").compactMap { Int($0) }) }

    init(text: String, day: LocalDay, answer: String) {
        self.text = text
        self.day = day
        self.answer = answer
    }

    fileprivate init?(_ value: JSONValue) {
        guard let parts = value.string?.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false), parts.count == 3,
              let day = LocalDay(key: String(parts[1])) else { return nil }
        self.init(text: String(parts[0]), day: day, answer: String(parts[2]))
    }

    fileprivate var json: JSONValue { .string("\(text)|\(day.key)|\(answer)") }
}

/// Ciò che un modello ha capito, per i dispositivi che un modello non ce l'hanno: viaggia con l'account BCW nella chiave
/// `smartReadings` (richiesta dell'utente). Ci sono solo lettere e id, mai i testi del registro: per questo le frasi del
/// riassunto, scritte con le parole degli avvisi, restano dove sono nate. Se il docente cambia il testo l'impronta non
/// torna più e la risposta non vale. Ciò che non si riconosce (una versione più nuova) si conserva com'è.
struct SmartReadings: Equatable {
    static let key = "smartReadings"
    /// Quanti giorni dopo il suo una risposta serve ancora.
    private static let keptDays = 30

    private let lists: [String: JSONValue]

    init() { lists = [:] }

    /// `nil` se non è un elenco di risposte.
    init?(_ value: JSONValue?) {
        guard let object = value?.object, object.values.allSatisfy({ $0.object != nil }),
              let size = try? JSONEncoder().encode(value).count, size <= 64_000 else { return nil }
        lists = object
    }

    var json: JSONValue { .object(lists) }

    func of(_ kind: ReadingKind) -> [Int: SmartReading] {
        (lists[kind.rawValue]?.object ?? [:]).reduce(into: [:]) { result, item in
            if let id = Int(item.key), let reading = SmartReading(item.value) { result[id] = reading }
        }
    }

    /// Con altre risposte e senza quelle vecchie: il documento delle impostazioni sul server ha un limite.
    func adding(_ readings: [Int: SmartReading], as kind: ReadingKind, today: LocalDay) -> SmartReadings {
        var lists = lists
        for other in ReadingKind.allCases {
            let all = other == kind ? of(other).merging(readings) { _, new in new } : of(other)
            let kept = all.filter { $0.value.day >= today - Self.keptDays }
                .sorted { ($0.value.day, $0.key) < ($1.value.day, $1.key) }.suffix(other.limit)
            if !kept.isEmpty { lists[other.rawValue] = .object(Dictionary(uniqueKeysWithValues: kept.map { (String($0.key), $0.value.json) })) }
        }
        return SmartReadings(lists: lists)
    }

    private init(lists: [String: JSONValue]) { self.lists = lists }

    /// Due dispositivi possono aver risposto nello stesso momento: l'unione è risposta per risposta, non sull'intera
    /// chiave. Vale ciò che è cambiato qui dall'ultima sincronizzazione (`base`), il resto è quello del server.
    static func merge(base: JSONValue?, local: JSONValue?, remote: JSONValue?) -> JSONValue {
        func list(_ value: JSONValue?, _ kind: String) -> [String: JSONValue] { value?.object?[kind]?.object ?? [:] }
        let kinds = Set((remote?.object ?? [:]).keys).union((local?.object ?? [:]).keys)
        return .object(kinds.reduce(into: [:]) { result, kind in
            let before = list(base, kind), here = list(local, kind), there = list(remote, kind)
            result[kind] = .object(there.filter { here[$0.key] != nil || before[$0.key] != $0.value }
                .merging(here.filter { before[$0.key] != $0.value }) { _, new in new })
        })
    }

    // MARK: Lettere

    static func letter(_ kind: AgendaEvent.Kind) -> String { SmartPrompts.eventLetters.first { $0.value == kind }?.key ?? "E" }
    static func kind(_ letter: String) -> AgendaEvent.Kind? { SmartPrompts.eventLetters[letter] }

    static func letters(_ actions: [Int: NoticeAction], count: Int) -> String {
        (0..<count).map { index in SmartPrompts.noticeLetters.first { $0.value == actions[index] }?.key ?? "-" }.joined()
    }

    /// Per posizione; niente se le frasi non sono tante quante quelle lette dal modello.
    static func actions(_ letters: String, count: Int) -> [Int: NoticeAction] {
        guard letters.count == count else { return [:] }
        return Dictionary(uniqueKeysWithValues: letters.enumerated().compactMap { index, letter in SmartPrompts.noticeLetters[String(letter)].map { (index, $0) } })
    }
}
