import Foundation
import Observation
import UIKit

/// Come si cerca per significato con il motore scelto.
enum MeaningSearch {
    case off
    /// Mentre si scrive: tutto resta sul dispositivo.
    case automatic
    /// Solo toccando un pulsante: le parole cercate vanno a un servizio.
    case onRequest
}

extension EngineKind {
    var title: String {
        switch self {
        case .rules: "Solo regole"
        case .device: Self.onDevice
        case .cloud: "Servizio con la tua chiave"
        }
    }

    /// "Sull'iPhone" o "Sull'iPad".
    static let onDevice = WindowClass.isPad ? "Sull'iPad" : "Sull'iPhone"
}

/// Il motore scelto dall'utente, al lavoro sui dati di BCW. Aggiunge soltanto: le regole funzionano sempre, e se il
/// modello non c'è, sbaglia formato o non risponde resta ciò che dicono loro. Ciò che il modello ha già letto si salva
/// nella cache dell'account e non si chiede due volte. Senza BCW+ vale "Solo regole".
@Observable
final class SmartAssistant {
    @ObservationIgnored private weak var owner: AppModel?
    @ObservationIgnored private let defaults = UserDefaults.standard

    @ObservationIgnored private(set) lazy var apple = AppleModel { [weak self] in self?.refresh() }
    @ObservationIgnored private(set) lazy var gemma = GemmaModel { [weak self] in self?.refresh() }

    init() {
        chosen = EngineKind(rawValue: defaults.string(forKey: Self.kindKey) ?? "") ?? .rules
        preferredModel = DeviceModel(rawValue: defaults.string(forKey: Self.deviceModelKey) ?? "") ?? .apple
        cloud = CloudSettings(address: defaults.string(forKey: Self.addressKey) ?? "", model: defaults.string(forKey: Self.modelKey) ?? "",
                              key: Keychain.loadCloudModelKey() ?? "")
        consent = defaults.string(forKey: Self.consentKey)
    }

    func start(model: AppModel) {
        owner = model
        // Un download di Gemma può essere andato avanti, o finito, con BCW chiusa.
        _ = gemma
    }

    // MARK: Scelta

    /// La scelta nelle Impostazioni; quella che vale davvero è `effective`.
    private(set) var chosen: EngineKind
    var effective: EngineKind { PlusStore.shared.isUnlocked ? chosen : .rules }

    /// Il modello scelto dove il dispositivo ne ha più di uno.
    private var preferredModel: DeviceModel
    /// I modelli che questo dispositivo può usare.
    var deviceModels: [DeviceModel] {
        DeviceModel.allCases.filter { $0 == .apple ? apple.isSupported : gemma.isSupported }
    }
    /// Quello da consigliare a chi sceglie (richiesta dell'utente): Apple Intelligence dove c'è, altrimenti Gemma. `nil`:
    /// il dispositivo non ne regge nessuno.
    var recommended: DeviceModel? { deviceModels.first }
    var deviceModel: DeviceModel? { deviceModels.contains(preferredModel) ? preferredModel : deviceModels.first }

    func choose(_ model: DeviceModel) {
        preferredModel = model
        defaults.set(model.rawValue, forKey: Self.deviceModelKey)
        choose(.device)
    }

    func choose(_ kind: EngineKind) {
        if kind == .device { gemma.forgetFailures() }
        chosen = kind
        defaults.set(kind.rawValue, forKey: Self.kindKey)
        failure = nil
        refresh()
    }

    // MARK: Servizio dell'utente

    private(set) var cloud: CloudSettings
    private var consent: String?
    private var neededConsent: String { "\(cloud.host) \(Self.sentVersion)" }

    /// L'utente ha accettato di mandare i testi a questo servizio; si chiede di nuovo cambiando indirizzo o se BCW
    /// comincia a mandare altro (`sentVersion`).
    var hasConsent: Bool { cloud.isComplete && consent == neededConsent }

    func saveCloud(_ settings: CloudSettings) {
        cloud = settings.trimmed
        Keychain.saveCloudModelKey(cloud.key)
        defaults.set(cloud.address, forKey: Self.addressKey)
        defaults.set(cloud.model, forKey: Self.modelKey)
        failure = nil
    }

    func acceptCloud() {
        consent = neededConsent
        defaults.set(consent, forKey: Self.consentKey)
        choose(.cloud)
    }

    func deleteCloud() {
        cloud = CloudSettings()
        consent = nil
        Keychain.saveCloudModelKey(nil)
        for key in [Self.addressKey, Self.modelKey, Self.consentKey] { defaults.removeObject(forKey: key) }
        if chosen == .cloud { choose(.rules) }
    }

    /// Una domanda di prova, per sapere se indirizzo, modello e chiave vanno bene.
    func testCloud() async throws {
        let answer = try await CloudModel(cloud).generate(SmartPrompts.classify(["Verifica di storia sul Risorgimento"]), maximumTokens: 200)
        guard !SmartPrompts.readClasses(answer, count: 1).isEmpty else {
            throw EngineError("Il servizio risponde, ma questo modello non segue le istruzioni: provane un altro.")
        }
        failure = nil
    }

    // MARK: Motore al lavoro

    /// Il motore scelto, se è pronto. Finché non lo è può lavorare l'altro modello del dispositivo.
    private var generator: TextGenerator? {
        switch effective {
        case .rules: nil
        case .device: deviceModel.flatMap(readyModel) ?? deviceModels.lazy.compactMap { self.readyModel($0) }.first
        case .cloud: hasConsent ? CloudModel(cloud) : nil
        }
    }

    private func readyModel(_ model: DeviceModel) -> TextGenerator? {
        switch model {
        case .apple: apple.state == .ready ? apple : nil
        case .gemma: gemma.state == .ready ? gemma : nil
        }
    }

    private var tuning: SmartTuning { SmartDebug.tuning }
    /// Il motore per una domanda, se non è spenta nel menu di debug.
    private func generator(for task: SmartTask) -> TextGenerator? { tuning.off.contains(task) ? nil : generator }

    /// C'è un modello che scrive: può proporre i nomi delle materie e ricavare l'orario.
    var canWrite: Bool { generator != nil }

    var meaningSearch: MeaningSearch {
        guard owner?.preferences.uses(.search) == true, let generator = generator(for: .search) else { return .off }
        return generator.isRemote ? .onRequest : .automatic
    }

    /// Quale motore non ha risposto l'ultima volta e perché.
    private var failure: (engine: String, message: String)?
    /// L'errore di un motore, per le Impostazioni: mentre Gemma si scarica può essere quello di Apple Intelligence.
    func error(of engine: TextGenerator) -> String? { failure?.engine == engine.id ? failure?.message : nil }
    private func failed(_ error: Error) {
        guard let error = error as? EngineError, let generator else { return }
        failure = (generator.id, error.message)
    }

    /// Una domanda al motore che lavora adesso (menu di debug).
    func ask(_ task: SmartTask?, prompt: String, maximumTokens: Int) async throws -> String {
        guard let generator else { throw EngineError("Nessun modello al lavoro: sceglilo e aspetta che sia pronto.") }
        return try await ask(generator, task, prompt, maximumTokens: maximumTokens)
    }

    private func ask(_ generator: TextGenerator, _ task: SmartTask, _ prompt: String) async throws -> String {
        try await ask(generator, task, prompt, maximumTokens: tuning.maximumTokens(task))
    }

    /// Il menu di debug tiene le ultime domande con la risposta.
    private func ask(_ generator: TextGenerator, _ task: SmartTask?, _ prompt: String, maximumTokens: Int) async throws -> String {
        let start = Date.now
        func record(_ answer: String?, _ error: String?) {
            SmartDebug.record(task, engine: generator.id, prompt: prompt, answer: answer, error: error, duration: -start.timeIntervalSinceNow)
        }
        do {
            let answer = try await generator.generate(prompt, maximumTokens: maximumTokens)
            record(answer, nil)
            try Task.checkCancellation()
            return answer
        } catch let error as EngineError {
            record(nil, error.message)
            throw error
        }
    }

    /// Una domanda su più testi insieme. Se il modello non vuole parlare di uno (guerre e violenza, nei compiti di
    /// storia) o sono troppi si divide a metà, così gli altri hanno lo stesso la loro risposta.
    private func ask<Item, Answer>(about items: [Item], _ question: ([Item]) async throws -> [Int: Answer]) async throws -> [Int: Answer] {
        do {
            return try await question(items)
        } catch let error as EngineError where error.isAboutText {
            guard items.count > 1 else { return [:] }
            let half = items.count / 2
            var answers = try await ask(about: Array(items[..<half]), question)
            for (index, answer) in try await ask(about: Array(items[half...]), question) { answers[index + half] = answer }
            return answers
        }
    }

    // MARK: Lavoro in secondo piano

    @ObservationIgnored private var job: Task<Void, Never>?
    /// È rimasto qualcosa da chiedere: si riprende tornando nell'app.
    @ObservationIgnored private var hasMissing = false

    /// Rilegge con il modello ciò su cui le regole non bastano. Si chiama quando cambiano i dati o il motore.
    func refresh() {
        job?.cancel()
        hasMissing = false
        job = Task(priority: .utility) {
            do {
                try await readAgenda()
                try await describeEvents()
                try await findSimilarGrades()
                failure = nil
            } catch is CancellationError {
                return
            } catch {
                failed(error)
            }
            job = nil
        }
    }

    /// Altro account: i risultati di prima non valgono più.
    func reset() {
        job?.cancel()
        owner?.smartGuesses = [:]
        similarGrades = [:]
        phrases = [:]
        related = [:]
    }

    /// In secondo piano iOS ferma l'app: si smette e si riprende al ritorno.
    func enteredBackground() {
        guard job != nil else { return }
        job?.cancel()
        job = nil
        hasMissing = true
    }

    func becameActive() { if hasMissing { refresh() } }

    /// Senza nessuno che guarda si consumerebbe solo batteria.
    private var canWork: Bool {
        guard UIApplication.shared.applicationState == .background else { return true }
        hasMissing = true
        return false
    }

    /// Dimentica ciò che il motore di adesso ha già letto e gli chiede tutto di nuovo (menu di debug).
    func askAgain() {
        if let cache = owner?.client?.cache, let generator {
            for task in SmartTask.allCases { save(Answers(), in: cache, answersPath(task, generator)) }
        }
        related = [:]
        refresh()
    }

    // MARK: Risposte salvate

    /// Le risposte già avute, dalla più vecchia: "evento:testo" → ciò che ha detto il modello.
    private struct Answers: Codable {
        var keys: [String] = []
        var values: [String: String] = [:]

        subscript(key: String) -> String? {
            get { values[key] }
            set {
                if values[key] == nil, newValue != nil { keys.append(key) }
                values[key] = newValue
            }
        }
    }

    private func answersPath(_ task: SmartTask, _ generator: TextGenerator) -> String { "smart/\(task.cacheName)/\(generator.id)\(tuning.mark(task))" }

    private func answers(in cache: DiskCache, _ path: String) -> Answers {
        cache.load(path).flatMap { try? JSONDecoder().decode(Answers.self, from: $0) } ?? Answers()
    }

    private func save(_ answers: Answers, in cache: DiskCache, _ path: String) {
        // Solo le più recenti: quelle degli eventi passati non servono più.
        let kept = Array(answers.keys.suffix(400))
        let saved = Answers(keys: kept, values: answers.values.filter { kept.contains($0.key) })
        if let data = try? JSONEncoder().encode(saved) { cache.store(data, for: path) }
    }

    private static func key(_ event: AgendaEvent) -> String { "\(event.id):\(fingerprint(event.notes))" }

    private func isCurrent(_ session: ClassevivaClient) -> Bool { owner?.client === session }

    // MARK: Agenda

    private func readAgenda() async throws {
        guard let owner, let session = owner.client else { return }
        guard owner.preferences.uses(.events), let generator = generator(for: .events) else { return owner.smartGuesses = [:] }
        let first = LocalDay.today - tuning[.pastDays]
        let events = owner.registerAgenda.filter { $0.localDay >= first }
        let context = SmartContext(today: .today, subjects: owner.subjects, corrections: owner.preferences.eventCorrections,
                                   lessons: { owner.lessonsByDay.values.flatMap(\.self) })
        let uncertain = SmartAgenda.uncertain(events, context: context).sorted { $0.event.localDay < $1.event.localDay }.prefix(tuning[.maximumEvents])
        let path = answersPath(.events, generator)
        var answers = answers(in: session.cache, path)
        func apply() {
            guard isCurrent(session) else { return }
            owner.smartGuesses = uncertain.reduce(into: [:]) { guesses, item in
                guard let kind = answers[Self.key(item.event)].flatMap(AgendaEvent.Kind.init(rawValue:)) else { return }
                // Un avviso che non nomina una prova può essere solo un compito: una verifica deve essere scritta.
                if item.isNamed || kind == .homework { guesses[item.event.id] = kind }
            }
        }
        apply()
        let missing = uncertain.map(\.event).filter { answers[Self.key($0)] == nil }
        guard !missing.isEmpty, canWork else { return }
        for batch in missing.chunked(tuning[.batch]) {
            let kinds = try await ask(about: batch) { events in
                let prompt = SmartPrompts.classify(events.map { SmartPrompts.event($0, isRemote: generator.isRemote) })
                return SmartPrompts.readClasses(try await self.ask(generator, .events, prompt), count: events.count)
            }
            // Anche "non lo so" si ricorda, altrimenti si chiederebbe a ogni aggiornamento.
            for (index, event) in batch.enumerated() { answers[Self.key(event)] = kinds[index]?.rawValue ?? "" }
            save(answers, in: session.cache, path)
            apply()
        }
    }

    /// Come il modello racconta gli eventi che le regole non conoscono (id → frase), per il riassunto della giornata.
    private(set) var phrases: [Int: EventPhrase] = [:]

    /// Gli eventi dei prossimi giorni che le regole non sanno raccontare ("Autore in biblioteca, Aula Magna").
    private func describeEvents() async throws {
        guard let owner, let session = owner.client else { return }
        guard owner.preferences.uses(.summary), let generator = generator(for: .phrases) else { return phrases = [:] }
        let today = LocalDay.today, last = today + tuning[.phraseDays]
        let events = owner.agenda.filter {
            $0.kind == .event && $0.notice == nil && $0.smart?.change == nil && (today...last).contains($0.localDay) && !$0.notes.isEmpty && EventPhrase(notes: $0.notes) == nil
        }.sorted { $0.localDay < $1.localDay }.prefix(tuning[.maximumPhrases])
        let path = answersPath(.phrases, generator)
        var answers = answers(in: session.cache, path)
        func apply() {
            guard isCurrent(session) else { return }
            phrases = events.reduce(into: [:]) { phrases, event in
                if let answer = answers[Self.key(event)] { phrases[event.id] = EventPhrase.checked(answer, notes: event.notes) }
            }
        }
        apply()
        let missing = events.filter { answers[Self.key($0)] == nil }
        guard !missing.isEmpty, canWork else { return }
        for batch in missing.chunked(tuning[.batch]) {
            let said = try await ask(about: batch) { events in
                let notes = events.map(\.notes)
                return SmartPrompts.readPhrases(try await self.ask(generator, .phrases, SmartPrompts.phrases(notes)), notes: notes)
            }
            for (index, event) in batch.enumerated() { answers[Self.key(event)] = said[index] ?? "" }
            save(answers, in: session.cache, path)
            apply()
        }
    }

    // MARK: Materie e orario

    /// Da quante lettere il nome di una materia è troppo lungo.
    private static let longName = 16

    /// Nomi più corti per le materie che le regole non sanno accorciare (id → nome). Li decide l'utente: qui si
    /// propongono soltanto.
    func subjectNames(_ subjects: [Subject]) async -> [Int: String] {
        guard let session = owner?.client, let generator = generator(for: .subjects) else { return [:] }
        let long = subjects.filter { SubjectNames.short($0.registerName) == $0.registerName && $0.registerName.count >= Self.longName }.prefix(20)
        let names = long.map(\.registerName)
        guard !names.isEmpty else { return [:] }
        let answer = await savedAnswer(.subjects, generator, session, key: fingerprint(names.joined(separator: "\n")), length: 1500) { SmartPrompts.subjectNames(names) }
        return SmartPrompts.readSubjectNames(answer, names: names).reduce(into: [:]) { $0[long[$1.key].id] = $1.value }
    }

    /// L'orario ricavato dal modello, un giorno per volta: giorno e ora → materie. Dove non risponde decidono le
    /// ripetizioni.
    func timetable(_ lessons: [Lesson]) async -> [TimetableGenerator.Slot: [TimetableSubject]] {
        guard let generator = generator(for: .timetable) else { return [:] }
        let evidence = TimetableEvidence(lessons)
        var choices: [TimetableGenerator.Slot: [TimetableSubject]] = [:]
        for weekday in evidence.weekdays {
            do {
                let answer = try await ask(generator, .timetable, evidence.prompt(weekday))
                choices.merge(evidence.choices(weekday, answer: answer)) { a, _ in a }
            } catch let error as EngineError where error.isAboutText {
                continue
            } catch {
                failed(error)
                return [:]
            }
        }
        return choices
    }

    // MARK: Circolari

    /// Le frasi di una circolare con una data su cui le regole non sanno che dire, per posizione. Al modello vanno solo
    /// quelle frasi e il titolo; giorno, importo e testo restano quelli della circolare.
    func readNoticeDates(_ notice: Notice, doubts: [NoticeDate]) async -> [Int: NoticeAction] {
        guard let session = owner?.client, let generator = generator(for: .notices) else { return [:] }
        let sentences = doubts.map(\.quote)
        let answer = await savedAnswer(.notices, generator, session, key: "\(notice.id):\(fingerprint(sentences.joined(separator: "\n")))", length: 200) {
            SmartPrompts.noticeDates(title: notice.title, sentences: sentences)
        }
        return SmartPrompts.readNoticeDates(answer, count: doubts.count)
    }

    /// Una domanda che si fa una volta sola, con la risposta com'è; vuota se il modello non risponde.
    private func savedAnswer(_ task: SmartTask, _ generator: TextGenerator, _ session: ClassevivaClient, key: String, length: Int, prompt: () -> String) async -> String {
        let path = answersPath(task, generator)
        if let saved = answers(in: session.cache, path)[key] { return saved }
        func keep(_ answer: String) {
            // Si rilegge: nel frattempo può essere arrivata un'altra risposta.
            var answers = answers(in: session.cache, path)
            answers[key] = answer
            save(answers, in: session.cache, path)
        }
        do {
            let answer = String(try await ask(generator, task, prompt()).prefix(length))
            keep(answer)
            return answer
        } catch {
            // Se non vuole parlarne non cambierà idea alla prossima apertura.
            if let error = error as? EngineError, error.isAboutText { keep("") } else { failed(error) }
            return ""
        }
    }

    // MARK: Voti su argomenti simili

    /// Voti su argomenti simili a quelli di una prova (id della prova → id dei voti), secondo il modello.
    private(set) var similarGrades: [Int: Set<Int>] = [:]

    /// Quali voti già presi riguardano argomenti vicini alle prossime prove. Al modello vanno gli argomenti, mai i voti.
    private func findSimilarGrades() async throws {
        guard let owner, let session = owner.client else { return }
        guard let generator = generator(for: .similar) else { return similarGrades = [:] }
        let today = LocalDay.today, last = today + tuning[.testDays]
        let tests = owner.agenda.filter { $0.isActiveTest && (today...last).contains($0.localDay) && $0.subjectId != nil }
            .sorted { $0.localDay < $1.localDay }.prefix(tuning[.maximumTests])
        let path = answersPath(.similar, generator)
        var answers = answers(in: session.cache, path)
        var found: [Int: Set<Int>] = [:]
        for test in tests {
            let past = pastTopics(for: test)
            guard let topic = TestTopic.of(test.notes), past.count >= 2 else { continue }
            let key = "\(test.id):\(fingerprint(topic + past.map { "\($0.gradeId) \($0.topic)" }.joined(separator: ", ")))"
            if let saved = answers[key] {
                found[test.id] = Set(saved.split(separator: " ").compactMap { Int($0) })
            } else if canWork {
                // Un argomento di cui il modello non vuole parlare non ferma le altre verifiche.
                let answer = try await ask(about: [test]) { _ in
                    let prompt = SmartPrompts.similar(topic: topic, subject: test.subjectName ?? "", past: past.map(\.topic))
                    return [0: try await self.ask(generator, .similar, prompt)]
                }
                let near = SmartPrompts.readNumbers(answer[0] ?? "", count: past.count)
                found[test.id] = Set(near.map { past[$0].gradeId })
                answers[key] = near.sorted().map { String(past[$0].gradeId) }.joined(separator: " ")
                save(answers, in: session.cache, path)
            }
            if isCurrent(session) { similarGrades = found }
        }
        if isCurrent(session) { similarGrades = found }
    }

    /// Gli argomenti delle prove già fatte nella materia di una verifica.
    func pastTopics(for test: AgendaEvent) -> [(gradeId: Int, topic: String)] {
        let topics = (owner?.grades ?? []).filter { $0.subjectId == test.subjectId && !$0.canceled && $0.value != nil && LocalDay($0.date) < test.localDay }
            .compactMap { grade -> (gradeId: Int, topic: String)? in
                guard let topic = grade.notes ?? grade.skillDescription, TestTopic.isSearchable(topic) else { return nil }
                return (grade.id, topic)
            }
        return Array(topics.prefix(tuning[.maximumTopics]))
    }

    // MARK: Ricerca

    /// Le parole suggerite per le ultime ricerche.
    @ObservationIgnored private var related: [String: [String]] = [:]
    private static let maximumResults = 6

    /// Le cose che parlano di ciò che si cerca, anche con altre parole: le suggerisce il modello. Va insieme alla
    /// ricerca per parole, non al suo posto.
    func related(to query: SmartQuery, in index: SearchIndex) async throws -> [SearchDoc] {
        let text = query.meaning
        guard !text.isEmpty, query.phrase == nil, let generator = generator(for: .search) else { return [] }
        let key = text + tuning.mark(.search)
        let words: [String]
        if let known = related[key] {
            words = known
        } else {
            words = SmartPrompts.readRelated(try await ask(generator, .search, SmartPrompts.related(text)), query: text)
            related[key] = words
        }
        // Lo stesso argomento scritto in dieci lezioni vale un risultato: il primo.
        var seen: Set<String> = []
        let found = index.byAnyWord(query, words: words, limit: Self.maximumResults * 4).filter { seen.insert("\($0.kind) \(SmartText.words($0.content).joined(separator: " "))").inserted }
        return Array(found.prefix(Self.maximumResults))
    }

    // MARK: Chiavi

    private static let kindKey = "smartEngine"
    private static let deviceModelKey = "smartDeviceModel"
    private static let addressKey = "smartCloudAddress"
    private static let modelKey = "smartCloudModel"
    private static let consentKey = "smartCloudConsent"
    /// Cresce quando cambia l'elenco di ciò che esce dal dispositivo (`CloudSetupSheet`). 2: materie e orario.
    private static let sentVersion = 2
}

private extension Collection {
    /// A gruppi di `size`, l'ultimo con quelli che restano.
    func chunked(_ size: Int) -> [[Element]] {
        var chunks: [[Element]] = []
        var start = startIndex
        while start != endIndex {
            let end = index(start, offsetBy: size, limitedBy: endIndex) ?? endIndex
            chunks.append(Array(self[start..<end]))
            start = end
        }
        return chunks
    }
}
