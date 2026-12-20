#if !APPSTORE
import Foundation

// Menu di debug, parti comuni a BCW per iPhone e a BCW Companion (richiesta dell'utente, dicembre 2026): le
// scelte che hanno tutti e due e i messaggi con cui il menu dell'iPhone comanda le prove sull'orologio. Nella
// build dell'App Store questo file non viene compilato.

extension DebugOverrides {
    /// BCW+ come nella build dell'App Store (senza StoreKit: acquisto, ripristino e codici riescono subito).
    enum PlusState: String, CaseIterable, Identifiable {
        /// Quello vero della build: GitHub, tutto sbloccato.
        case automatic
        case appStoreLocked
        case appStoreUnlocked

        var id: String { rawValue }

        var title: String {
            switch self {
            case .automatic: "Build GitHub"
            case .appStoreLocked: "App Store, senza BCW+"
            case .appStoreUnlocked: "App Store, con BCW+"
            }
        }
    }

    /// Rete simulata per le richieste a Classeviva (anche nella demo).
    enum Network: String, CaseIterable, Identifiable {
        case normal, slow, offline
        var id: String { rawValue }

        var title: String {
            switch self {
            case .normal: "Normale"
            case .slow: "Lenta (3 s)"
            case .offline: "Senza rete"
            }
        }
    }

    /// Cosa mostra la pagina Adesso dell'orologio: l'evento vero o uno finto, per provarla a qualsiasi ora.
    enum NowScene: String, CaseIterable, Identifiable {
        case automatic, lesson, longName, long, ending, pause, empty
        var id: String { rawValue }

        var title: String {
            switch self {
            case .automatic: "Orario vero"
            case .lesson: "Lezione"
            case .longName: "Nome lungo e verifica"
            case .long: "Più di un'ora"
            case .ending: "Ultimo minuto"
            case .pause: "Intervallo"
            case .empty: "Nessun evento"
            }
        }
    }

    /// Prima di ogni richiesta a Classeviva (trasporto vero e demo): attesa o errore di rete.
    func simulateNetwork() async throws {
        switch network {
        case .normal: return
        case .slow: try await Task.sleep(for: .seconds(3))
        case .offline: throw URLError(.notConnectedToInternet)
        }
    }
}

/// Le prove attive su BCW Companion (`DebugOverrides` dell'orologio), come le vede e le cambia l'iPhone.
struct CompanionDebugState: Codable, Equatable {
    /// `nil`: l'iPhone non sa ancora com'è, quindi l'orologio la lascia com'è.
    var menuVisible: Bool?
    var plus = DebugOverrides.PlusState.automatic.rawValue
    var scene = DebugOverrides.NowScene.automatic.rawValue
    var network = DebugOverrides.Network.normal.rawValue
    var widgetNowLesson = false
    /// Ora simulata (minuto del giorno), `nil` con l'ora vera.
    var clockMinute: Int?
}

/// Un messaggio di debug tra iPhone e orologio (`CompanionPayload.debug`).
struct CompanionDebugMessage: Codable {
    enum Action: String, Codable {
        /// Prova del collegamento: l'altro dispositivo risponde con `pong` e la stessa `sentAt`.
        case ping, pong
        /// L'orologio risponde con `status`: prove attive e diagnostica.
        case requestStatus, status
        /// L'orologio prende le prove di `state`.
        case apply
        case refresh, reloadWidgets, testNotification, startDemo
    }

    var action: Action
    var sentAt: Date?
    var state: CompanionDebugState?
    var report: String?
    /// Tipo della notifica di prova (`NewsKind`; `nil`: promemoria).
    var news: String?
}
#endif
