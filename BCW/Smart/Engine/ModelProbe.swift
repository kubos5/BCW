#if DEBUG
import UIKit

/// Le domande di prova a un modello vero (solo sviluppo): `-BCWModelProbe apple|gemma` fa tutte quelle del file
/// `-BCWModelProbeFile` (di serie `prove-modello.json` nei Documenti di BCW) e scrive nella console, con `BCW-PROBE`,
/// risposte, risposte attese, tempi e memoria. Gemma prima si scarica, se manca. Intanto lo schermo resta acceso: a
/// schermo bloccato iOS sospende BCW.
enum ModelProbe {
    private struct Question: Decodable {
        let domanda: String
        let prompt: String
        let maxTokens: Int
        let attese: [Expected]?
    }

    /// Lettere, nomi o numeri, secondo la domanda.
    private struct Expected: Decodable {
        let text: String

        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            text = try (try? value.decode(String.self)) ?? String(value.decode(Int.self))
        }
    }

    static func runIfRequested(_ smart: SmartAssistant) async {
        let defaults = UserDefaults.standard
        guard let device = defaults.string(forKey: "BCWModelProbe").flatMap(DeviceModel.init(rawValue:)) else { return }
        let file = defaults.string(forKey: "BCWModelProbeFile").map { URL(filePath: $0) } ?? .documentsDirectory.appending(path: "prove-modello.json")
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        do {
            let questions = try JSONDecoder().decode([Question].self, from: Data(contentsOf: file))
            log("\(device.title), \(questions.count) domande, memoria \(footprint())")
            if device == .gemma { try await prepare(smart.gemma) }
            let generator: TextGenerator = device == .apple ? smart.apple : smart.gemma
            for (index, question) in questions.enumerated() {
                let start = Date.now
                let answer: String
                do { answer = try await generator.generate(question.prompt, maximumTokens: question.maxTokens) } catch { answer = "ERRORE \(error.localizedDescription)" }
                let time = String(format: "%.1f", -start.timeIntervalSinceNow)
                log("\(index + 1) \(question.domanda) \(time) s, memoria \(footprint())\nattese: \(question.attese.map { $0.map(\.text).joined(separator: " ") } ?? "libere")\n\(answer)")
            }
            log("FINE")
        } catch {
            log("ERRORE \(error.localizedDescription)")
        }
    }

    private static func prepare(_ gemma: GemmaModel) async throws {
        switch gemma.state {
        case .missing, .paused: gemma.startDownload(wifiOnly: true)
        default: break
        }
        while gemma.state != .ready {
            if case .failed(let message) = gemma.state { throw EngineError(message) }
            log("\(gemma.state)")
            try await Task.sleep(for: .seconds(10))
        }
    }

    private static func log(_ text: String) { print("BCW-PROBE \(text)") }

    /// La memoria per cui iOS può chiudere BCW.
    private static func footprint() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? "\(info.phys_footprint / 1_000_000) MB" : "?"
    }
}
#endif
