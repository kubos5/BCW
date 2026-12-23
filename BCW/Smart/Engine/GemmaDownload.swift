import Foundation
import Network

/// Il download di Gemma. Lo fa iOS, anche con BCW chiusa: riprende da dove era arrivato se manca la rete e, quando ha
/// finito, riapre BCW in secondo piano.
final class GemmaDownload: NSObject {
    enum Event {
        /// La parte già scaricata. `isMoving`: `false` se aspetta la rete (o il Wi-Fi, se deve usare solo quello).
        case progress(Double, isMoving: Bool, wifiOnly: Bool)
        /// Il file è in `GemmaFiles.part`, da controllare.
        case finished
        case failed(String)
    }

    static let sessionID = "com.bcw.app.gemma"
    /// C'è un download da seguire: resta salvato perché può andare avanti, o finire, con BCW chiusa.
    private static let activeKey = "gemmaDownloadWifiOnly"
    /// La parte già scaricata di un download interrotto e la rete che usava.
    private static let partialKey = "gemmaPartial"
    private static let partialWifiKey = "gemmaPartialWifiOnly"

    private let files: GemmaFiles
    private let onEvent: (Event) -> Void
    private let defaults = UserDefaults.standard
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var fraction = 0.0
    private var network: NWPathMonitor?
    private var isReachable = true
    /// Il download di adesso è la ripresa di uno di prima: se il server non la vuole più si riparte da capo.
    private var isResumed = false
    private var backgroundEvents: CheckedContinuation<Void, Never>?

    init(files: GemmaFiles, onEvent: @escaping (Event) -> Void) {
        self.files = files
        self.onEvent = onEvent
    }

    private(set) var isActive: Bool {
        get { defaults.object(forKey: Self.activeKey) != nil }
        set { if !newValue { defaults.removeObject(forKey: Self.activeKey) } }
    }
    private var isWifiOnly: Bool { defaults.bool(forKey: Self.activeKey) }
    /// Quanto è già scaricato di un download fermato.
    var partial: Double { files.resumeData == nil ? 0 : defaults.double(forKey: Self.partialKey) }

    // MARK: Comandi

    func start(wifiOnly: Bool) {
        task?.cancel()
        task = nil
        do { try files.prepareFolder() } catch { return fail("Non riesco a salvare il modello.") }
        guard files.hasSpace else { return fail("Non c'è abbastanza spazio: servono circa 1,9 GB liberi.") }
        defaults.set(wifiOnly, forKey: Self.activeKey)
        let session = connect()
        // Una ripresa usa la rete scelta quando era cominciata.
        if let data = files.resumeData, defaults.bool(forKey: Self.partialWifiKey) == wifiOnly {
            isResumed = true
            fraction = partial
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
        fraction = 0
        var request = URLRequest(url: GemmaFiles.url)
        // Con "Solo Wi-Fi" non va bene nemmeno l'hotspot di un altro telefono.
        request.allowsCellularAccess = !isWifiOnly
        request.allowsExpensiveNetworkAccess = !isWifiOnly
        request.allowsConstrainedNetworkAccess = !isWifiOnly
        task = session.downloadTask(with: request)
    }

    /// Si ferma, ma ciò che è già scaricato resta per la prossima volta.
    func cancel() {
        guard isActive else { return }
        let (stopped, wifiOnly, fraction) = (task, isWifiOnly, fraction)
        end()
        guard let stopped else { return }
        Task {
            let data = await stopped.cancelByProducingResumeData()
            // Nel frattempo può essere ripartito.
            if !isActive { keep(data, fraction: fraction, wifiOnly: wifiOnly) }
        }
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
            fraction = Double(running.countOfBytesReceived) / Double(GemmaFiles.bytes)
            report()
        }
    }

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
        if let session { return session }
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        configuration.sessionSendsLaunchEvents = true
        // Sulla coda principale: i metodi del delegato cambiano lo stato che si vede.
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        self.session = session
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
        onEvent(.progress(min(max(fraction, 0), 1), isMoving: isReachable, wifiOnly: isWifiOnly))
    }

    private func keep(_ data: Data?, fraction: Double, wifiOnly: Bool) {
        guard let data else { return }
        files.setResumeData(data)
        defaults.set(fraction, forKey: Self.partialKey)
        defaults.set(wifiOnly, forKey: Self.partialWifiKey)
    }

    private func end() {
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

    private func received(_ bytes: Int64) {
        fraction = Double(bytes) / Double(GemmaFiles.bytes)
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
        keep(error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data, fraction: fraction, wifiOnly: isWifiOnly)
        // Non l'ha fermato l'utente (`cancel` lo toglie prima): BCW è stata chiusa dal selettore delle app.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return start(wifiOnly: isWifiOnly) }
        fail(error.code == NSURLErrorCannotWriteToFile || error.domain == NSPOSIXErrorDomain ? "Non riesco a salvare il modello." : "Il modello non si scarica. Riprova.")
    }
}

// iOS chiama questi metodi sulla coda principale (`connect`).
extension GemmaDownload: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated { if isCurrent(downloadTask) { received(totalBytesWritten) } }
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
