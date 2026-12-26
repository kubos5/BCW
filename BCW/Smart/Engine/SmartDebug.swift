import Foundation
import Observation

#if APPSTORE
/// Nella build dell'App Store non c'è il menu di debug: domande e parametri sono quelli di serie.
enum SmartDebug {
    static let tuning = SmartTuning()
    static func record(_ task: SmartTask?, engine: String, prompt: String, answer: String?, error: String?, duration: TimeInterval) {}
}
#else
/// Impostazioni › Debug › Modello (richiesta dell'utente, 4.2): le domande al modello, i parametri e ciò che vede si
/// cambiano da qui e restano salvati, come le altre prove, finché non si tolgono. Le ultime domande con la loro risposta
/// restano solo in memoria e solo se il menu di debug si vede: dentro ci sono i testi del registro.
enum SmartDebug {
    struct Question: Identifiable {
        let id: Int
        let date = Date.now
        let task: SmartTask?
        let engine: String
        let prompt: String
        let answer: String?
        let error: String?
        let duration: TimeInterval
    }

    @Observable final class Storage {
        var tuning = SmartTuning()
        /// Le ultime domande, dalla più recente.
        var questions: [Question] = []
        @ObservationIgnored var asked = 0
    }

    private static let tuningKey = "debug.smartTuning"
    private static let maximumQuestions = 40
    private static let storage: Storage = {
        let storage = Storage()
        if let data = UserDefaults.standard.data(forKey: tuningKey), let saved = decode(data) { storage.tuning = saved }
        return storage
    }()

    static var questions: [Question] { storage.questions }

    static var tuning: SmartTuning {
        get { storage.tuning }
        set {
            storage.tuning = newValue
            UserDefaults.standard.set(newValue.isDefault ? nil : encode(newValue), forKey: tuningKey)
        }
    }

    // Tornando al valore di serie la voce sparisce: `isDefault` dice se c'è ancora qualcosa di cambiato.
    static func set(_ prompt: String, for task: SmartTask) { tuning.prompts[task] = prompt == task.prompt ? nil : prompt }
    static func set(maximumTokens: Int, for task: SmartTask) { tuning.tokens[task] = maximumTokens == task.maximumTokens ? nil : maximumTokens }
    static func set(_ number: Int, for value: SmartValue) {
        let number = min(max(number, value.range.lowerBound), value.range.upperBound)
        tuning.values[value] = number == value.defaultValue ? nil : number
    }
    static func set(_ isShown: Bool, for detail: SmartDetail) { tuning.details[detail] = isShown == detail.isDefault ? nil : isShown }
    static func set(isOn: Bool, for task: SmartTask) {
        if isOn { tuning.off.remove(task) } else { tuning.off.insert(task) }
    }

    /// Una domanda torna com'era: testo, risposta, dati e limiti.
    static func restore(_ task: SmartTask) {
        var copy = tuning
        copy.prompts[task] = nil
        copy.tokens[task] = nil
        copy.values = copy.values.filter { !$0.key.tasks.contains(task) }
        copy.details = copy.details.filter { $0.key.task != task }
        copy.off.remove(task)
        tuning = copy
    }

    static func isChanged(_ task: SmartTask) -> Bool {
        let tuning = tuning
        return tuning.prompts[task] != nil || tuning.tokens[task] != nil || tuning.off.contains(task)
            || tuning.values.keys.contains { $0.tasks.contains(task) } || tuning.details.keys.contains { $0.task == task }
    }

    static func reset() { tuning = SmartTuning() }

    static func record(_ task: SmartTask?, engine: String, prompt: String, answer: String?, error: String?, duration: TimeInterval) {
        guard DebugOverrides.shared.menuVisible else { return }
        storage.asked += 1
        storage.questions.insert(Question(id: storage.asked, task: task, engine: engine, prompt: prompt, answer: answer, error: error, duration: duration), at: 0)
        if storage.questions.count > maximumQuestions { storage.questions.removeLast(storage.questions.count - maximumQuestions) }
    }

    static func clearQuestions() { storage.questions = [] }

    // MARK: Salvataggio

    /// Nomi al posto dei casi: ciò che una versione nuova di BCW non conosce più si salta.
    private struct Saved: Codable {
        var prompts: [String: String]?
        var tokens: [String: Int]?
        var values: [String: Int]?
        var details: [String: Bool]?
        var off: [String]?
    }

    static func encode(_ tuning: SmartTuning) -> Data? {
        func named<Key: RawRepresentable<String>, Value>(_ map: [Key: Value]) -> [String: Value] { Dictionary(uniqueKeysWithValues: map.map { ($0.key.rawValue, $0.value) }) }
        return try? JSONEncoder().encode(Saved(prompts: named(tuning.prompts), tokens: named(tuning.tokens), values: named(tuning.values), details: named(tuning.details),
                                               off: tuning.off.map(\.rawValue).sorted()))
    }

    static func decode(_ data: Data) -> SmartTuning? {
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        func known<Key: RawRepresentable<String> & Hashable, Value>(_ map: [String: Value]?) -> [Key: Value] {
            Dictionary(uniqueKeysWithValues: (map ?? [:]).compactMap { name, value in Key(rawValue: name).map { ($0, value) } })
        }
        return SmartTuning(prompts: known(saved.prompts), tokens: known(saved.tokens), values: known(saved.values), details: known(saved.details),
                           off: Set((saved.off ?? []).compactMap(SmartTask.init(rawValue:))))
    }
}
#endif
