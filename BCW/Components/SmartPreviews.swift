import SwiftUI

// Le funzioni intelligenti raccontate con esempi: nell'introduzione, nelle Impostazioni e nella pagina del modello.

// MARK: - Le funzioni

extension SmartFeature {
    /// Nell'ordine in cui si mostrano.
    static let shown: [SmartFeature] = [.events, .summary, .search, .notices, .study, .forecast]

    var icon: String {
        switch self {
        case .events: "test"
        case .summary: "sparkles"
        case .search: "search"
        case .notices: "hourglass"
        case .study: "target"
        case .forecast: "trendingUp"
        }
    }

    /// Come la spiega l'introduzione.
    var pitch: (title: String, detail: String) {
        switch self {
        case .events: ("Riconosci verifiche e compiti", "Anche se il docente li segna come eventi")
        case .summary: ("Riassunto della giornata", "Verifiche, compiti, eventi e voti in poche frasi")
        case .search: ("Ricerca con le frasi", "Per esempio \"voti sotto il 6\"")
        case .notices: ("Scadenze delle comunicazioni", "Moduli, pagamenti e appuntamenti da ricordare")
        case .study: ("Cosa studiare", "Lezioni, materiale e un piano fino alla verifica")
        case .forecast: ("Previsione della media", "Dove può arrivare a fine periodo")
        }
    }

    /// Nelle Impostazioni: un nome breve e un esempio di ciò che si ottiene, etichetta e testo.
    var sample: (name: String, label: String, example: String) {
        switch self {
        case .events: ("Verifiche e compiti", "Verifica", "Orale su Dante")
        case .summary: ("Riassunto del giorno", "Domani", "Solo due compiti")
        case .search: ("Ricerca con le frasi", "Cerca", "voti sotto il 6")
        case .notices: ("Scadenze in Bacheca", "Entro venerdì", "Modulo firmato")
        case .study: ("Cosa studiare", "Oggi", "Ripassa Dante")
        case .forecast: ("Media prevista", "A giugno", "da 7,2 a 7,6")
        }
    }
}

// MARK: - Anteprime

/// Due avvisi finti di domani, letti dalle regole vere di BCW: le anteprime mostrano ciò che farebbe davvero.
private enum SmartSample {
    private static let subjects = [Subject(id: 1, name: "Storia", teachers: ["Conti Laura"]), Subject(id: 2, name: "Italiano", order: 1, teachers: ["Verdi Marco"])]

    /// Una prova segnata come evento, senza la materia: la capiscono le regole.
    static let hidden = AgendaEvent(sample: -1, on: .today + 1, hour: 9, notes: "Interrogo sul Risorgimento", authorName: "Conti Laura")
    /// Qui le regole chiedono; un modello risponde da solo (è la risposta che Gemma 4 ha dato davvero).
    static let unclear = AgendaEvent(sample: -2, on: .today + 1, hour: 9, notes: "Orale sui Promessi sposi, ultimi quattro", authorName: "Verdi Marco")

    static func read(_ event: AgendaEvent, guess: AgendaEvent.Kind? = nil) -> AgendaEvent {
        SmartAgenda.read([event], context: SmartContext(today: .today, subjects: subjects, guesses: guess.map { [event.id: $0] } ?? [:])).first ?? event
    }

    static func summary(_ event: AgendaEvent) -> [String] {
        DaySummary.sentences(DayFacts(day: event.localDay, today: .today, minute: TimeOfDay.nowMinutes(of: .now), events: [event]))
    }
}

/// Lo sfondo delle anteprime con dentro pezzi veri di BCW: si guardano e basta, senza toccarli.
private struct SmartBackdrop<Content: View>: View {
    let description: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        NotificationBackdrop { VStack(alignment: .leading, spacing: 8, content: content) }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(description)
    }
}

private struct PreviewLabel: View {
    let text: String
    var icon: String?

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Icon(icon, size: 16) }
            Text(text)
                .font(.m3(13, weight: 650))
        }
        .foregroundStyle(Theme.onPrimaryContainer)
        .padding(.horizontal, 6)
    }
}

/// Un evento come nella Dashboard.
private struct PreviewEvent: View {
    let event: AgendaEvent

    private struct Look: Hashable {
        let kind: AgendaEvent.Kind
        let asks: Bool
    }

    var body: some View {
        ZStack {
            AgendaEventRow(event: event)
                .id(Look(kind: event.kind, asks: event.smart?.question != nil))
                .transition(.fadeThrough)
        }
        .padding(16)
        .background(Theme.surfaceContainerLowest, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
    }
}

/// Un avviso com'è sul registro e come diventa in BCW, con il riassunto della giornata: cambia con gli interruttori.
struct SmartReadingPreview: View {
    let events: Bool
    let summary: Bool

    var body: some View {
        let raw = SmartSample.hidden
        let read = SmartSample.read(raw)
        SmartBackdrop(description: "Anteprima: il docente scrive \"\(raw.notes)\" in un evento e BCW lo mostra come verifica di storia") {
            PreviewLabel(text: "Sul registro")
            PreviewEvent(event: raw)
            PreviewLabel(text: "In BCW", icon: "sparkles")
            DaySummaryCard(sentences: SmartSample.summary(read))
                .modifier(PreviewState(on: events && summary))
            PreviewEvent(event: events ? read : raw)
        }
        .animation(Motion.spatial, value: events)
        .animation(Motion.effects, value: summary)
    }
}

/// Lo stesso avviso poco chiaro letto dalle sole regole, che chiedono, e da un modello, che lo capisce.
private struct ModelReadingPreview: View {
    let withModel: Bool

    var body: some View {
        SmartBackdrop(description: "Anteprima di un avviso poco chiaro: "
            + (withModel ? "il modello capisce che è una verifica" : "con le sole regole BCW ti chiede se è una verifica")) {
            ZStack(alignment: .leading) {
                PreviewLabel(text: withModel ? "Con un modello capisce da sola" : "Con le sole regole, se ha un dubbio chiede", icon: withModel ? "sparkles" : "tune")
                    .id(withModel)
                    .transition(.fadeThrough)
            }
            PreviewEvent(event: SmartSample.read(SmartSample.unclear, guess: withModel ? .test : nil))
        }
        .animation(Motion.spatial, value: withModel)
    }
}

/// Che cosa cambia con un modello: un avviso letto da chi si è scelto e le altre cose che fa meglio. Nelle Impostazioni e
/// nell'introduzione.
struct ModelGains: View {
    let withModel: Bool

    /// Etichette corte, due per riga.
    private static let extras = [[("Avvisi ambigui", "test"), ("Ricerca estesa", "search")], [("Orario preciso", "timetable"), ("Nomi più corti", "library")]]

    var body: some View {
        VStack(spacing: 16) {
            ModelReadingPreview(withModel: withModel)
            VStack(spacing: 8) {
                ForEach(Self.extras, id: \.first?.0) { row in
                    HStack(spacing: 8) {
                        ForEach(row, id: \.0) { StatusChip(text: $0.0, icon: $0.1, fillsWidth: true) }
                    }
                }
            }
        }
    }
}
