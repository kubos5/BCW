import Foundation
import Network

/// Il download di Gemma. Lo fa iOS, anche con BCW chiusa: riprende da dove era arrivato se manca la rete e, quando ha
/// finito, riapre BCW in secondo piano. L'utente può sospenderlo (resta ciò che è arrivato) o fermarlo (si cancella).
final class GemmaDownload: NSObject {
    enum Event {
        /// La parte già scaricata. `isMoving`: `false` se aspetta la rete (o il Wi-Fi, se deve usare solo quello).
        case progress(Double, isMoving: Bool, wifiOnly: Bool)
        /// Sospeso, con la parte già scaricata; `nil` se non era arrivato niente da cui riprendere.
        case paused(Double?)
        /// Il file è in `GemmaFiles.part`, da controllare.
        case finished
        case failed(String)
    }

    /// Una sessione per la sola rete Wi-Fi e una per qualsiasi rete: il limite sta nella sessione e non nella richiesta,
    /// che resta scritta nei dati per riprendere. Così un download cominciato con il Wi-Fi riprende anche con i dati
    /// cellulare, da dove era arrivato.
    nonisolated static let sessionIDs = [sessionID(wifiOnly: true), sessionID(wifiOnly: false)]
    nonisolated private static func sessionID(wifiOnly: Bool) -> String { wifiOnly ? "com.bcw.app.gemma" : "com.bcw.app.gemma.cellular" }
    /// C'è un download da seguire: resta salvato perché può andare avanti, o finire, con BCW chiusa.
    private static let activeKey = "gemmaDownloadWifiOnly"
    /// La rete scelta l'ultima volta, per riprendere senza chiederla di nuovo.
    private static let networkKey = "gemmaWifiOnly"
    /// I byte già scaricati, da rileggere alla prossima apertura.
    private static let bytesKey = "gemmaDownloadedBytes"

    private let files: GemmaFiles
    private let onEvent: (Event) -> Void
    private let defaults = UserDefaults.standard
    private var sessions: [Bool: URLSession] = [:]
    private var task: URLSessionDownloadTask?
    private var received: Int64 {
        didSet { if received < oldValue || received / 5_000_000 != oldValue / 5_000_000 { defaults.set(Int(received), forKey: Self.bytesKey) } }
    }
    private var network: NWPathMonitor?
    private var isReachable = true
    /// Il download di adesso è la ripresa di uno di prima: se il server non la vuole più si riparte da capo.
    private var isResumed = false
    /// Ciò con cui è ripartito il download di adesso: se si sospende prima che arrivi altro, vale ancora.
    private var resumedFrom: Data?
    /// Una sospensione in corso: iOS ci mette un attimo a dare ciò che serve per riprendere, e chi riprende l'aspetta.
    private var pausing: Task<Void, Never>?
    /// L'utente ha fermato il download mentre si sospendeva: non resta niente.
    private var isDiscarded = false
    private var backgroundEvents: CheckedContinuation<Void, Never>?

    init(files: GemmaFiles, onEvent: @escaping (Event) -> Void) {
        self.files = files
        self.onEvent = onEvent
        received = Int64(defaults.integer(forKey: Self.bytesKey))
        super.init()
    }

    private(set) var isActive: Bool {
        get { defaults.object(forKey: Self.activeKey) != nil }
        set { if !newValue { defaults.removeObject(forKey: Self.activeKey) } }
    }
    private var isWifiOnly: Bool { defaults.bool(forKey: Self.activeKey) }
    /// Quanto è arrivato: del download in corso, o di quello sospeso o interrotto.
    var bytes: Int64 { isActive || files.hasResumeData ? received : 0 }

    // MARK: Comandi

    /// Scarica, o riprende da dove era arrivato. Se deve aspettare il Wi-Fi non passa mai ai dati cellulare; senza
    /// `wifiOnly` vale la scelta dell'ultima volta.
    func start(wifiOnly: Bool? = nil) {
        let wifiOnly = wifiOnly ?? defaults.object(forKey: Self.networkKey) as? Bool ?? true
        defaults.set(wifiOnly, forKey: Self.networkKey)
        guard let pausing else { return begin(wifiOnly: wifiOnly) }
        defaults.set(wifiOnly, forKey: Self.activeKey)
        report()
        Task {
            await pausing.value
            if isActive, task == nil { begin(wifiOnly: wifiOnly) }
        }
    }

    private func begin(wifiOnly: Bool) {
        task?.cancel()
        task = nil
        do { try files.prepareFolder() } catch { return fail("Non riesco a salvare il modello.") }
        guard files.hasSpace else { return fail("Non c'è abbastanza spazio: servono circa 1,9 GB liberi.") }
        defaults.set(wifiOnly, forKey: Self.activeKey)
        let session = connect()
        if received > 0, let data = files.resumeData {
            isResumed = true
            resumedFrom = data
            task = session.downloadTask(withResumeData: data)
        } else {
            startOver(in: session)
        }
        files.setResumeData(nil)
        task?.resume()
        watchNetwork()
        report()
    }

    private func startOver(in session: URLSession) {
        isResumed = false
        resumedFrom = nil
        received = 0
        task = session.downloadTask(with: GemmaFiles.url)
    }

    /// Si ferma e tiene ciò che è arrivato.
    func pause() {
        guard isActive else { return }
        let (current, resumedFrom) = (task, resumedFrom)
        end()
        onEvent(.paused(received > 0 ? Self.fraction(received) : nil))
        // Ripreso e sospeso di nuovo prima che iOS rispondesse: ci pensa già la sospensione di prima.
        guard pausing == nil else { return }
        isDiscarded = false
        pausing = Task {
            var stopped = current
            if stopped == nil { stopped = await connect().allTasks.first as? URLSessionDownloadTask }
            let data = await stopped?.cancelByProducingResumeData() ?? resumedFrom
            pausing = nil
            guard !isDiscarded else { return }
            files.setResumeData(data)
            // Con BCW sospesa da iOS i progressi non arrivavano: quanto è arrivato davvero si sa solo adesso.
            if let stopped { received = max(received, stopped.countOfBytesReceived) }
            // `nil`: non era arrivato niente, o iOS non sa riprenderlo.
            if !isActive { onEvent(.paused(bytes > 0 ? Self.fraction(bytes) : nil)) }
        }
    }

    /// Annulla il download: si cancella anche ciò che è arrivato.
    func stop() {
        let wasActive = isActive
        let current = task
        isDiscarded = true
        end()
        files.setResumeData(nil)
        received = 0
        current?.cancel()
        // Appena aperta BCW può non aver ancora ritrovato il download da fermare.
        guard wasActive, current == nil, pausing == nil else { return }
        Task { for other in await connect().allTasks where other != task { other.cancel() } }
    }

    /// Riprende a seguire un download cominciato con un'altra apertura di BCW.
    func follow() {
        guard isActive else { return }
        let session = connect()
        watchNetwork()
        report()
        Task {
            var running = await session.allTasks
            if running.isEmpty {
                // Prima iOS racconta com'è andato quello di prima (finito, o interrotto chiudendo BCW dal selettore delle app).
                try? await Task.sleep(for: .seconds(2))
                running = await session.allTasks
            }
            guard isActive, task == nil else { return }
            guard let running = running.first as? URLSessionDownloadTask else { return start(wifiOnly: isWifiOnly) }
            task = running
            arrived(max(received, running.countOfBytesReceived))
        }
    }

    /// Aspetta che una sospensione appena chiesta sia salvata (dai pulsanti dell'attività in diretta, con BCW che subito dopo
    /// iOS può fermare).
    func settle() async { await pausing?.value }

    /// iOS ha riaperto BCW in secondo piano perché il download è finito: aspetta che abbia raccontato tutto.
    func finishBackgroundEvents() async {
        guard isActive else { return }
        _ = connect()
        await withCheckedContinuation { continuation in
            backgroundEvents?.resume()
            backgroundEvents = continuation
        }
    }

    // MARK: Stato

    private func connect() -> URLSession {
        // Fermato il download vale ancora la rete che usava.
        let wifiOnly = isActive ? isWifiOnly : defaults.object(forKey: Self.networkKey) as? Bool ?? true
        if let session = sessions[wifiOnly] { return session }
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionID(wifiOnly: wifiOnly))
        configuration.sessionSendsLaunchEvents = true
        // Con "Solo Wi-Fi" non va bene nemmeno l'hotspot di un altro telefono.
        configuration.allowsCellularAccess = !wifiOnly
        configuration.allowsExpensiveNetworkAccess = !wifiOnly
        configuration.allowsConstrainedNetworkAccess = !wifiOnly
        // Sulla coda principale: i metodi del delegato cambiano lo stato che si vede.
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        sessions[wifiOnly] = session
        return session
    }

    private func watchNetwork() {
        guard network == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isReachable = path.status == .satisfied && !(self.isWifiOnly && (path.isExpensive || path.isConstrained))
                self.report()
            }
        }
        monitor.start(queue: .main)
        network = monitor
    }

    private func report() {
        guard isActive else { return }
        onEvent(.progress(Self.fraction(received), isMoving: isReachable, wifiOnly: isWifiOnly))
    }

    private static func fraction(_ bytes: Int64) -> Double { min(max(Double(bytes) / Double(GemmaFiles.bytes), 0), 1) }

    private func end() {
        defaults.set(Int(received), forKey: Self.bytesKey)
        task = nil
        network?.cancel()
        network = nil
        isActive = false
    }

    private func fail(_ message: String) {
        end()
        onEvent(.failed(message))
    }

    /// Un download di prima, sostituito o fermato, non conta più.
    private func isCurrent(_ other: URLSessionTask) -> Bool { isActive && (task == nil || task == other) }

    private func arrived(_ bytes: Int64) {
        received = bytes
        isReachable = true
        report()
    }

    private func finished(at location: URL, status: Int, in session: URLSession) {
        guard (200..<300).contains(status) else {
            // L'indirizzo da cui arriva davvero il file scade: un download ripreso tardi si rifà da capo.
            guard isResumed else { return fail("Il modello non si scarica (errore \(status)). Riprova più tardi.") }
            startOver(in: session)
            task?.resume()
            return report()
        }
        // Il file va spostato subito: finito il metodo del delegato iOS lo cancella.
        do {
            try files.prepareFolder()
            try? FileManager.default.removeItem(at: files.part)
            try FileManager.default.moveItem(at: location, to: files.part)
        } catch {
            return fail("Non riesco a salvare il modello.")
        }
        end()
        onEvent(.finished)
    }

    private func stopped(_ error: NSError) {
        if let data = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { files.setResumeData(data) }
        // Non l'ha fermato l'utente (`pause` e `stop` lo tolgono prima): BCW è stata chiusa dal selettore delle app.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return start(wifiOnly: isWifiOnly) }
        fail(error.code == NSURLErrorCannotWriteToFile || error.domain == NSPOSIXErrorDomain ? "Non riesco a salvare il modello." : "Il modello non si scarica. Riprova.")
    }
}

// iOS chiama questi metodi sulla coda principale (`connect`).
extension GemmaDownload: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated { if isCurrent(downloadTask) { arrived(totalBytesWritten) } }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didResumeAtOffset fileOffset: Int64, expectedTotalBytes: Int64) {
        MainActor.assumeIsolated { if isCurrent(downloadTask) { arrived(fileOffset) } }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        MainActor.assumeIsolated { if isCurrent(downloadTask) { finished(at: location, status: status, in: session) } }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        MainActor.assumeIsolated { if isCurrent(task) { stopped(error as NSError) } }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            backgroundEvents?.resume()
            backgroundEvents = nil
        }
    }
}
