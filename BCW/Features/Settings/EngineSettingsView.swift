import Network
import SwiftUI

/// "l'iPhone" o "l'iPad", nei testi.
enum ThisDevice {
    static let name = WindowClass.isPad ? "iPad" : "iPhone"
}

/// Chi può leggere il registro, in un elenco solo: le regole, i modelli che questo dispositivo regge e il servizio
/// dell'utente.
enum EngineChoice: Hashable {
    case rules, device(DeviceModel), cloud

    var title: String {
        switch self {
        case .rules: EngineKind.rules.title
        case .device(let model): model.title
        case .cloud: EngineKind.cloud.title
        }
    }

    var icon: String {
        switch self {
        case .rules: "tune"
        case .device(.apple): "sparkles"
        case .device(.gemma): "memory"
        case .cloud: "cloud"
        }
    }

    var model: DeviceModel? { if case .device(let model) = self { model } else { nil } }
}

extension SmartAssistant {
    /// Quello scelto. Su un dispositivo che non regge più nessun modello lavorano le regole.
    var choice: EngineChoice {
        switch effective {
        case .rules: .rules
        case .device: deviceModel.map(EngineChoice.device) ?? .rules
        case .cloud: .cloud
        }
    }

    /// Chi lavora mentre il modello scelto non può.
    var meanwhile: String {
        switch generator {
        case let engine? where engine === apple: "intanto lavora Apple Intelligence"
        case let engine? where engine === gemma: "intanto lavora Gemma 4"
        default: "intanto lavorano le regole"
        }
    }

    func error(of choice: EngineChoice) -> String? {
        switch choice {
        case .rules: nil
        case .device(.apple): error(of: apple)
        case .device(.gemma): error(of: gemma)
        case .cloud: error(of: CloudModel(cloud))
        }
    }

    /// Il modello scelto che si sta ancora scaricando.
    var arrivingModel: String? {
        guard let model = choice.model, case .arriving = ModelInstall(model, smart: self, isMetered: false) else { return nil }
        return model.title
    }
}

// MARK: - Scelta

/// La scelta di chi legge il registro, nelle Impostazioni e nell'introduzione. Il servizio online chiede prima i suoi dati
/// e il consenso.
struct EngineChoices: View {
    @Environment(AppModel.self) private var model
    var footer: String?
    @State private var asksCloud = false

    var body: some View {
        let smart = model.smart
        let recommended = smart.recommended.map(EngineChoice.device) ?? .rules
        ListGroup(footer: footer) {
            ForEach([EngineChoice.rules] + smart.deviceModels.map(EngineChoice.device) + [.cloud], id: \.self) { choice in
                RadioRow(choice.title, subtitle: subtitle(choice), icon: choice.icon, badge: choice == recommended ? "Consigliato" : nil,
                         isSelected: choice == smart.choice) { choose(choice) }
            }
        }
        .sheet(isPresented: $asksCloud) { CloudSetupSheet(edits: !smart.cloud.isComplete) }
    }

    private func choose(_ choice: EngineChoice) {
        let smart = model.smart
        withAnimation(Motion.spatial) {
            switch choice {
            case .rules: smart.choose(.rules)
            case .device(let model): smart.choose(model)
            case .cloud: if smart.hasConsent { smart.choose(.cloud) } else { asksCloud = true }
            }
        }
    }

    private func subtitle(_ choice: EngineChoice) -> String {
        let smart = model.smart
        return switch choice {
        case .rules: "Niente da scaricare"
        case .device(.apple): "È di iOS, i testi restano sull'\(ThisDevice.name)"
        case .device(.gemma): smart.gemma.state == .ready ? "Sull'\(ThisDevice.name), da dove i testi non escono"
            : "\(ModelSize.text(GemmaFiles.bytes)), i testi restano sull'\(ThisDevice.name)"
        case .cloud: smart.cloud.isComplete ? "\(smart.cloud.host) · \(smart.cloud.model)" : "Un servizio online scelto da te"
        }
    }
}

// MARK: - Pagina

/// Impostazioni › Funzioni intelligenti › Modello: chi legge il registro, come sta quello scelto con i suoi comandi, e che
/// cosa cambia con un modello. Tutto ciò che riguarda i modelli sta qui, così la pagina prima parla solo di ciò che BCW fa.
struct SmartModelView: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        let smart = model.smart
        let choice = smart.choice
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 16) {
                    EngineChoices(footer: choicesFooter)
                    if choice != .rules {
                        ListGroup(footer: statusFooter(choice)) {
                            if let device = choice.model {
                                ModelInstallReader(model: device) { install, download in
                                    if let install { DeviceModelStatus(model: device, install: install, download: download) }
                                }
                            } else {
                                CloudStatus()
                            }
                        }
                        .transition(.expand)
                    }
                    // Con le regole o il servizio Gemma resta sul dispositivo: chi non lo vuole più riprende lo spazio da qui.
                    if choice.model == nil, smart.gemma.state == .ready {
                        ListGroup {
                            ButtonRow("Elimina Gemma 4", icon: "trash", destructive: true,
                                      subtitle: "Non lo usi e occupa \(ModelSize.text(GemmaFiles.bytes + GemmaFiles.cacheBytes))") {
                                withAnimation(Motion.spatial) { smart.gemma.delete() }
                                host?.showToast("Gemma 4 eliminato.")
                            }
                        }
                        .transition(.expand)
                    }
                }
                .locked(!PlusStore.shared.isUnlocked)
                ModelGains(withModel: choice != .rules)
            }
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome("Modello", style: .inline)
    }

    private var choicesFooter: String? {
        let smart = model.smart
        var notes: [String] = []
        if smart.deviceModels.isEmpty {
            notes.append("Questo \(ThisDevice.name) non può usare un modello suo: non ha Apple Intelligence, e per Gemma 4 servono almeno 4 GB di memoria.")
        }
        if smart.shares, smart.choice == .rules {
            notes.append("Ciò che capisce un modello sugli altri dispositivi del tuo account BCW arriva anche qui.")
        }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }

    private func statusFooter(_ choice: EngineChoice) -> String {
        let note = switch choice {
        case .cloud: "Valgono le condizioni, l'età minima e i prezzi del servizio. La chiave resta nel Portachiavi di questo \(ThisDevice.name); la prova manda una frase d'esempio, non i tuoi dati."
        case .device(.gemma): "È un modello libero di Google, ridotto da BCW alle parole che servono in italiano. Lavora anche senza connessione, solo mentre BCW è aperta."
        default: "Lavora senza connessione, solo mentre BCW è aperta."
        }
        return model.smart.shares ? note + " Ciò che capisce arriva agli altri dispositivi del tuo account BCW, senza i testi." : note
    }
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
    /// `progress` è `nil` quando non si sa a che punto è.
    case arriving(title: String, progress: Double?, detail: String)
    /// Sospeso dall'utente: riprende da dove era arrivato.
    case paused(progress: Double, detail: String)
    /// Da accendere nelle Impostazioni di iOS.
    case off(title: String, detail: String)
    case ready(title: String, detail: String?)

    init(_ model: DeviceModel, smart: SmartAssistant, isMetered: Bool) {
        switch model {
        case .apple: self = Self.apple(smart)
        case .gemma: self = Self.gemma(smart.gemma, isMetered: isMetered)
        }
    }

    private static func apple(_ smart: SmartAssistant) -> ModelInstall {
        switch smart.apple.state {
        case .ready: .ready(title: "Apple Intelligence è pronta", detail: nil)
        case .preparing: .arriving(title: "iOS prepara Apple Intelligence…", progress: nil, detail: "iOS non dice a che punto è. Intanto puoi usare BCW.")
        case .turnedOff, .unsupported: .off(title: "Apple Intelligence è spenta",
                                            detail: "Si accende in Impostazioni › Apple Intelligence e Siri: \(smart.meanwhile).")
        }
    }

    private static func gemma(_ gemma: GemmaModel, isMetered: Bool) -> ModelInstall {
        let total = GemmaFiles.bytes
        func amount(_ progress: Double) -> String { "\(ModelSize.text(Int64(progress * Double(total)))) di \(ModelSize.text(total))" }
        func missing(_ failure: String?) -> ModelInstall {
            .missing(action: failure != nil ? "Riprova" : "Scarica Gemma 4",
                     detail: failure ?? "\(ModelSize.text(total)) con il Wi-Fi, poi ne occupa \(ModelSize.text(total + GemmaFiles.cacheBytes))",
                     failed: failure != nil)
        }
        switch gemma.state {
        case .missing: return missing(nil)
        case .failed(let message): return missing(message)
        case .downloading(let progress):
            // Finché non arriva niente la barra si muove da sola: ferma a zero sembrerebbe che non sia partito.
            return .arriving(title: "Scarico Gemma 4…", progress: progress > 0 ? progress : nil,
                             detail: "\(amount(progress)). Puoi uscire da BCW: il download continua.")
        case let .waiting(progress, needsWifi):
            if needsWifi, isMetered { return .arriving(title: "In attesa del Wi-Fi…", progress: progress, detail: amount(progress)) }
            return progress > 0 ? .arriving(title: "Riparte appena può…", progress: progress, detail: amount(progress))
                : .arriving(title: "Sta per partire…", progress: nil, detail: amount(0))
        case .paused(let progress):
            return .paused(progress: progress, detail: "Hai già \(amount(progress)): restano sull'\(ThisDevice.name) e il download riprende da lì.")
        case .checking: return .arriving(title: "Controllo il file…", progress: nil, detail: "Ci vuole meno di un minuto.")
        case .ready: return .ready(title: "Gemma 4 è pronto", detail: "\(ModelSize.text(total + GemmaFiles.cacheBytes)) sull'\(ThisDevice.name)")
        }
    }

    /// Ciò che fa partire il download, nell'introduzione; `nil` se non c'è niente da scaricare.
    var downloadAction: String? {
        switch self {
        case .missing(let action, _, _): action
        case .paused: "Riprendi il download"
        case .arriving, .off, .ready: nil
        }
    }

    /// Quale dei cinque casi è: cambia quando la pagina deve mostrare altro, non a ogni passo del download.
    fileprivate var kind: Int {
        switch self {
        case .missing: 0
        case .arriving: 1
        case .off: 2
        case .ready: 3
        case .paused: 4
        }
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
                  message: "\(gemma.partialBytes > 0 ? "Mancano" : "Gemma 4 pesa") \(ModelSize.text(GemmaFiles.bytes - gemma.partialBytes)) e questa connessione può avere un limite di dati. Se aspetti, il download parte da solo con il Wi-Fi.") {
            [DialogAction(title: "Scarica ora") { gemma.startDownload(wifiOnly: false) },
             DialogAction(title: "Aspetta il Wi-Fi", style: .strong) { gemma.startDownload(wifiOnly: true) }]
        }
    }
}

/// Come sta un modello del dispositivo; nelle Impostazioni con i suoi comandi, nell'introduzione li ha la pagina.
struct DeviceModelStatus: View {
    @Environment(AppModel.self) private var app
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let model: DeviceModel
    let install: ModelInstall
    /// Senza, niente comandi.
    var download: (() -> Void)?
    @State private var asksStop = false

    private struct Key: Hashable {
        let model: DeviceModel
        let kind: Int
    }

    var body: some View {
        let key = Key(model: model, kind: install.kind)
        ZStack(alignment: .top) {
            status
                .id(key)
                .transition(.fadeThrough)
        }
        .animation(Motion.spatial, value: key)
        .m3Dialog("Fermare il download?", isPresented: $asksStop,
                  message: "I \(ModelSize.text(app.smart.gemma.partialBytes)) già scaricati si cancellano, e la prossima volta si riparte da capo."
                      + (isGoingOn ? " Per continuare più tardi basta sospenderlo." : "")) {
            [.cancel("Indietro")]
                + (isGoingOn ? [DialogAction(title: "Sospendi") { app.smart.gemma.pauseDownload() }] : [])
                + [DialogAction(title: "Ferma", style: .destructive, action: stop)]
        }
    }

    private var isGoingOn: Bool { if case .arriving = install { true } else { false } }

    private func stop() {
        app.smart.gemma.stopDownload()
        host?.showToast("Download fermato.")
    }

    /// Annulla il download; se si perde qualcosa lo dice prima.
    private var stopButton: some View {
        Button("Ferma") { if app.smart.gemma.partialBytes < 1_000_000 { stop() } else { asksStop = true } }
            .buttonStyle(.m3(.dangerText))
    }

    @ViewBuilder
    private var status: some View {
        let gemma = app.smart.gemma
        let hasActions = download != nil
        switch install {
        case let .missing(action, detail, failed):
            StatusCell(icon: failed ? "alertCircle" : "download", title: failed ? "Non si è scaricato" : "Da scaricare", detail: detail, isProblem: failed) {
                if let download {
                    Button(action, action: download).buttonStyle(.m3(.filled))
                    if failed, model == .gemma, gemma.partialBytes > 0 { stopButton }
                }
            }
        case let .arriving(title, progress, detail):
            StatusCell(icon: model == .gemma ? "download" : "hourglass", title: title, detail: detail, isArriving: true, progress: progress) {
                if hasActions, model == .gemma, gemma.state != .checking {
                    Button("Sospendi") { gemma.pauseDownload() }.buttonStyle(.m3(.tonal))
                    stopButton
                }
            }
        case let .paused(progress, detail):
            StatusCell(icon: "pauseFill", title: "Download sospeso", detail: detail, isArriving: true, progress: progress, isStill: true) {
                if let download {
                    Button("Riprendi", action: download).buttonStyle(.m3(.filled))
                    stopButton
                }
            }
        case let .off(title, detail):
            StatusCell(icon: "info", title: title, detail: detail) { deleteGemma }
        case let .ready(title, detail):
            let smart = app.smart
            let error = smart.error(of: .device(model))
            if smart.isPaused {
                StatusCell(icon: "leaf", title: "In pausa",
                           detail: "L'\(ThisDevice.name) è in risparmio energetico: \(model.title) riprende da \(model == .apple ? "sola" : "solo") quando finisce, \(smart.meanwhile).") { deleteGemma }
            } else {
                StatusCell(icon: error == nil ? "checkCircle" : "alertCircle", title: error == nil ? title : "Non ha risposto", detail: error ?? detail,
                           isProblem: error != nil) { deleteGemma }
            }
        }
    }

    /// Anche quando si usa Apple Intelligence: scaricato, occupa comunque il suo spazio.
    @ViewBuilder
    private var deleteGemma: some View {
        if download != nil, app.smart.gemma.state == .ready {
            Button("Elimina Gemma 4") {
                app.smart.gemma.delete()
                host?.showToast("Gemma 4 eliminato.")
            }
            .buttonStyle(.m3(.dangerText))
        }
    }
}

/// Lo stato di chi legge il registro e, sotto, ciò che si può fare.
private struct StatusCell<Buttons: View>: View {
    let icon: String
    let title: String
    let detail: String?
    var isProblem = false
    /// Con la barra di avanzamento; `progress` è `nil` quando non si sa a che punto è.
    var isArriving = false
    var progress: Double?
    var isStill = false
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: detail == nil ? .center : .top, spacing: 16) {
                FormIcon(icon, color: isProblem ? Theme.error : Theme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.m3(16, weight: 600))
                        .foregroundStyle(Theme.ink)
                    if let detail {
                        Text(detail)
                            .font(.m3(14))
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if isArriving {
                WavyProgress(value: progress, total: 1, track: Theme.primary.opacity(0.24), isStill: isStill)
                    .padding(.top, 12)
            }
            Group(subviews: buttons()) { buttons in
                if !buttons.isEmpty {
                    FlowLayout(spacing: 8) { buttons }
                        .padding(.top, 12)
                }
            }
        }
        .padding(16)
    }
}

// MARK: - Servizio dell'utente

private struct CloudStatus: View {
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
        let error = smart.error(of: .cloud)
        // Una cella sola per i tre casi: se un errore arriva mentre si tocca un pulsante, il pulsante resta quello.
        let consent = smart.hasConsent
        StatusCell(icon: !consent ? "info" : error != nil ? "alertCircle" : "cloud",
                   // Il consenso di una versione che mandava meno cose non basta più.
                   title: !consent ? "È cambiato cosa esce dall'\(ThisDevice.name)" : error != nil ? "Il servizio non ha risposto" : smart.cloud.host,
                   detail: !consent ? "Finché non lo rivedi lavorano le regole." : error ?? "I testi che servono vanno lì, senza passare da BCW.",
                   isProblem: !consent || error != nil) {
            if !consent {
                Button("Rivedi cosa esce") { setup = .consent }
                    .buttonStyle(.m3(.filled))
            }
            Button("Modifica") { setup = .edit }
                .buttonStyle(.m3(.tonal))
            Button(isTesting ? "Provo…" : "Prova", action: test)
                .buttonStyle(.m3(.tonal))
                .disabled(isTesting)
            Button("Elimina la chiave") {
                withAnimation(Motion.spatial) { smart.deleteCloud() }
                host?.showToast("Chiave eliminata.")
            }
            .buttonStyle(.m3(.dangerText))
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
