import SwiftUI

/// Impostazioni per creare una bozza dell'orario dalle lezioni registrate.
struct TimetableGeneratorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var settings = GenerationSettings()
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var loaded = false

    private var store: TimetableStore { model.timetable }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TimetableGenerationFields(settings: $settings, hoursFooter: hoursFooter)

                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            Task { await generate() }
                        } label: {
                            Label {
                                Text("Crea l'anteprima")
                            } icon: {
                                if isGenerating { InlineProgress(tint: Theme.onPrimary) } else { Icon("wand") }
                            }
                        }
                        .buttonStyle(.m3(.filled, size: .m, wide: true))
                        .disabled(isGenerating)
                        ListFooter("BCW guarda in quale ora si è svolta ogni materia, settimana per settimana, e tiene quelle che si ripetono, ignorando supplenze isolate. Vedrai l'anteprima prima di applicarla.")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .sheetChrome("Genera l'orario", leading: .close { dismiss() })
            .m3Dialog("Impossibile creare l'orario", isPresented: Binding(get: { errorMessage != nil },
                                                                        set: { if !$0 { errorMessage = nil } }),
                      message: errorMessage) {
                [.cancel("OK")]
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                settings = store.draft?.settings ?? store.timetable.generation
                #if DEBUG
                // Per gli screenshot: `-BCWGeneratorBreaks N` aggiunge N intervalli.
                let extra = UserDefaults.standard.integer(forKey: "BCWGeneratorBreaks")
                for index in 0..<extra { settings.breaks.append(.init(start: 9 * 60 + 50 + index * 120, duration: 10)) }
                #endif
            }
        }
        .m3Sheet(size: .page)
    }

    private var hoursFooter: String {
        let aligned = settings.firstHourStart % 30 == 0 && (settings.hourLength == 30 || settings.hourLength == 60)
        if store.alignment == .automatic && !aligned {
            return "Con questi orari BCW tiene gli orari esatti: applicando la bozza l'orario passerà da solo dall'allineamento automatico a quello libero, che si cambia in Modifica orario."
        }
        return "Classeviva registra solo in quale ora della giornata si svolge una lezione: l'orario si ricava da qui."
    }

    private func generate() async {
        isGenerating = true
        defer { isGenerating = false }
        do {
            let draft = try await model.makeTimetableDraft(settings: settings)
            withAnimation(Motion.spatial) { store.draft = draft }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Le impostazioni della generazione (ore di lezione e intervalli), nel foglio e nell'introduzione.
struct TimetableGenerationFields: View {
    @Binding var settings: GenerationSettings
    let hoursFooter: String

    var body: some View {
        ListGroup("Ore di lezione", footer: hoursFooter) {
            ListRow("Inizio della prima ora") {
                TimeField(minutes: $settings.firstHourStart)
            }
            StepperRow(title: "Durata di un'ora", value: $settings.hourLength, range: 30...120, step: 5) { "\($0) min" }
            SelectRow("Lezioni da esaminare", selection: $settings.weeks,
                      options: [(2, "Ultime 2 settimane", nil), (4, "Ultime 4 settimane", nil), (6, "Ultime 6 settimane", nil),
                                (10, "Ultime 10 settimane", nil), (0, "Tutto l'anno", nil)])
        }

        TimetableBreaksGroup(breaks: $settings.breaks,
                             suggestedStart: settings.firstHourStart + settings.hourLength * 3 - 10)
    }
}

/// Gli intervalli fissi da aggiungere ogni giorno di scuola: nella generazione dalle lezioni e
/// nell'importazione da Class Timetable (richiesta dell'utente, 4.1).
struct TimetableBreaksGroup: View {
    @Binding var breaks: [GenerationSettings.BreakRule]
    /// Inizio proposto per il primo intervallo; i successivi due ore dopo il precedente.
    let suggestedStart: Int

    var body: some View {
        ListGroup("Intervalli", footer: "Facoltativi: compaiono sopra le lezioni nei giorni in cui c'è scuola a quell'ora, senza cambiarne la durata. Per toglierne uno usa il pulsante rosso accanto.") {
            ForEach($breaks) { $rule in
                breakRow($rule)
            }
            ButtonRow("Aggiungi intervallo", icon: "coffee") {
                let after = breaks.last.map { $0.start + 120 } ?? suggestedStart
                withAnimation(Motion.spatial) { breaks.append(.init(start: min(max(0, after), 23 * 60), duration: 10)) }
            }
            if !breaks.isEmpty {
                ButtonRow("Rimuovi gli intervalli", icon: "trash", destructive: true) {
                    withAnimation(Motion.spatial) { breaks = [] }
                }
            }
        }
    }

    /// Un intervallo: inizio, durata e il pulsante per toglierlo.
    private func breakRow(_ rule: Binding<GenerationSettings.BreakRule>) -> some View {
        let id = rule.wrappedValue.id
        let number = (breaks.firstIndex { $0.id == id } ?? 0) + 1
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                FormIcon("coffee")
                Text("Intervallo \(number)")
                    .font(.m3(16, weight: 500))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
                IconButton("minusCircle", label: "Rimuovi l'intervallo", kind: .danger, size: 32) {
                    withAnimation(Motion.spatial) { breaks.removeAll { $0.id == id } }
                }
                .help("Rimuovi questo intervallo")
            }
            HStack(spacing: 12) {
                TimeField(minutes: rule.start)
                Spacer(minLength: 0)
                M3Stepper(value: rule.duration, range: 5...60, step: 5) { "\($0) min" }
            }
            .padding(.leading, 40)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Impostazioni

/// Attività in diretta "Orario di oggi": avvio automatico (solo su questo dispositivo) e, se iOS le
/// ha spente per BCW, la strada per riaccenderle.
private struct LiveActivitySettingsGroup: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = model.liveActivities
        // L'iPad non ha la Dynamic Island: l'attività sta solo nella schermata di blocco.
        let places = WindowClass.isPad ? "nella schermata di blocco" : "nella schermata di blocco e nella Dynamic Island"
        ListGroup("Schermata di blocco", footer: live.areActivitiesEnabled
            ? "La lezione in corso e il tempo che manca \(places), nei giorni di lezione. Si avvia anche dalla card di oggi, e ogni evento può fare eccezione. Solo su questo dispositivo."
            : "Le attività in diretta di BCW sono spente nelle Impostazioni di iOS (BCW › Attività in diretta).") {
            ToggleRow("Attività in diretta", subtitle: "Si avvia da sola nei giorni di lezione", icon: "lockClock",
                      isOn: Bindable(model.preferences).liveActivities)
                .disabled(!live.areActivitiesEnabled)
            // Solo per la Dynamic Island, che sull'iPad non c'è.
            if !WindowClass.isPad {
                ToggleRow("Tempo in formato compatto", subtitle: "Ai lati della fotocamera: 1h39, 45min, 15s", icon: "timer",
                          isOn: Bindable(model.preferences).liveActivityCompactTime)
                    .disabled(!live.areActivitiesEnabled)
            }
            if !live.areActivitiesEnabled {
                ButtonRow("Apri le Impostazioni di iOS", icon: "externalLink") { Platform.openNotificationSettings() }
            }
        }
        .onChange(of: model.preferences.liveActivities) { model.liveActivities.sync() }
        .onChange(of: model.preferences.liveActivityCompactTime) { model.liveActivities.sync() }
    }
}

/// Impostazioni dell'orario: allineamento, backup e sincronizzazione con l'account BCW.
struct TimetableSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var exportDocument: TimetableBackupDocument?
    @State private var importing = false
    @State private var pendingBackup: TimetableBackup?
    @State private var firstConfirmation = false
    @State private var secondConfirmation = false
    @State private var confirmingDeleteAll = false
    @State private var result: (title: String, message: String)?
    @State private var signingIn = false
    @State private var importingClassTimetable = false

    private var store: TimetableStore { model.timetable }

    var body: some View {
        let locked = !PlusStore.shared.isUnlocked
        // Build dell'App Store senza BCW+: le impostazioni restano, ma l'orario è bloccato.
        if locked {
            ListGroup(footer: "L'orario, con l'attività in diretta e i widget, si sblocca con BCW+: un pagamento unico di \(PlusStore.shared.price).") {
                Button {
                    PlusStore.shared.presentPaywall()
                } label: {
                    NavigationRow("L'orario richiede BCW+", subtitle: "Scopri BCW+", icon: "lock", tint: Theme.primary)
                }
                .buttonStyle(.listRow)
            }
        }
        ListGroup("Scheda", footer: "Nascosta, la scheda sparisce dalla barra, ma widget e attività in diretta continuano a usare l'orario. Per riaverla torna qui.") {
            ToggleRow("Mostra la scheda Orario", icon: "timetable", isOn: Bindable(model.preferences).showsTimetableTab)
        }

        // Senza BCW+ il resto si vede ma non si tocca (richiesta dell'utente, 4.0): restano attivi solo
        // l'invito a BCW+ e "Mostra la scheda Orario".
        timetableOptions
            .disabled(locked)
            .opacity(locked ? 0.5 : 1)
    }

    /// Tutto ciò che riguarda l'orario vero e proprio (spento senza BCW+).
    @ViewBuilder
    private var timetableOptions: some View {
        ListGroup("Vista e allineamento", footer: "Automatico: gli eventi iniziano all'ora o alla mezz'ora e durano 30 o 60 minuti. Libero: qualsiasi orario. Le verifiche nascoste sono nel menu ⋯ dell'orario.") {
            TimetableAlignmentPicker()
            ToggleRow("Mostra le verifiche nella lista", icon: "test", isOn: Bindable(model.preferences).timetableShowsTests)
        }

        ListGroup("Oggi", footer: "La card mostra l'evento in corso o il prossimo, con il pulsante dell'attività in diretta. Nascosta, l'attività si avvia comunque da sola.") {
            ToggleRow("Card dell'evento in corso", subtitle: "In cima all'orario di oggi", icon: "schedule",
                      isOn: Bindable(model.preferences).timetableShowsNowCard)
        }

        LiveActivitySettingsGroup()

        ListGroup("Backup dell'orario", footer: "\(model.isCloud && model.preferences.syncs(.timetable) ? "L'orario si sincronizza con il tuo account BCW." : "L'orario è salvato solo su questo dispositivo.") Il backup contiene eventi, colori, note e file; importarlo sostituisce l'orario attuale.") {
            ButtonRow("Esporta un backup dell'orario", icon: "upload") { export() }
                .disabled(store.owner == nil)
            ButtonRow("Importa un backup…", icon: "download") { importing = true }
                .disabled(store.owner == nil)
            ButtonRow("Elimina l'orario", icon: "trash", destructive: true) { confirmingDeleteAll = true }
                .disabled(store.timetable.isEmpty)
        }
        // Le finestre di esportazione e importazione.
        .fileExporter(isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
                      document: exportDocument, contentType: .json,
                      defaultFilename: TimetableBackupDocument.defaultFilename) { outcome in
            switch outcome {
            case .success:
                result = ("Backup esportato", "Potrai importarlo da qui in qualsiasi momento, anche su un altro dispositivo.")
            case let .failure(error):
                result = ("Esportazione non riuscita", error.localizedDescription)
            }
            exportDocument = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { outcome in
            switch outcome {
            case let .success(url):
                read(url)
            case let .failure(error):
                result = ("Importazione non riuscita", error.localizedDescription)
            }
        }
        // Prima conferma: cosa c'è nel backup e cosa verrà sostituito.
        .m3Dialog("Importare questo orario?", isPresented: $firstConfirmation,
                  message: pendingBackup.map(firstMessage)) {
            [DialogAction.cancel { pendingBackup = nil },
             DialogAction(title: "Continua", style: .strong) {
                Task {
                    // La seconda conferma arriva dopo che la prima si è chiusa.
                    try? await Task.sleep(for: .milliseconds(350))
                    secondConfirmation = true
                }
            }]
        }
        // Seconda conferma: l'operazione non si può annullare.
        .m3Dialog("Sostituire l'orario attuale?", isPresented: $secondConfirmation,
                  message: store.timetable.isEmpty
                  ? "Colori, palette e impostazioni dell'orario di questo account verranno sostituiti da quelli del backup."
                  : "L'orario attuale, con note, file, verifiche, colori e palette, verrà eliminato per sempre. Se vuoi conservarlo, annulla ed esportane prima un backup.") {
            [DialogAction.cancel { pendingBackup = nil },
             DialogAction(title: "Sostituisci", style: .destructive) {
                if let backup = pendingBackup { restore(backup) }
            }]
        }
        .m3Dialog(result?.title ?? "", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } }),
                  message: result?.message) {
            [.cancel("OK")]
        }
        .m3Dialog("Eliminare l'orario?", isPresented: $confirmingDeleteAll,
                  message: "Verranno eliminati tutti gli eventi con note, file e verifiche segnate. Colori e palette salvati restano.") {
            [.cancel(), DialogAction(title: "Elimina l'orario", style: .destructive) { store.deleteAll() }]
        }

        // Da un'altra app (richiesta dell'utente, 4.1): gli orari esportati da Class Timetable.
        ListGroup("Da un'altra app", footer: "Gli orari esportati da Class Timetable (file .timetable), con i loro colori se vuoi. Prima di importarlo vedi un'anteprima.") {
            ButtonRow("Importa da Class Timetable…", icon: "download") { importingClassTimetable = true }
                .disabled(store.owner == nil)
        }
        .classTimetableImporter(isPresented: $importingClassTimetable)

        if model.isCloud {
            ListGroup("Sincronizzazione", footer: model.isDemo
                      ? "L'orario della demo non si sincronizza."
                      : "L'orario di questo account, con i file allegati, si sincronizza con l'account BCW \(model.cloud?.user.username ?? "").") {
                ButtonRow("Sincronizza ora", icon: "refresh") {
                    Task {
                        await model.cloudSync.flush()
                        await model.refreshCloud(force: true)
                    }
                }
                .disabled(model.isDemo || model.cloudSync.status == .syncing)
            }
        } else {
            ListGroup("Sincronizzazione", footer: "Con un account BCW l'orario, con i file, si sincronizza su tutti i tuoi dispositivi e sul web.") {
                ButtonRow("Accedi con un account BCW…", icon: "cloud") { signingIn = true }
            }
            .sheet(isPresented: $signingIn) { CloudLoginSheet(registering: false) }
        }
    }

    private func export() {
        do {
            exportDocument = TimetableBackupDocument(data: try store.makeBackup())
        } catch {
            result = ("Esportazione non riuscita", error.localizedDescription)
        }
    }

    private func read(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingBackup = try TimetableStore.readBackup(data)
            firstConfirmation = true
        } catch {
            result = ("Importazione non riuscita", error.localizedDescription)
        }
    }

    private func firstMessage(_ backup: TimetableBackup) -> String {
        let events = backup.timetable.entries.count
        let files = backup.files.count
        let current = store.timetable.entries.count
        var text = "Il backup del \(backup.exportedAt.it("dMMMMyyyy")) contiene \(events == 1 ? "1 evento" : "\(events) eventi")"
        if files > 0 { text += " e \(files == 1 ? "1 file" : "\(files) file")" }
        text += ". "
        text += current > 0
            ? "Il tuo orario attuale (\(current == 1 ? "1 evento" : "\(current) eventi")) verrà sostituito."
            : "Il tuo orario attuale è vuoto."
        return text
    }

    private func restore(_ backup: TimetableBackup) {
        let outcome: (title: String, message: String)
        do {
            try store.restore(backup)
            let events = store.timetable.entries.count
            outcome = ("Orario importato", "Ora l'orario contiene \(events == 1 ? "1 evento" : "\(events) eventi").")
        } catch {
            outcome = ("Importazione non riuscita", error.localizedDescription)
        }
        pendingBackup = nil
        Task {
            // L'esito compare dopo che la conferma si è chiusa.
            try? await Task.sleep(for: .milliseconds(350))
            result = outcome
        }
    }
}
