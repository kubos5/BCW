import SwiftUI

/// Impostazioni di BCW Companion. Di serie sono le stesse dell'iPhone (si cambiano da tutti e due);
/// con "Uguali all'iPhone" spento restano solo su questo orologio (tranne i compiti fatti e l'orario, che
/// passano sempre). Le stesse si cambiano anche da Impostazioni › Companion sull'iPhone.
struct WatchSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var theme = ThemeStore.shared
    @State private var plus = PlusStore.shared

    var body: some View {
        @Bindable var preferences = model.preferences
        ScrollView {
            VStack(spacing: 8) {
                WatchListGroup {
                    toggle("Uguali all'iPhone", isOn: $preferences.companionSharesSettings)
                }
                WatchFootnote(preferences.companionSharesSettings
                              ? "Colori, voti, orario e notifiche cambiano insieme su iPhone e Apple Watch."
                              : "Le impostazioni valgono solo qui. Compiti fatti e orario passano comunque.")

                WatchEyebrow("Aspetto")
                    .padding(.top, 4)
                AccentGrid(theme: theme)
                WatchListGroup {
                    WatchChoiceRow(title: "Stile dei colori", shortTitle: "Stile", selection: $theme.colorStyle,
                                   options: ColorStyle.allCases.map { ($0, $0.title) })
                    WatchChoiceRow(title: "Contrasto", selection: $theme.contrast,
                                   options: ContrastLevel.allCases.map { ($0, $0.title) })
                }

                WatchEyebrow("Voti")
                    .padding(.top, 4)
                WatchListGroup {
                    WatchChoiceRow(title: "Calcolo della media", shortTitle: "Media", selection: $preferences.averageMode,
                                   options: AverageMode.allCases.map { ($0, $0.title) })
                    toggle("Media ponderata", isOn: $preferences.weightedAverage)
                }

                WatchEyebrow("Orario e compiti")
                    .padding(.top, 4)
                WatchListGroup {
                    toggle("Verifiche di Classeviva nell'orario", isOn: $preferences.timetableShowsTests)
                    toggle("Nascondi i compiti fatti", isOn: $preferences.hideCompletedHomework)
                }

                WatchEyebrow("Notifiche")
                    .padding(.top, 4)
                WatchListGroup {
                    ForEach(NewsKind.allCases) { kind in
                        toggle(kind.title, isOn: Binding(
                            get: { preferences.newsNotifications.contains(kind) },
                            set: { on in
                                if on { preferences.newsNotifications.insert(kind) } else { preferences.newsNotifications.remove(kind) }
                                if on { Task { _ = await Reminders.requestAuthorization() } }
                            }))
                    }
                    toggle("Nascondi i dettagli", isOn: $preferences.notificationsHideDetails)
                }
                WatchFootnote("Con BCW sull'iPhone vicino le novità arrivano da lì; altrimenti le controlla l'orologio.")

                if BuildVariant.isAppStore {
                    WatchEyebrow("BCW+")
                        .padding(.top, 4)
                    WatchListGroup {
                        WatchRow {
                            WatchLabel(plus.isUnlocked ? "BCW+ attiva" : "BCW+ non attiva",
                                       icon: plus.isUnlocked ? "checkSealFill" : "lock", size: 16)
                                .font(.m3(13, weight: 600))
                                .foregroundStyle(Theme.ink)
                        }
                        if !plus.isPurchased {
                            Button {
                                Task { await plus.restore() }
                            } label: {
                                WatchRow {
                                    Text("Ripristina acquisti")
                                        .font(.m3(13, weight: 600))
                                        .foregroundStyle(Theme.primary)
                                }
                            }
                            .buttonStyle(.watchRow)
                        }
                    }
                }

                WatchEyebrow("Informazioni")
                    .padding(.top, 4)
                WatchListGroup {
                    info("Versione", version)
                        #if !APPSTORE
                        // Via di riserva per il menu di debug, come sull'iPhone: 7 tocchi.
                        .onTapGesture(count: 7) {
                            Haptics.success()
                            DebugOverrides.shared.menuVisible = true
                        }
                        #endif
                    info("iPhone", phoneStatus)
                    if model.isCloud { info("Server BCW", BCWServer.displayName) }
                }

                #if !APPSTORE
                WatchDebugSettingsSection()
                #endif
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Impostazioni")
        .watchBackground()
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(short) (\(build))"
    }

    private var phoneStatus: String {
        let link = CompanionLink.shared
        guard link.isCompanionAppInstalled else { return "BCW non installata" }
        if link.isReachable { return "Collegato" }
        if let last = link.lastReceived {
            return "Sincronizzato \(last.formatted(.relative(presentation: .named).locale(Locale(identifier: "it_IT"))))"
        }
        return "Non raggiungibile"
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        WatchRow {
            Toggle(isOn: isOn) {
                WordText(title, size: 13, weight: 550)
                    .foregroundStyle(Theme.ink)
                    .padding(.trailing, 2)
            }
            .tint(Theme.primary)
        }
    }

    private func info(_ title: String, _ value: String) -> some View {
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
}

/// I colori d'accento proposti: il primario in una forma, quello scelto in un biscotto con la spunta.
private struct AccentGrid: View {
    let theme: ThemeStore

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(accentPresets, id: \.hex) { preset in
                let swatch = theme.swatch(preset.hex)
                let selected = theme.isSelected(preset.hex)
                Button {
                    Haptics.selection()
                    withAnimation(Motion.spatial) { theme.accentColor = preset.hex }
                } label: {
                    ZStack {
                        MaterialShape(selected ? .cookie9Sided : .circle)
                            .fill(swatch.primary)
                        if selected {
                            Icon("check", size: 16)
                                .foregroundStyle(swatch.container)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.watchRow)
                .accessibilityLabel(preset.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(10)
        .background(Theme.card, in: .rect(cornerRadius: Theme.radii.li, style: .continuous))
    }
}

/// Riga che apre l'elenco delle scelte (come `SelectRow` dell'app per iPhone).
struct WatchChoiceRow<Value: Hashable>: View {
    let title: String
    /// Titolo della barra nella pagina delle scelte: quello intero lì non ci sta.
    var shortTitle: String? = nil
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        NavigationLink {
            WatchChoiceList(title: shortTitle ?? title, selection: $selection, options: options)
        } label: {
            WatchRow {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.m3(13, weight: 550))
                            .foregroundStyle(Theme.ink)
                        Text(options.first { $0.0 == selection }?.1 ?? "")
                            .font(.m3(12))
                            .foregroundStyle(Theme.primary)
                            .lineLimit(3)
                    }
                    Spacer(minLength: 0)
                    Icon("chevronRight", size: 14)
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
        }
        .buttonStyle(.watchRow)
    }
}

private struct WatchChoiceList<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            WatchListGroup {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Button {
                        Haptics.selection()
                        selection = option.0
                        dismiss()
                    } label: {
                        WatchRow {
                            HStack {
                                Text(option.1)
                                    .font(.m3(14, weight: 550))
                                    .foregroundStyle(Theme.ink)
                                Spacer(minLength: 4)
                                if option.0 == selection {
                                    Icon("check", size: 18).foregroundStyle(Theme.primary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.watchRow)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(title)
        .watchBackground()
    }
}
