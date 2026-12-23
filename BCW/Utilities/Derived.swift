import Foundation
import Observation

/// Un valore calcolato da altri valori osservati, come `derivedStateOf` di Compose: si ricalcola solo quando ne
/// cambia uno, e chi lo legge si aggiorna solo se il risultato è diverso.
///
/// Serve per ciò che `AppModel` ricava dai dati del registro (agenda letta da BCW, nomi delle materie, piano di
/// studio): una proprietà calcolata rifarebbe il lavoro a ogni lettura, e le celle dei calendari ne fanno decine
/// per aggiornamento. Leggerlo subito dopo aver cambiato i dati dà già il valore nuovo; le viste lo sanno al giro
/// dopo, una volta sola anche se i dati cambiati sono molti. (Una vista che lo legge per prima, e quindi lo fa
/// calcolare, osserva anche i dati di partenza finché non si ridisegna: un aggiornamento in più, niente di male.)
@Observable
final class Derived<Value: Equatable> {
    @ObservationIgnored private let compute: () -> Value
    /// `nil` quando qualcosa è cambiato e nessuno l'ha ancora riletto.
    @ObservationIgnored private var latest: Value?
    /// L'ultimo valore di cui sa chi osserva.
    @ObservationIgnored private var announced: Value?
    @ObservationIgnored private var isScheduled = false
    /// Cambia con il risultato: lo osservano le viste.
    private var version = 0
    /// Cambia appena il valore invecchia: lo osservano gli altri valori ricavati da questo, che invecchiano con lui.
    private var staleness = 0

    init(_ compute: @escaping () -> Value) { self.compute = compute }

    var value: Value {
        if DerivedReading.isComputing { _ = staleness } else { _ = version }
        return current()
    }

    private func current() -> Value {
        if let latest { return latest }
        let wasComputing = DerivedReading.isComputing
        DerivedReading.isComputing = true
        defer { DerivedReading.isComputing = wasComputing }
        let value = withObservationTracking(compute) { [weak self] in
            // I dati di `AppModel` cambiano solo sull'attore principale.
            MainActor.assumeIsolated { self?.expire() }
        }
        latest = value
        if announced == nil { announced = value }
        return value
    }

    private func expire() {
        latest = nil
        staleness += 1
        guard !isScheduled else { return }
        isScheduled = true
        Task {
            isScheduled = false
            let value = current()
            guard value != announced else { return }
            announced = value
            version += 1
        }
    }
}

/// Vero mentre si calcola un `Derived` (un tipo generico non può avere proprietà statiche).
private enum DerivedReading {
    static var isComputing = false
}
