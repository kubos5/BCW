import CryptoKit
import Foundation

/// I file di Gemma sul dispositivo: il modello, ciò che la libreria ne prepara e i resti di un download interrotto.
nonisolated struct GemmaFiles: Sendable {
    /// Distingue anche le risposte salvate: cambiando modello si chiede di nuovo.
    static let id = "gemma-4-bcw-1"
    static let bytes: Int64 = 960_315_392
    /// Quanto occupa in più dopo il primo avvio (`cache`).
    static let cacheBytes: Int64 = 710_000_000
    private static let sha256 = "11d3b6aa8e52044b48dec4c38951f6ade78c6fa25d46cefa9d0c61a36ba34bc9"
    /// Una versione precisa del file, non "l'ultima". Un file nuovo vuole anche un `id` nuovo, così quello vecchio si cancella.
    static let url = URL(string: "https://huggingface.co/kubos5/bcw-gemma-4/resolve/2bc4a61a71f15220d855e5b24dadebcaea3cb2b6/\(id).litertlm")!

    private let folder: URL

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Models", directoryHint: .isDirectory)) { self.folder = folder }

    private func file(_ suffix: String) -> URL { folder.appending(path: "\(Self.id).\(suffix)") }

    var model: URL { file("litertlm") }
    /// Scaricato tutto, ma ancora da controllare.
    var part: URL { file("part") }
    /// I pesi preparati per il processore: li scrive la libreria la prima volta.
    var cache: URL { file("cache") }
    /// Ciò che serve a iOS per riprendere un download da dove era arrivato.
    private var resume: URL { file("resume") }
    /// Un byte per ogni avvio non andato a buon fine.
    private var attempts: URL { file("starts") }

    private static func size(_ url: URL) -> Int64 { Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    private func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }

    var isReady: Bool { Self.size(model) == Self.bytes }
    var isDownloaded: Bool { Self.size(part) > 0 }

    var starts: Int { Int(Self.size(attempts)) }
    func addStart() { try? Data(count: starts + 1).write(to: attempts) }
    func clearStarts() { remove(attempts) }

    var hasResumeData: Bool { Self.size(resume) > 0 }
    var resumeData: Data? { try? Data(contentsOf: resume) }
    func setResumeData(_ data: Data?) {
        if let data { try? data.write(to: resume, options: .atomic) } else { remove(resume) }
    }

    /// Crea la cartella, fuori dai backup: il modello si riscarica.
    func prepareFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = folder
        try? folder.setResourceValues(values)
    }

    /// C'è posto per il modello, per ciò che la libreria prepara al primo avvio e per un po' di margine.
    var hasSpace: Bool {
        let home = URL.homeDirectory
        guard let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage else { return true }
        return free >= Self.bytes + Self.cacheBytes + 200_000_000
    }

    func deleteModel() { for file in [model, part, resume, attempts] { remove(file) } }
    func deleteCache() { remove(cache) }

    /// I modelli delle versioni di prima.
    func deleteOthers() {
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !file.lastPathComponent.hasPrefix("\(Self.id).") { remove(file) }
    }

    /// Un file rovinato o cambiato non si usa: l'impronta è quella del modello provato con BCW.
    @concurrent func verify() async throws {
        guard Self.size(part) == Self.bytes, try Self.hash(of: part) == Self.sha256 else {
            remove(part)
            throw EngineError("Il file scaricato è rovinato. Riprova.")
        }
        remove(model)
        do { try FileManager.default.moveItem(at: part, to: model) } catch { throw EngineError("Non riesco a salvare il modello.") }
    }

    private static func hash(of url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while try autoreleasepool(invoking: {
            guard let data = try file.read(upToCount: 1 << 20), !data.isEmpty else { return false }
            hash.update(data: data)
            return true
        }) { try Task.checkCancellation() }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
