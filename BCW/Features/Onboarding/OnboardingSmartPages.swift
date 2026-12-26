import SwiftUI

// L'introduzione delle funzioni intelligenti (4.2): dopo le notifiche e prima dell'accesso, così il download di un
// modello comincia presto.

/// Ciò che BCW fa da sola leggendo il registro: un esempio che cambia con gli interruttori, e le funzioni una per una.
/// Fanno tutte parte di BCW+: nella build dell'App Store, senza, si vedono e si può scoprire BCW+ o andare avanti.
struct OnboardingSmartPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    private static let features: [(feature: SmartFeature, icon: String, title: String, detail: String)] = [
        (.events, "test", "Riconosci verifiche e compiti", "Anche se il docente li segna come eventi"),
        (.summary, "sparkles", "Riassunto della giornata", "Verifiche, compiti, eventi e voti in poche frasi"),
        (.search, "search", "Ricerca con le frasi", "Per esempio \"voti sotto il 6\""),
        (.notices, "hourglass", "Scadenze delle comunicazioni", "Moduli, pagamenti e appuntamenti da ricordare"),
        (.study, "target", "Cosa studiare", "Lezioni, materiale e un piano fino alla verifica"),
        (.forecast, "trendingUp", "Previsione della media", "Dove può arrivare a fine periodo"),
    ]

    var body: some View {
        let unlocked = PlusStore.shared.isUnlocked
        let features = model.preferences.smartFeatures
        OnboardingPage(title: "BCW ti dà una mano",
                       subtitle: "Legge quello che scrivono i docenti e lo mette in ordine per te. "
                           + (unlocked ? "Spegni ciò che non ti serve." : "Queste funzioni fanno parte di\u{00A0}BCW+.")) {
            VStack(spacing: 8) {
                SmartReadingPreview(events: !unlocked || features.contains(.events), summary: !unlocked || features.contains(.summary))
                Text("Dati di esempio, non veri.")
                    .font(.m3(12))
                    .tracking(0.3)
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .staggered(1)
            ListGroup {
                ForEach(Self.features, id: \.feature) { item in
                    if unlocked {
                        ToggleRow(item.title, subtitle: item.detail, icon: item.icon, isOn: model.isOn(item.feature))
                    } else {
                        ListRow(item.title, subtitle: item.detail) { FormIcon(item.icon) } trailing: { EmptyView() }
                    }
                }
            }
            .staggered(2)
        } actions: {
            if unlocked {
                NextButton(action: next)
            } else {
                Button { PlusStore.shared.presentPaywall() } label: {
                    Label { Text("Scopri BCW+") } icon: { Icon("lock") }
                }
                .buttonStyle(.m3(.filled, size: .m, wide: true))
                Button("Continua senza", action: next)
                    .buttonStyle(.m3(.text, size: .s, wide: true))
            }
        }
    }
}

/// Chi legge il registro: solo le regole, un modello sul dispositivo o un servizio con la propria chiave. Un modello da
/// scaricare si scarica da qui e intanto si va avanti; l'esempio sotto mostra che cosa cambia.
struct OnboardingModelPage: View {
    private enum Choice: Hashable {
        case rules, device(DeviceModel), cloud
    }

    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var asksCloud = false

    /// Dove un modello aggiunge qualcosa alle regole: etichette corte, due per riga.
    private static let extras = [[("Avvisi ambigui", "test"), ("Ricerca estesa", "search")], [("Orario preciso", "timetable"), ("Nomi più corti", "library")]]

    private var chosen: Choice {
        let smart = model.smart
        return switch smart.effective {
        case .rules: .rules
        case .device: smart.deviceModel.map(Choice.device) ?? .rules
        case .cloud: .cloud
        }
    }

    var body: some View {
        let smart = model.smart
        let chosen = chosen
        ModelInstallReader(model: smart.effective == .device ? smart.deviceModel : nil) { install, download in
            OnboardingPage(title: "Aggiungi un modello",
                           subtitle: "Tutto quello che hai visto lo fanno già le regole di BCW. Un modello AI capisce anche gli avvisi scritti in modo strano.") {
                VStack(spacing: 12) {
                    ListGroup {
                        ForEach([Choice.rules] + smart.deviceModels.map(Choice.device) + [.cloud], id: \.self) { choice in
                            RadioRow(title(choice), subtitle: subtitle(choice), icon: icon(choice), badge: isRecommended(choice) ? "Consigliato" : nil,
                                     isSelected: choice == chosen) { choose(choice) }
                        }
                    }
                    // A che punto è quello scelto.
                    if let install {
                        ListGroup { ModelInstallStatus(install: install) }
                            .transition(.expand)
                    }
                }
                .staggered(1)
                ModelReadingPreview(withModel: chosen != .rules)
                    .staggered(2)
                VStack(spacing: 8) {
                    ForEach(Self.extras, id: \.first?.0) { row in
                        HStack(spacing: 8) {
                            ForEach(row, id: \.0) { StatusChip(text: $0.0, icon: $0.1, fillsWidth: true) }
                        }
                    }
                }
                .staggered(3)
            } actions: {
                if case let .missing(action, _, _) = install {
                    Button(action: download) {
                        Label { Text(action) } icon: { Icon("download") }
                    }
                    .buttonStyle(.m3(.filled, size: .m, wide: true))
                    Button("Lo farò dopo", action: next)
                        .buttonStyle(.m3(.text, size: .s, wide: true))
                } else {
                    NextButton(action: next)
                }
            }
        }
        .sheet(isPresented: $asksCloud) { CloudSetupSheet(edits: !smart.cloud.isComplete) }
    }

    private func choose(_ choice: Choice) {
        let smart = model.smart
        withAnimation(Motion.spatial) {
            switch choice {
            case .rules: smart.choose(.rules)
            case .device(let model): smart.choose(model)
            case .cloud: if smart.hasConsent { smart.choose(.cloud) } else { asksCloud = true }
            }
        }
    }

    private func isRecommended(_ choice: Choice) -> Bool { choice == model.smart.recommended.map(Choice.device) ?? .rules }

    private func title(_ choice: Choice) -> String {
        switch choice {
        case .rules: EngineKind.rules.title
        case .device(let model): model.title
        case .cloud: EngineKind.cloud.title
        }
    }

    private func subtitle(_ choice: Choice) -> String {
        let smart = model.smart
        let place = WindowClass.isPad ? "sull'iPad" : "sull'iPhone"
        return switch choice {
        case .rules: "Niente da scaricare"
        case .device(.apple): "È di iOS, i testi restano \(place)"
        case .device(.gemma): smart.gemma.state == .ready ? "Già \(place), da dove i testi non escono" : "\(ModelSize.text(GemmaFiles.bytes)), i testi restano \(place)"
        case .cloud: smart.cloud.isComplete ? "\(smart.cloud.host) · \(smart.cloud.model)" : "Un servizio online scelto da te"
        }
    }

    private func icon(_ choice: Choice) -> String {
        switch choice {
        case .rules: EngineKind.rules.icon
        case .device(let model): model == .apple ? "sparkles" : EngineKind.device.icon
        case .cloud: EngineKind.cloud.icon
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
private struct SmartReadingPreview: View {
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
