import Foundation
import LiteRTLM
import Observation
import os
import UIKit

/// Gemma 4 E2B, il modello libero di Google (Apache 2.0), alleggerito per BCW: gli stessi pesi, ma solo con le parole
/// che servono in italiano, quindi 960 MB invece di 2,5 GB. È lo stesso file di BCW per Android e lavora tutto sul
/// dispositivo: serve soprattutto agli iPhone senza Apple Intelligence (richiesta dell'utente).
@Observable
final class GemmaModel: TextGenerator {
    enum State: Equatable {
        case missing
        /// Il download aspetta la rete, o il Wi-Fi se deve usare solo quello.
        case waiting(Double, needsWifi: Bool)
        case downloading(Double)
        /// L'utente l'ha sospeso: ciò che è arrivato resta, e si riprende da lì.
        case paused(Double)
        /// Scaricato tutto, si controlla che sia intero.
        case checking
        case ready
        case failed(String)
    }

    let id = GemmaFiles.id
    let isRemote = false

    @ObservationIgnored private let files = GemmaFiles()
    @ObservationIgnored private let onReady: () -> Void
    @ObservationIgnored private lazy var download = GemmaDownload(files: files) { [weak self] in self?.follow($0) }
    @ObservationIgnored private let activity = GemmaActivity()
    @ObservationIgnored private var checking: Task<Void, Never>?
    /// La sospensione arriva dall'attività in diretta.
    @ObservationIgnored private var pausesOutside = false

    private var current: State {
        didSet { if current != oldValue { activity.follow(current, outside: pausesOutside) } }
    }
    var state: State {
        #if DEBUG
        if let forced = Self.forcedState { return forced }
        #endif
        return current
    }

    init(onReady: @escaping () -> Void) {
        self.onReady = onReady
        current = files.isReady ? .ready : .missing
        // Un download può essere andato avanti, o finito, con BCW chiusa.
        if files.isReady {
            activity.tidy(.ready)
        } else if files.isDownloaded {
            check()
        } else if download.isActive {
            download.follow()
        } else {
            if download.bytes > 0 { current = .paused(Double(download.bytes) / Double(GemmaFiles.bytes)) }
            activity.tidy(current)
        }
        #if DEBUG
        // `-BCWGemmaActivity YES`: lo stato finto di `-BCWGemma` anche nell'attività in diretta.
        if let forced = Self.forcedState, UserDefaults.standard.bool(forKey: "BCWGemmaActivity") { activity.startSample(forced) }
        #endif
        let files = files
        Task.detached(priority: .background) { files.deleteOthers() }
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // Da qui in poi iOS può chiudere BCW quando vuole: non è colpa di Gemma.
                self?.files.clearStarts()
                self?.stop()
            }
        }
    }

    /// Servono circa 4 GB di memoria (iPhone 11 e successivi): il dispositivo ne dichiara un po' meno.
    let isSupported = ProcessInfo.processInfo.physicalMemory >= 3_500_000_000

    #if DEBUG
    /// Per le prove: `-BCWGemma missing|waiting|downloading|paused|checking|ready|failed`.
    private static let forcedState: State? = switch UserDefaults.standard.string(forKey: "BCWGemma") {
    case "missing": .missing
    case "waiting": .waiting(0.31, needsWifi: true)
    case "downloading": .downloading(0.42)
    case "paused": .paused(0.42)
    case "checking": .checking
    case "ready": .ready
    case "failed": .failed("Il modello non si scarica. Riprova.")
    default: nil
    }
    #endif

    // MARK: Scaricare

    /// Quanto è già scaricato di un download in corso, sospeso o non riuscito.
    var partialBytes: Int64 {
        switch state {
        case .downloading(let done), .waiting(let done, _), .paused(let done): Int64(done * Double(GemmaFiles.bytes))
        case .failed: download.bytes
        case .missing, .checking, .ready: 0
        }
    }

    /// Scarica, o riprende da dove era arrivato, anche con BCW chiusa. Se deve aspettare il Wi-Fi non passa mai ai dati
    /// cellulare; senza `wifiOnly` vale la scelta dell'ultima volta.
    func startDownload(wifiOnly: Bool? = nil) {
        files.clearStarts()
        activity.start()
        if files.isDownloaded { check() } else { download.start(wifiOnly: wifiOnly) }
    }

    /// "Riprendi" e "Riprova" fuori da BCW (`DeepLink.model`).
    func resumeDownload() {
        switch current {
        case .paused, .failed: startDownload()
        default: break
        }
    }

    /// Si ferma, ma ciò che è già scaricato resta.
    func pauseDownload() { download.pause() }

    /// Annulla il download: si cancella anche ciò che è già scaricato.
    func stopDownload() {
        checking?.cancel()
        download.stop()
        current = files.isReady ? .ready : .missing
    }

    /// I pulsanti dell'attività in diretta: iOS può sospendere BCW appena finisce, quindi si aspetta che sia tutto salvato.
    func perform(_ action: ModelDownloadActions.Action) async {
        switch action {
        case .pause:
            pausesOutside = true
            pauseDownload()
            await download.settle()
            pausesOutside = false
        case .stop: stopDownload()
        }
        await activity.settle()
    }

    private func follow(_ event: GemmaDownload.Event) {
        switch event {
        case .paused(let done): current = done.map(State.paused) ?? .missing
        case .progress(let done, let isMoving, let wifiOnly): current = isMoving ? .downloading(done) : .waiting(done, needsWifi: wifiOnly)
        case .finished: check()
        case .failed(let message): current = .failed(message)
        }
    }

    private func check() {
        current = .checking
        checking = Task {
            do {
                try await files.verify()
                current = .ready
                onReady()
            } catch {
                current = error is CancellationError ? .missing : .failed((error as? EngineError)?.message ?? "Il modello non si scarica. Riprova.")
            }
        }
    }

    /// iOS ha riaperto BCW in secondo piano perché il download è finito (`BCWApp`).
    func finishBackgroundDownload() async {
        await download.finishBackgroundEvents()
        await checking?.value
        await activity.settle()
    }

    /// Il modello sparisce subito, così lo si può riscaricare mentre l'ultima domanda si ferma; ciò che la libreria ne ha
    /// preparato va via quando non serve più.
    func delete() {
        stopDownload()
        files.deleteModel()
        current = .missing
        stop()
        let files = files
        enqueue { files.deleteCache() }
    }

    // MARK: Usare

    /// Una cosa alla volta: il modello risponde a una domanda e poi alla successiva.
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var engine: Engine?
    /// Il contesto con cui è partito: cambiandolo nel menu di debug si riparte.
    @ObservationIgnored private var loadedContext = 0
    @ObservationIgnored private var idle: Task<Void, Never>?
    /// Le domande in corso o in coda, da annullare quando serve la memoria.
    @ObservationIgnored private var questions: [UUID: Task<String, Error>] = [:]
    /// Il modello è in memoria.
    private(set) var isLoaded = false

    @discardableResult
    private func enqueue(_ work: @escaping () async -> Void) -> Task<Void, Never> {
        let previous = last
        let task = Task(priority: .utility) {
            await previous?.value
            await work()
        }
        last = task
        return task
    }

    func generate(_ prompt: String, maximumTokens: Int) async throws -> String {
        guard state == .ready else { throw EngineError("Gemma non è ancora scaricato.") }
        idle?.cancel()
        let previous = last
        let question = Task(priority: .utility) {
            await previous?.value
            try Task.checkCancellation()
            return try await answer(prompt, maximumTokens: maximumTokens)
        }
        last = Task { _ = await question.result }
        let key = UUID()
        questions[key] = question
        defer {
            questions[key] = nil
            unloadWhenIdle()
        }
        return try await withTaskCancellationHandler { try await question.value } onCancel: { question.cancel() }
    }

    private func answer(_ prompt: String, maximumTokens: Int) async throws -> String {
        // Se la libreria si blocca, o iOS chiude BCW per la memoria, succederebbe di nuovo a ogni apertura.
        guard files.starts < 2 else {
            throw EngineError("Gemma ha fatto chiudere BCW due volte mentre partiva, e ora è fermo. Per riprovare sceglilo di nuovo.")
        }
        let tuning = SmartDebug.tuning
        // Se si arriva in fondo, anche con un errore, BCW non si è chiusa.
        defer { files.clearStarts() }
        do {
            let engine = try await load(contextSize: tuning[.contextSize])
            let sampler = try SamplerConfig(topK: tuning[.topK], topP: Float(tuning[.topP]) / 10, temperature: Float(tuning[.temperature]) / 10)
            let session = try await engine.createSession(with: SessionConfig(samplerConfig: sampler, maxOutputTokens: maximumTokens, applyPromptTemplate: true))
            defer { session.close() }
            return try await withTaskCancellationHandler { try await session.generateContent([.text(prompt)]) } onCancel: { try? session.cancel() }
        } catch {
            if Task.isCancelled { throw CancellationError() }
            unload()
            throw error as? EngineError ?? EngineError("Gemma non parte su questo dispositivo.")
        }
    }

    private func load(contextSize: Int) async throws -> Engine {
        if let engine, loadedContext == contextSize { return engine }
        unload()
        #if !targetEnvironment(simulator)
        // I pesi si leggono dal file e iOS li può togliere dalla memoria; il resto no.
        guard os_proc_available_memory() >= 800_000_000 else { throw EngineError("C'è poca memoria libera: Gemma riproverà più tardi.") }
        #endif
        files.addStart()
        try? FileManager.default.createDirectory(at: files.cache, withIntermediateDirectories: true)
        // Il processore e non la GPU: usa meno della metà della memoria (circa 600 MB invece di 1,4 GB).
        let engine = Engine(engineConfig: try EngineConfig(modelPath: files.model.path(percentEncoded: false), backend: .cpu(), maxNumTokens: contextSize,
                                                           cacheDir: files.cache.path(percentEncoded: false)))
        try await engine.initialize()
        self.engine = engine
        loadedContext = contextSize
        isLoaded = true
        return engine
    }

    /// L'utente lo sceglie di nuovo: si riprova anche se l'ultima volta è andata male.
    func forgetFailures() { files.clearStarts() }

    /// Occupa centinaia di megabyte: dopo un po' senza domande si libera.
    private func unloadWhenIdle() {
        idle?.cancel()
        guard questions.isEmpty else { return }
        idle = Task {
            try? await Task.sleep(for: .seconds(SmartDebug.tuning[.idle]))
            if !Task.isCancelled { enqueue { [self] in unload() } }
        }
    }

    /// Serve la memoria, o BCW va in secondo piano, dove iOS la ferma: `SmartAssistant` richiede dopo ciò che manca.
    func stop() {
        for question in questions.values { question.cancel() }
        guard isLoaded || !questions.isEmpty else { return }
        enqueue { [self] in unload() }
    }

    private func unload() {
        engine = nil
        loadedContext = 0
        isLoaded = false
    }
}
