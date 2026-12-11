import SwiftUI

// MARK: - Anteprima delle notifiche

/// Una notifica di iOS finta, con l'icona di BCW: per le anteprime delle Impostazioni e dell'introduzione.
/// Carattere e forme sono quelli delle notifiche di sistema, così si riconosce subito.
struct NotificationMock: View {
    let title: String
    let message: String
    var time = "ora"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AppIconPreview(choice: ThemeStore.shared.appIconChoice, mode: colorScheme == .dark ? .dark : .light, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Spacer(minLength: 0)
                    Text(time)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .contentTransition(.numericText())
                }
                Text(message)
                    .font(.system(size: 15))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.surfaceContainerLowest.opacity(colorScheme == .dark ? 0.72 : 0.82))
                .background(.ultraThinMaterial, in: .rect(cornerRadius: 24, style: .continuous))
                .shadow(color: Theme.shadow.opacity(0.12), radius: 10, y: 3)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Lo sfondo delle anteprime: come una schermata di blocco, una sfumatura nei colori del tema.
struct NotificationBackdrop<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 8) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(colors: [Theme.primaryContainer, Theme.tertiaryContainer.mix(Theme.surfaceContainerHigh, 0.3)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(.rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Anteprima delle notifiche")
    }
}

/// Anteprima del promemoria della sera prima, all'orario scelto e con o senza dettagli.
struct ReminderPreview: View {
    let hour: Int
    let enabled: Bool
    let hidingDetails: Bool

    private static let sample: (title: String, body: String) = (
        "Domani: verifica di fisica",
        "Fisica: capitolo 5, la dinamica\nMatematica: esercizi a pagina 112"
    )

    var body: some View {
        NotificationBackdrop {
            NotificationMock(title: hidingDetails ? "Domani: 1 verifica e 1 compito" : Self.sample.title,
                             message: hidingDetails ? "Apri BCW per i dettagli" : Self.sample.body,
                             time: "\(hour):00")
                .opacity(enabled ? 1 : 0.45)
                .saturation(enabled ? 1 : 0)
        }
        .animation(Motion.spatial, value: hidingDetails)
        .animation(Motion.effects, value: enabled)
        .animation(Motion.effects, value: hour)
    }
}

/// Anteprima delle novità e del promemoria (introduzione): tre notifiche, spente se il loro tipo è spento.
struct NotificationsOverviewPreview: View {
    let news: Bool
    let reminders: Bool
    let hidingDetails: Bool
    var reminderHour = 18

    var body: some View {
        let grade = NewsNotifications.sample(.grades, hidingDetails: hidingDetails)
        let notice = NewsNotifications.sample(.notices, hidingDetails: hidingDetails)
        NotificationBackdrop {
            NotificationMock(title: grade.title, message: grade.body)
                .modifier(PreviewState(on: news))
            NotificationMock(title: notice.title, message: notice.body, time: "5 min fa")
                .modifier(PreviewState(on: news))
            NotificationMock(title: hidingDetails ? "Domani: 1 verifica e 1 compito" : "Domani: verifica di fisica",
                             message: hidingDetails ? "Apri BCW per i dettagli" : "Fisica: capitolo 5, la dinamica",
                             time: "\(reminderHour):00")
                .modifier(PreviewState(on: reminders))
        }
        .animation(Motion.spatial, value: hidingDetails)
        .animation(Motion.effects, value: news)
        .animation(Motion.effects, value: reminders)
    }

    /// Una notifica di un tipo spento resta, sbiadita e in grigio: si capisce cosa si perde.
    private struct PreviewState: ViewModifier {
        let on: Bool

        func body(content: Content) -> some View {
            content
                .opacity(on ? 1 : 0.4)
                .saturation(on ? 1 : 0)
                .scaleEffect(on ? 1 : 0.97)
        }
    }
}

// MARK: - Impostazioni › Notifiche

/// Impostazioni › Notifiche: in alto le novità, poi i dettagli da nascondere e in fondo la sottopagina
/// dei promemoria (richiesta dell'utente, 4.1: prima i promemoria stavano in cima, sulla pagina).
struct NotificationSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var notificationsDenied = false
    /// "Aggiorna app in background" spento (o limitato) per BCW: le novità arrivano solo aprendola.
    @State private var backgroundRefreshUnavailable = false
    @State private var support: SupportTopic?

    var body: some View {
        @Bindable var preferences = model.preferences

        ListGroup("Novità", footer: "Una notifica per ogni novità, anche con BCW in secondo piano. È iOS a decidere quando aggiornare: possono arrivare in ritardo, e non arrivano se chiudi BCW dal selettore delle app.") {
            if !preferences.newsNotifications.isEmpty && backgroundRefreshUnavailable {
                Button {
                    Platform.openNotificationSettings()
                } label: {
                    ListRow("Aggiornamento in background spento",
                            subtitle: "Le notifiche arrivano solo aprendo BCW. Tocca per attivarlo nelle Impostazioni di iOS.",
                            titleColor: Theme.error) {
                        FormIcon("alertTriangle", color: Theme.error)
                    } trailing: {
                        Icon("externalLink", size: 18)
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
                .buttonStyle(.listRow)
            }
            ForEach(NewsKind.allCases) { kind in
                ToggleRow(kind.title, icon: kind.icon, isOn: Binding {
                    preferences.newsNotifications.contains(kind)
                } set: { isOn in
                    if isOn { enableNews(kind) } else { preferences.newsNotifications.remove(kind) }
                })
            }
            Button {
                support = .lateNotifications
            } label: {
                ListRow("Le notifiche arrivano in ritardo?", titleColor: Theme.primary) {
                    FormIcon("help", color: Theme.primary)
                } trailing: {
                    EmptyView()
                }
            }
            .buttonStyle(.listRow)
        }
        .onChange(of: preferences.newsNotifications) {
            NewsNotifications.scheduleBackgroundRefresh(model: model)
        }
        .onAppear { backgroundRefreshUnavailable = BackgroundRefresh.isUnavailable }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.backgroundRefreshStatusDidChangeNotification)) { _ in
            backgroundRefreshUnavailable = BackgroundRefresh.isUnavailable
        }
        .supportSheet(item: $support)

        ListGroup("Privacy", footer: "Le notifiche dicono solo cosa c'è di nuovo, per esempio «Nuovo voto di matematica»: il resto lo vedi aprendo BCW. Utile per la privacy, o per non rovinarti la sorpresa.") {
            ToggleRow("Nascondi i dettagli", subtitle: "Niente voti, testi o docenti nelle notifiche", icon: "visibilityOff",
                      isOn: $preferences.notificationsHideDetails)
        }
        .onChange(of: preferences.notificationsHideDetails) {
            // I promemoria già programmati vanno riscritti.
            Task { await model.rescheduleReminders() }
        }

        ListGroup {
            NavigationLink {
                ReminderSettingsView()
            } label: {
                NavigationRow("Promemoria", subtitle: preferences.homeworkReminders
                              ? "La sera prima, alle \(preferences.reminderHour):00" : "Spenti", icon: "bell")
            }
            .buttonStyle(.listRow)
        }
        .m3Dialog("Notifiche disattivate", isPresented: $notificationsDenied,
                  message: "Per ricevere le notifiche consentile a BCW nelle Impostazioni di iOS.") {
            [.cancel("OK"), DialogAction(title: "Apri Impostazioni", style: .strong) {
                Platform.openNotificationSettings()
            }]
        }
    }

    /// Attiva un tipo di novità chiedendo prima il permesso per le notifiche.
    private func enableNews(_ kind: NewsKind) {
        model.preferences.newsNotifications.insert(kind)
        Task {
            if !(await Reminders.requestAuthorization()) {
                notificationsDenied = true
                model.preferences.newsNotifications.remove(kind)
            }
        }
    }
}

/// Impostazioni › Notifiche › Promemoria (dallo schema dell'utente, 4.1): in alto l'anteprima della
/// notifica, sotto l'interruttore, l'orario e l'esportazione dell'agenda.
struct ReminderSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var notificationsDenied = false

    var body: some View {
        @Bindable var preferences = model.preferences
        ScrollView {
            VStack(spacing: 24) {
                ReminderPreview(hour: preferences.reminderHour, enabled: preferences.homeworkReminders,
                                hidingDetails: preferences.notificationsHideDetails)

                ListGroup(footer: "Ricevi una notifica la sera prima di ogni compito o verifica. I compiti segnati come fatti vengono saltati.") {
                    ToggleRow("Promemoria compiti e verifiche", icon: "bell", isOn: $preferences.homeworkReminders)
                }

                ListGroup {
                    // Sempre al suo posto (come nello schema), spenta finché i promemoria sono spenti.
                    SelectRow("Orario", icon: "clock", selection: $preferences.reminderHour,
                              options: (14...22).map { ($0, "\($0):00", nil) })
                        .disabled(!preferences.homeworkReminders)
                        .opacity(preferences.homeworkReminders ? 1 : 0.5)
                    ShareLink(item: AgendaCalendarFile(events: model.agenda.filter { $0.begin >= Date().startOfDay },
                                                       reminderHour: preferences.homeworkReminders ? preferences.reminderHour : nil),
                              preview: SharePreview("Agenda di BCW")) {
                        ListRow("Esporta l'agenda nel Calendario", titleColor: Theme.primary, leading: {
                            FormIcon("calendarPlus", color: Theme.primary)
                        }, trailing: { EmptyView() })
                    }
                    .buttonStyle(.listRow)
                }
                .animation(Motion.spatial, value: preferences.homeworkReminders)
            }
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome("Promemoria", style: .inline)
        .onChange(of: preferences.homeworkReminders) { _, enabled in
            Task {
                if enabled, !(await Reminders.requestAuthorization()) {
                    notificationsDenied = true
                    model.preferences.homeworkReminders = false
                }
                await model.rescheduleReminders()
            }
        }
        .onChange(of: preferences.reminderHour) { Task { await model.rescheduleReminders() } }
        .m3Dialog("Notifiche disattivate", isPresented: $notificationsDenied,
                  message: "Per ricevere i promemoria consenti le notifiche a BCW nelle Impostazioni di iOS.") {
            [.cancel("OK"), DialogAction(title: "Apri Impostazioni", style: .strong) {
                Platform.openNotificationSettings()
            }]
        }
    }
}

// MARK: - Introduzione › Scegli le novità

/// "Scegli le novità" dell'introduzione (richiesta dell'utente, 4.1): ogni tipo di novità acceso o spento
/// come in Impostazioni › Notifiche, e i dettagli da nascondere. In cima un'anteprima, perché sotto il
/// foglio quella della pagina non si vede.
struct NewsChoicesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var notificationsDenied = false

    var body: some View {
        @Bindable var preferences = model.preferences
        let grade = NewsNotifications.sample(.grades, hidingDetails: preferences.notificationsHideDetails)
        let notice = NewsNotifications.sample(.notices, hidingDetails: preferences.notificationsHideDetails)
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    NotificationBackdrop {
                        NotificationMock(title: grade.title, message: grade.body)
                            .modifier(PreviewState(on: preferences.newsNotifications.contains(.grades)))
                        NotificationMock(title: notice.title, message: notice.body, time: "5 min fa")
                            .modifier(PreviewState(on: preferences.newsNotifications.contains(.notices)))
                    }
                    .animation(Motion.spatial, value: preferences.notificationsHideDetails)
                    .animation(Motion.effects, value: preferences.newsNotifications)

                    ListGroup("Novità", footer: "Una notifica per ogni novità, anche con BCW chiusa.") {
                        ForEach(NewsKind.allCases) { kind in
                            ToggleRow(kind.title, icon: kind.icon, isOn: binding(kind))
                        }
                    }

                    ListGroup("Privacy", footer: "Le notifiche dicono solo cosa c'è di nuovo: utile per la privacy, o per non rovinarti la sorpresa. Vale anche per i promemoria.") {
                        ToggleRow("Nascondi i dettagli", subtitle: "Niente voti, testi o docenti", icon: "visibilityOff",
                                  isOn: $preferences.notificationsHideDetails)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .sheetChrome("Novità", leading: .close { dismiss() })
            // Dentro il foglio (sotto il suo `overlayHost`): fuori il dialogo finirebbe dietro.
            .m3Dialog("Notifiche disattivate", isPresented: $notificationsDenied,
                      message: "Per ricevere le notifiche consentile a BCW nelle Impostazioni di iOS.") {
                [.cancel("OK"), DialogAction(title: "Apri Impostazioni", style: .strong) { Platform.openNotificationSettings() }]
            }
        }
        .m3Sheet()
    }

    /// Accendendo un tipo iOS chiede il permesso; se viene negato, si rispegne.
    private func binding(_ kind: NewsKind) -> Binding<Bool> {
        Binding {
            model.preferences.newsNotifications.contains(kind)
        } set: { isOn in
            guard isOn else {
                model.preferences.newsNotifications.remove(kind)
                return
            }
            model.preferences.newsNotifications.insert(kind)
            Task {
                if !(await Reminders.requestAuthorization()) {
                    model.preferences.newsNotifications.remove(kind)
                    notificationsDenied = true
                }
            }
        }
    }

    /// Una notifica di un tipo spento resta, sbiadita e in grigio, come in `NotificationsOverviewPreview`.
    private struct PreviewState: ViewModifier {
        let on: Bool

        func body(content: Content) -> some View {
            content
                .opacity(on ? 1 : 0.4)
                .saturation(on ? 1 : 0)
                .scaleEffect(on ? 1 : 0.97)
        }
    }
}
