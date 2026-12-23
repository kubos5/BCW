import Network
import SwiftUI

/// Impostazioni › Funzioni intelligenti › Motore: solo regole, un modello sul dispositivo o un servizio con la propria chiave.
struct EngineSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var asksCloud = false

    var body: some View {
        let smart = model.smart
        ListGroup("Motore", footer: "Le regole fanno già tutto da sole. Un modello in più legge gli avvisi scritti in modo strano, cerca per significato, accorcia i nomi delle materie e ricava l'orario. La scelta vale solo per \(Self.thisDevice).") {
            ForEach(EngineKind.allCases) { kind in
                RadioRow(kind.title, subtitle: subtitle(kind), icon: kind.icon, isSelected: smart.effective == kind) {
                    if kind == .cloud, !smart.hasConsent {
                        asksCloud = true
                    } else {
                        withAnimation(Motion.spatial) { smart.choose(kind) }
                    }
                }
            }
        }
        .sheet(isPresented: $asksCloud) { CloudSetupSheet(edits: !smart.cloud.isComplete) }
        switch smart.effective {
        case .rules: EmptyView()
        case .device: DeviceEngineSection()
        case .cloud: CloudEngineSection()
        }
    }

    private func subtitle(_ kind: EngineKind) -> String {
        switch kind {
        case .rules: "Nessun modello, niente da scaricare"
        case .device: "I testi non escono dal dispositivo"
        case .cloud: model.smart.cloud.isComplete ? "\(model.smart.cloud.host) · \(model.smart.cloud.model)" : "Un servizio online scelto da te"
        }
    }

    static let thisDevice = WindowClass.isPad ? "questo iPad" : "questo iPhone"
}

extension EngineKind {
    var icon: String {
        switch self {
        case .rules: "tune"
        case .device: "memory"
        case .cloud: "cloud"
        }
    }
}

// MARK: - Sul dispositivo

/// I modelli che il dispositivo può usare: se ci sono Apple Intelligence e Gemma si sceglie, altrimenti c'è solo il suo.
private struct DeviceEngineSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let smart = model.smart
        let models = smart.deviceModels
        if models.isEmpty {
            ListGroup(EngineKind.onDevice) {
                ListRow("\(EngineSettingsSection.thisDevice.capitalizedFirst) non può usare un modello",
                        subtitle: "Non ha Apple Intelligence, e per Gemma 4 servono almeno 4 GB di memoria. BCW continua con le regole.") {
                    FormIcon("info")
                } trailing: {
                    EmptyView()
                }
            }
        }
        if models.count > 1 {
            ListGroup(WindowClass.isPad ? "Modello sull'iPad" : "Modello sull'iPhone", footer: "Fanno le stesse cose e nessuno dei due manda i testi fuori dal dispositivo.") {
                ForEach(models) { choice in
                    RadioRow(choice.title, subtitle: subtitle(choice), icon: choice.icon, isSelected: smart.deviceModel == choice) {
                        withAnimation(Motion.spatial) { smart.choose(choice) }
                    }
                }
            }
        }
        if let choice = smart.deviceModel {
            ListGroup(choice.title, footer: footer(choice)) {
                ModelInstallRow(model: choice)
                if choice == .gemma {
                    switch smart.gemma.state {
                    case .ready: DeleteGemmaRow()
                    case .downloading, .waiting: ButtonRow("Ferma il download", icon: "x") { smart.gemma.cancelDownload() }
                    default: EmptyView()
                    }
                }
            }
            // Scaricato e poi non più scelto occupa comunque il suo spazio.
            if choice != .gemma, smart.gemma.state == .ready {
                ListGroup(DeviceModel.gemma.title) { DeleteGemmaRow() }
            }
        }
    }

    private func subtitle(_ choice: DeviceModel) -> String {
        switch choice {
        case .apple: "Fa parte di iOS, che lo tiene aggiornato"
        case .gemma: model.smart.gemma.state == .ready ? "Scaricato sul dispositivo" : "Da scaricare, \(ModelSize.text(GemmaFiles.bytes))"
        }
    }

    private func footer(_ choice: DeviceModel) -> String {
        let smart = model.smart
        let works = "Lavora senza connessione, solo mentre BCW è aperta."
        switch choice {
        case .apple: return smart.error(of: smart.apple) ?? works
        case .gemma:
            if let error = smart.error(of: smart.gemma) { return error }
            if smart.gemma.state == .ready { return works }
            return "Un modello libero di Google, ridotto da BCW alle parole che servono in italiano. "
                + (smart.apple.state == .ready ? "Finché non è pronto lavora Apple Intelligence." : "Scaricato una volta, lavora senza connessione.")
        }
    }
}

private struct DeleteGemmaRow: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        ButtonRow("Elimina Gemma 4", icon: "trash", destructive: true, subtitle: "Libera \(ModelSize.text(GemmaFiles.bytes + GemmaFiles.cacheBytes))") {
            model.smart.gemma.delete()
            host?.showToast("Gemma 4 eliminato.")
        }
    }
}

extension DeviceModel {
    var icon: String { self == .apple ? "sparkles" : "download" }
}

enum ModelSize {
    /// "960 MB", "1,7 GB".
    static func text(_ bytes: Int64) -> String {
        guard bytes >= 1_000_000_000 else { return "\(bytes / 1_000_000) MB" }
        return (Double(bytes) / 1_000_000_000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "it_IT"))) + " GB"
    }
}

// MARK: - Installazione

/// A che punto è un modello del dispositivo: uguale nelle Impostazioni e nell'introduzione.
enum ModelInstall: Equatable {
    /// Da scaricare; `detail` dice quanto pesa o, se è `failed`, perché l'ultima volta non è riuscito.
    case missing(action: String, detail: String, failed: Bool)
    /// `progress` è `nil` quando non si sa.
    case arriving(title: String, progress: Double?, detail: String)
    /// Da accendere nelle Impostazioni di iOS.
    case off(title: String, detail: String)
    case ready(title: String, detail: String?)

    init(_ model: DeviceModel, smart: SmartAssistant, isMetered: Bool) {
        switch model {
        case .apple: self = Self.apple(smart.apple.state)
        case .gemma: self = Self.gemma(smart.gemma, isMetered: isMetered)
        }
    }

    private static func apple(_ state: AppleModel.State) -> ModelInstall {
        switch state {
        case .ready: .ready(title: "Apple Intelligence è pronta", detail: nil)
        case .preparing: .arriving(title: "iOS prepara Apple Intelligence…", progress: nil, detail: "iOS non dice a che punto è. Intanto puoi usare BCW.")
        case .turnedOff, .unsupported: .off(title: "Apple Intelligence è spenta", detail: "Si accende in Impostazioni › Apple Intelligence e Siri. Intanto lavorano le regole.")
        }
    }

    private static func gemma(_ gemma: GemmaModel, isMetered: Bool) -> ModelInstall {
        let total = GemmaFiles.bytes
        func amount(_ progress: Double) -> String { "\(ModelSize.text(Int64(progress * Double(total)))) di \(ModelSize.text(total))" }
        func missing(_ failure: String?) -> ModelInstall {
            let partial = gemma.partial
            let rest = ModelSize.text(total - Int64(partial * Double(total)))
            return .missing(action: failure != nil ? "Riprova" : partial > 0 ? "Riprendi il download" : "Scarica Gemma 4",
                            detail: failure ?? "\(rest) con il Wi-Fi, poi ne occupa \(ModelSize.text(total + GemmaFiles.cacheBytes))",
                            failed: failure != nil)
        }
        switch gemma.state {
        case .missing: return missing(nil)
        case .failed(let message): return missing(message)
        case .downloading(let progress):
            return .arriving(title: "Scarico Gemma 4…", progress: progress, detail: "\(amount(progress)). Puoi uscire da BCW: il download continua.")
        case let .waiting(progress, needsWifi):
            return .arriving(title: needsWifi && isMetered ? "In attesa del Wi-Fi…" : "Riparte appena può…", progress: progress, detail: amount(progress))
        case .checking: return .arriving(title: "Controllo il file…", progress: 1, detail: "Ci vuole meno di un minuto.")
        case .ready: return .ready(title: "Gemma 4 è pronto", detail: "\(ModelSize.text(total + GemmaFiles.cacheBytes)) sul dispositivo")
        }
    }
}

extension SmartAssistant {
    /// Il modello scelto che si sta ancora scaricando.
    var arrivingModel: String? {
        guard effective == .device, let deviceModel, case .arriving = ModelInstall(deviceModel, smart: self, isMetered: false) else { return nil }
        return deviceModel.title
    }
}

/// Dà al contenuto lo stato di un modello (`nil` senza modello) e ciò che lo scarica; senza Wi-Fi Gemma si scarica solo dopo averlo chiesto.
struct ModelInstallReader<Content: View>: View {
    @Environment(AppModel.self) private var app
    let model: DeviceModel?
    @ViewBuilder let content: (ModelInstall?, _ download: @escaping () -> Void) -> Content
    @State private var isMetered = false
    @State private var asksMetered = false

    var body: some View {
        let gemma = app.smart.gemma
        content(model.map { ModelInstall($0, smart: app.smart, isMetered: isMetered) }) {
            Task {
                if await NetworkCost.isMetered() { asksMetered = true } else { gemma.startDownload(wifiOnly: true) }
            }
        }
        .task {
            for await path in NWPathMonitor() { isMetered = NetworkCost.isMetered(path) }
        }
        .m3Dialog("Scaricare con i dati cellulare?", isPresented: $asksMetered,
                  message: "Gemma 4 pesa \(ModelSize.text(GemmaFiles.bytes)) e questa connessione può avere un limite di dati. Se aspetti, il download parte da solo con il Wi-Fi.") {
            [DialogAction(title: "Scarica ora") { gemma.startDownload(wifiOnly: false) },
             DialogAction(title: "Aspetta il Wi-Fi", style: .strong) { gemma.startDownload(wifiOnly: true) }]
        }
    }
}

private struct ModelInstallRow: View {
    let model: DeviceModel

    var body: some View {
        ModelInstallReader(model: model) { install, download in
            if case let .missing(action, detail, _) = install {
                ButtonRow(action, icon: "download", subtitle: detail, action: download)
            } else if let install {
                ModelInstallStatus(install: install)
            }
        }
    }
}

/// A che punto è un modello, da leggere e basta.
struct ModelInstallStatus: View {
    let install: ModelInstall

    var body: some View {
        switch install {
        case let .missing(_, detail, failed):
            row(failed ? "Non si è scaricato" : "Da scaricare", detail, icon: failed ? "alertCircle" : "download", color: failed ? Theme.error : Theme.primary)
        case let .arriving(title, progress, detail): downloadRow(title, progress: progress, detail: detail)
        case let .off(title, detail): row(title, detail, icon: "info")
        case let .ready(title, detail): row(title, detail, icon: "checkCircle", color: Theme.primary)
        }
    }

    private func row(_ title: String, _ detail: String?, icon: String, color: Color? = nil) -> some View {
        ListRow(title, subtitle: detail) { FormIcon(icon, color: color) } trailing: { EmptyView() }
    }

    /// Un download con la barra ondulata, o la rotella se non si sa a che punto è.
    private func downloadRow(_ title: String, progress: Double?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.m3(16, weight: 500))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if progress == nil { InlineProgress() }
            }
            if let progress { WavyProgress(value: progress, total: 1) }
            Text(detail)
                .font(.m3(14).monospacedDigit())
                .foregroundStyle(Theme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

// MARK: - Servizio dell'utente

private struct CloudEngineSection: View {
    private enum Setup: Identifiable {
        case edit, consent
        var id: Self { self }
    }

    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    @State private var setup: Setup?
    @State private var isTesting = false

    var body: some View {
        let smart = model.smart
        let host = smart.cloud.host
        ListGroup("Il tuo servizio", footer: smart.error(of: CloudModel(smart.cloud))
            ?? "BCW parla direttamente con \(host): valgono le sue condizioni, la sua età minima e i suoi prezzi. La chiave resta nel Portachiavi di \(EngineSettingsSection.thisDevice).") {
            // Il consenso di una versione che mandava meno cose non basta più: finché non lo rivedi lavorano le regole.
            if !smart.hasConsent {
                ButtonRow("Rivedi cosa esce dal dispositivo", icon: "info", subtitle: "È cambiato: fino ad allora lavorano le regole") { setup = .consent }
            }
            Button { setup = .edit } label: {
                // L'icona come nelle altre voci del gruppo, così i testi sono allineati.
                ListRow("Indirizzo, modello e chiave", subtitle: "\(host) · \(smart.cloud.model)") { FormIcon("key") } trailing: {
                    Icon("chevronRight", size: 20)
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .buttonStyle(.listRow)
            ButtonRow(isTesting ? "Provo il servizio…" : "Prova il servizio", icon: "send", subtitle: "Manda una frase d'esempio, non i tuoi dati", action: test)
                .disabled(isTesting)
            ButtonRow("Elimina la chiave", icon: "trash", destructive: true) {
                withAnimation(Motion.spatial) { smart.deleteCloud() }
                self.host?.showToast("Chiave eliminata.")
            }
        }
        .sheet(item: $setup) { CloudSetupSheet(edits: $0 == .edit) }
    }

    private func test() {
        isTesting = true
        Task {
            defer { isTesting = false }
            do {
                try await model.smart.testCloud()
                Haptics.success()
                host?.showToast("Funziona.")
            } catch {
                host?.showToast(error.localizedDescription, icon: "alertCircle")
            }
        }
    }
}

/// Prima i dati del servizio, poi il consenso: cosa gli arriva e cosa no.
struct CloudSetupSheet: View {
    private enum Field: Hashable { case address, model, key }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Comincia dai dati del servizio (altrimenti dal consenso, se ci sono già).
    let edits: Bool
    /// Ciò che si sta scrivendo; `nil` finché non si cambia niente.
    @State private var settings: CloudSettings?
    @State private var asksConsent = false
    @State private var error: String?
    @FocusState private var focus: Field?

    var body: some View {
        NavigationStack {
            ScrollView {
                ZStack {
                    if edits && !asksConsent {
                        fields
                            .transition(.sharedAxisX(forward: false))
                    } else {
                        consent
                            .transition(.sharedAxisX(forward: true))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaBar(edge: .bottom) {
                Group {
                    if edits && !asksConsent {
                        Button("Continua", action: save)
                    } else {
                        Button("Accetto") {
                            withAnimation(Motion.spatial) { model.smart.acceptCloud() }
                            Haptics.success()
                            dismiss()
                        }
                    }
                }
                .buttonStyle(.m3(.filled, size: .m, wide: true))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .sheetChrome(edits && !asksConsent ? "Il tuo servizio" : "Cosa esce da BCW", leading: .cancel { dismiss() })
        }
        .m3Sheet()
    }

    // MARK: Dati del servizio

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Va bene qualsiasi servizio con API compatibili con quelle di OpenAI. Indirizzo, nome del modello e chiave li trovi nel suo sito.")
                .font(.m3(15))
                .foregroundStyle(Theme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            FormField("Indirizzo delle API") {
                TextField("https://…/v1", text: text(\.address))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .submitLabel(.next)
                    .onSubmit { focus = .model }
                    .modifier(ServiceField(isFocused: focus == .address))
                    .focused($focus, equals: .address)
            }
            FormField("Modello") {
                TextField("Come lo chiama il servizio", text: text(\.model))
                    .submitLabel(.next)
                    .onSubmit { focus = .key }
                    .modifier(ServiceField(isFocused: focus == .model))
                    .focused($focus, equals: .model)
            }
            FormField("Chiave") {
                SecureField("Chiave delle API", text: text(\.key))
                    .submitLabel(.continue)
                    .onSubmit(save)
                    .modifier(ServiceField(isFocused: focus == .key))
                    .focused($focus, equals: .key)
            }
            if let error {
                Text(error)
                    .font(.m3(14))
                    .foregroundStyle(Theme.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct ServiceField: ViewModifier {
        let isFocused: Bool

        func body(content: Content) -> some View {
            content
                .textFieldStyle(M3TextFieldStyle(focused: isFocused))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private func text(_ field: WritableKeyPath<CloudSettings, String>) -> Binding<String> {
        Binding { (settings ?? model.smart.cloud)[keyPath: field] } set: { value in
            var changed = settings ?? model.smart.cloud
            changed[keyPath: field] = value
            settings = changed
            error = nil
        }
    }

    private func save() {
        let settings = settings ?? model.smart.cloud
        guard settings.base != nil else {
            error = "L'indirizzo non è valido: deve cominciare con https."
            return
        }
        guard settings.isComplete else {
            error = "Servono anche il modello e la chiave."
            return
        }
        Platform.dismissKeyboard()
        model.smart.saveCloud(settings)
        if model.smart.hasConsent {
            withAnimation(Motion.spatial) { model.smart.choose(.cloud) }
            dismiss()
        } else {
            withAnimation(Motion.spatial) { asksConsent = true }
        }
    }

    // MARK: Consenso

    private var consent: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Mandare i testi a \(model.smart.cloud.host)?")
                .font(.m3(22, weight: 600))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            ListGroup("Escono dal dispositivo", footer: "A volte contengono nomi di persone.") {
                sent("Gli avvisi dell'agenda che le regole non capiscono", icon: "calendar")
                sent("Il titolo e le frasi con una data delle comunicazioni che apri, anche degli allegati", icon: "megaphone")
                sent("Gli argomenti delle prove e i nomi delle materie", icon: "book")
                sent("Quando lo chiedi tu, le parole che cerchi e in quali ore si è svolta ogni materia", icon: "search")
            }
            ListGroup("Non escono mai") {
                sent("I voti, i file interi e le credenziali di Classeviva", icon: "lock")
            }
            Text("Quello che il servizio fa dei testi dipende dalle sue condizioni: leggile, soprattutto se è gratuito, e controlla l'età minima.")
                .font(.m3(14))
                .foregroundStyle(Theme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sent(_ text: String, icon: String) -> some View {
        ListRow(text) { FormIcon(icon) } trailing: { EmptyView() }
    }
}
