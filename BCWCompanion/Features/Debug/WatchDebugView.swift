#if !APPSTORE
import SwiftUI
import WidgetKit

/// Impostazioni › Debug di BCW Companion, solo nella build GitHub: prove della pagina Adesso, ora simulata,
/// BCW+ come nell'App Store, rete, demo, complicazioni, notifiche, collegamento con l'iPhone e diagnostica.
/// Le prove sono in `DebugOverrides`.
struct WatchDebugView: View {
    @Environment(AppModel.self) private var model
    @Bindable private var overrides = DebugOverrides.shared
    @State private var link = CompanionLink.shared
    @State private var notificationKind: NewsKind? = .grades
    @State private var permission = "…"
    @State private var complications: Int?
    /// Esito dell'ultimo comando, sotto il gruppo che l'ha dato.
    @State private var result: (section: Section, text: String)?

    private enum Section { case data, complications, notifications, phone }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                // Sempre presente: comparendo solo con una prova attiva spostava la voce appena toccata.
                WatchListGroup {
                    action("Togli tutte le prove", color: overrides.isActive ? Theme.error : Theme.secondaryInk) {
                        overrides.reset()
                    }
                    .disabled(!overrides.isActive)
                }
                now
                plus
                data
                complicationsSection
                notifications
                phone
                diagnostics
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Debug")
        .watchBackground()
        .task { await refreshStatus() }
    }

    // MARK: Adesso e orario

    @ViewBuilder
    private var now: some View {
        WatchEyebrow("Adesso e orario")
        WatchListGroup {
            WatchChoiceRow(title: "Adesso mostra", shortTitle: "Adesso", selection: $overrides.scene,
                           options: DebugOverrides.NowScene.allCases.map { ($0, $0.title) })
            WatchRow {
                Toggle(isOn: Binding(get: { overrides.clockOffset != nil },
                                     set: { overrides.setClock(minute: $0 ? TimeOfDay.minutes(of: .now) : nil) })) {
                    rowTitle("Ora simulata")
                }
                .tint(Theme.primary)
            }
            if let minute = overrides.nowMinute {
                ClockStepper(minute: minute) { overrides.setClock(minute: $0) }
            }
        }
        WatchFootnote("L'evento finto e l'ora simulata valgono finché l'app resta aperta.")
    }

    // MARK: BCW+

    @ViewBuilder
    private var plus: some View {
        WatchEyebrow("BCW+").padding(.top, 4)
        WatchListGroup {
            WatchChoiceRow(title: "Build", selection: $overrides.plus,
                           options: DebugOverrides.PlusState.allCases.map { ($0, $0.title) })
        }
        WatchFootnote("Senza BCW+ resta solo la schermata dell'acquisto, che qui è finto e riesce subito.")
    }

    // MARK: Rete, dati e demo

    @ViewBuilder
    private var data: some View {
        WatchEyebrow("Rete, dati e demo").padding(.top, 4)
        WatchListGroup {
            WatchChoiceRow(title: "Rete", selection: $overrides.network,
                           options: DebugOverrides.Network.allCases.map { ($0, $0.title) })
            action(model.isRefreshing ? "Aggiornamento…" : "Aggiorna tutto") { Task { await model.refreshAll() } }
            action("Svuota la cache e aggiorna") {
                model.client?.cache.clear()
                Task { await model.refreshAll() }
                result = (.data, "Cache svuotata.")
            }
            action("Errore di prova in Altro") {
                model.lastError = "Errore di prova dal menu di debug."
                result = (.data, "L'errore resta in Altro fino al prossimo aggiornamento.")
            }
            if model.isDemo {
                action("Crea l'orario della demo") {
                    Task {
                        let created = await DebugTimetable.createDemoTable(model: model)
                        result = (.data, created ? "Orario creato dalle lezioni della demo." : "La demo ha già un orario.")
                    }
                }
            } else {
                action("Apri la demo") { model.startDemo() }
            }
            NavigationLink {
                WatchLoginView()
            } label: {
                linkRow("Schermata di accesso")
            }
            .buttonStyle(.watchRow)
        }
        outcome(.data)
    }

    // MARK: Complicazioni

    @ViewBuilder
    private var complicationsSection: some View {
        WatchEyebrow("Complicazioni").padding(.top, 4)
        WatchListGroup {
            WatchRow {
                Toggle(isOn: $overrides.widgetNowLesson) { rowTitle("Lezione in corso") }
                    .tint(Theme.primary)
            }
            action("Ricarica") {
                WatchDiagnostics.reloadComplications(model: model)
                result = (.complications, "Complicazioni ricaricate.")
            }
            value("Sul quadrante", complications.map(String.init) ?? "…")
            value("Istantanea", WatchDiagnostics.snapshot(model))
        }
        outcome(.complications)
    }

    // MARK: Notifiche

    @ViewBuilder
    private var notifications: some View {
        WatchEyebrow("Notifiche").padding(.top, 4)
        WatchListGroup {
            value("Permesso", permission)
            WatchChoiceRow(title: "Notifica di prova", shortTitle: "Notifica", selection: $notificationKind,
                           options: NewsKind.allCases.map { (Optional($0), $0.title) } + [(nil, "Promemoria")])
            action("Invia tra 5 secondi") {
                Task {
                    _ = await Reminders.requestAuthorization()
                    let sent = await NewsNotifications.sendTest(notificationKind,
                                                                hidingDetails: model.preferences.notificationsHideDetails)
                    result = (.notifications, sent ? "Arriva tra 5 secondi." : "Le notifiche di BCW Companion sono spente.")
                    await refreshStatus()
                }
            }
            action("Rendi nuove le ultime novità") {
                guard NewsNotifications.forgetLatest(model: model) > 0 else {
                    result = (.notifications, "Serve un account vero, con dati già scaricati.")
                    return
                }
                result = (.notifications, "Aggiornamento in corso: arrivano i tipi attivi.")
                Task { await model.refreshAll() }
            }
            action("Aggiornamento in background") {
                result = (.notifications, "In corso…")
                Task {
                    await BackgroundRefresh.run(model: model)
                    result = (.notifications, "Aggiornamento in background eseguito.")
                }
            }
        }
        outcome(.notifications)
    }

    // MARK: iPhone

    @ViewBuilder
    private var phone: some View {
        WatchEyebrow("iPhone").padding(.top, 4)
        WatchListGroup {
            value("Stato", WatchDiagnostics.phone)
            value("Ultimo contatto", link.lastReceived?.formatted(date: .abbreviated, time: .standard) ?? "Mai")
            action("Prova il collegamento", detail: pingText) { link.debugPing() }
            action("Sincronizza ora") {
                link.debugSyncNow()
                result = (.phone, "Impostazioni e orari inviati all'iPhone.")
            }
            action("Invia la diagnostica all'iPhone") {
                link.debugSendStatus()
                result = (.phone, "La trovi in BCW sull'iPhone, in Impostazioni › Debug.")
            }
        }
        outcome(.phone)
    }

    private var pingText: String? {
        switch link.ping {
        case .none: nil
        case .waiting: "In attesa…"
        case .answered(let milliseconds): "Risposta in \(milliseconds) ms"
        case .failed: "Nessuna risposta"
        }
    }

    // MARK: Diagnostica

    @ViewBuilder
    private var diagnostics: some View {
        WatchEyebrow("Diagnostica").padding(.top, 4)
        WatchListGroup {
            value("Versione", WatchDiagnostics.appVersion)
            value("Build compilata", BuildVariant.compiled.title)
            value("Sistema", "watchOS \(WKInterfaceDevice.current().systemVersion)")
            value("Modello", WatchDiagnostics.deviceModel)
            value("Schermo", WatchDiagnostics.screen)
            value("Accesso", WatchDiagnostics.account(model))
            value("App Group", AppGroup.isAvailable ? "Disponibile" : "Nessuno")
        }
    }

    private func refreshStatus() async {
        permission = await WatchDiagnostics.notificationPermission()
        complications = (try? await WidgetCenter.shared.currentConfigurations())?.count
    }

    // MARK: Righe

    private func rowTitle(_ text: String, color: Color = Theme.ink) -> some View {
        Text(text)
            .font(.m3(13, weight: 550))
            .foregroundStyle(color)
    }

    private func action(_ title: String, detail: String? = nil, color: Color = Theme.primary,
                        perform: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            perform()
        } label: {
            WatchRow {
                VStack(alignment: .leading, spacing: 1) {
                    rowTitle(title, color: color)
                    if let detail {
                        Text(detail)
                            .font(.m3(11))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
            }
        }
        .buttonStyle(.watchRow)
    }

    private func linkRow(_ title: String) -> some View {
        WatchRow {
            HStack(spacing: 6) {
                rowTitle(title)
                Spacer(minLength: 0)
                Icon("chevronRight", size: 14)
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
    }

    private func value(_ title: String, _ value: String) -> some View {
        WatchRow {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.m3(11, weight: 600))
                    .foregroundStyle(Theme.secondaryInk)
                Text(value)
                    .font(.m3(13))
                    .foregroundStyle(Theme.ink)
            }
        }
    }

    @ViewBuilder
    private func outcome(_ section: Section) -> some View {
        if let result, result.section == section { WatchFootnote(result.text) }
    }
}

/// L'ora simulata con due pulsanti da 10 minuti.
private struct ClockStepper: View {
    let minute: Int
    let set: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            step("−10", by: -10, label: "Dieci minuti prima")
            Text(TimeOfDay.string(minute))
                .font(.numeral(18))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            step("+10", by: 10, label: "Dieci minuti dopo")
        }
        .padding(8)
    }

    private func step(_ title: String, by amount: Int, label: String) -> some View {
        Button {
            Haptics.selection()
            set(minute + amount)
        } label: {
            Text(title)
                .font(.numeral(14))
                .foregroundStyle(Theme.onSecondaryContainer)
                .frame(width: 44, height: 34)
                .background(Theme.secondaryContainer, in: .rect(cornerRadius: Theme.radii.m, style: .continuous))
        }
        .buttonStyle(.watchRow)
        .accessibilityLabel(label)
    }
}

/// Nella build GitHub, in fondo alle Impostazioni, solo dopo 7 tocchi su "Versione" (o acceso dall'iPhone): l'interruttore
/// e la voce del menu di debug. Spegnendo l'interruttore la sezione sparisce tutta (richiesta dell'utente, dicembre 2026).
struct WatchDebugSettingsSection: View {
    @Bindable private var overrides = DebugOverrides.shared

    var body: some View {
        if overrides.menuVisible {
            WatchEyebrow("Build GitHub")
                .padding(.top, 4)
            WatchListGroup {
                WatchRow {
                    Toggle(isOn: $overrides.menuVisible.animation(Motion.spatial)) {
                        WordText("Mostra il menu di debug", size: 13, weight: 550)
                            .foregroundStyle(Theme.ink)
                    }
                    .tint(Theme.primary)
                }
                NavigationLink {
                    WatchDebugView()
                } label: {
                    WatchRow {
                        HStack(spacing: 6) {
                            Text("Debug")
                                .font(.m3(13, weight: 550))
                                .foregroundStyle(Theme.ink)
                            Spacer(minLength: 0)
                            Icon("chevronRight", size: 14)
                                .foregroundStyle(Theme.secondaryInk)
                        }
                    }
                }
                .buttonStyle(.watchRow)
            }
        }
    }
}
#endif
