import Foundation

/// Chi aiuta le regole di BCW (Impostazioni › Funzioni intelligenti › Modello). Vale solo per questo dispositivo.
nonisolated enum EngineKind: String, CaseIterable, Identifiable {
    case rules, device, cloud
    var id: String { rawValue }
}

/// I modelli che lavorano sul dispositivo. Dove ci sono tutti e due sceglie l'utente (richiesta sua).
nonisolated enum DeviceModel: String, CaseIterable, Identifiable {
    /// Quello di Apple Intelligence.
    case apple
    /// Gemma 4, da scaricare: anche per gli iPhone senza Apple Intelligence (richiesta dell'utente).
    case gemma

    var id: String { rawValue }
    var title: String { self == .apple ? "Apple Intelligence" : "Gemma 4" }
}

/// Un modello che scrive: quello di Apple, Gemma o il servizio dell'utente.
protocol TextGenerator: AnyObject {
    /// Distingue le risposte salvate di un modello da quelle di un altro.
    var id: String { get }
    /// Il testo esce dal dispositivo: serve il consenso, e una ricerca si manda solo toccando il suo pulsante.
    var isRemote: Bool { get }
    func generate(_ prompt: String, maximumTokens: Int) async throws -> String
}

/// Il modello non ha risposto; il messaggio è per l'utente.
nonisolated struct EngineError: LocalizedError, Equatable {
    let message: String
    /// Il problema è nei testi della domanda (il modello non vuole parlarne, o sono troppi): con altri può riuscirci.
    var isAboutText = false

    init(_ message: String, isAboutText: Bool = false) {
        self.message = message
        self.isAboutText = isAboutText
    }

    var errorDescription: String? { message }

    /// Il suo modello non lavora finché il risparmio energetico non finisce: non è un guasto.
    static let paused = EngineError("Con il risparmio energetico il modello è in pausa.")
}

/// Il nome breve di un testo, per ritrovare ciò che un modello ne ha già detto: FNV-1a a 64 bit del testo in UTF-8, in
/// esadecimale senza zeri davanti. Viaggia in `smartReadings`, quindi Android e web devono calcolarlo allo stesso modo.
nonisolated func fingerprint(_ text: String) -> String {
    var hash: UInt64 = 0xCBF2_9CE4_8422_2325
    for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
    return String(hash, radix: 16)
}
