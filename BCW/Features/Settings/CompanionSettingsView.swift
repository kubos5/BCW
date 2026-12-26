import SwiftUI

/// Impostazioni › Companion: BCW Companion su Apple Watch (richiesta dell'utente, 4.2; dallo schizzo
/// dell'utente la card in cima). Dall'alto, in ordine d'importanza: come sta (`CompanionHero`, l'orologio
/// disegnato e un riassunto), le impostazioni uguali all'iPhone o separate, le notifiche dell'orologio, che
/// sono solo sue, e in fondo i dettagli. Senza BCW Companion sull'orologio, come averla e che cosa fa.
///
/// Le modifiche fatte qui vanno all'orologio con `CompanionLink.setWatchSetting` e arrivano anche se
/// BCW Companion è chiusa (alla prossima apertura, o subito se è raggiungibile).
struct CompanionSettingsSection: View {
    @Environment(AppModel.self) private var model

    private var link: CompanionLink { CompanionLink.shared }

    var body: some View {
        let status = CompanionStatus.current(link)
        let shares = model.preferences.companionSharesSettings
        CompanionHero(status: status, accent: shares ? nil : watchAccent(dark: true))

        if status.isInstalled {
            settingsChoice(shares: shares)
            notifications
            details
        } else if status != .loading {
            if status == .notInstalled || status == .unpaired { CompanionInstallSteps(paired: status == .notInstalled) }
            CompanionFeatures()
        }
    }

    // MARK: Impostazioni uguali o separate

    private func settingsChoice(shares: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ListHeader("Impostazioni dell'orologio")
            HStack(spacing: 8) {
                PreviewChoice(title: "Uguali all'iPhone", subtitle: "Cambiano insieme", selected: shares) {
                    choose(shares: true)
                } preview: {
                    SettingsPairPreview(joined: true)
                }
                PreviewChoice(title: "Separate", subtitle: "Solo per l'orologio", selected: !shares) {
                    choose(shares: false)
                } preview: {
                    SettingsPairPreview(joined: false, watch: shares ? nil : watchAccent(dark: true))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            ListFooter(shares
                       ? "Aspetto, voti e orario sono gli stessi: cambiandoli da una parte cambiano anche dall'altra."
                       : "Le cambi qui sotto o dall'orologio. Compiti fatti e orario restano in comune.")
            CollapsibleContent(isExpanded: !shares) {
                VStack(spacing: 24) {
                    appearance
                    choices
                }
                .padding(.top, 24)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choose(shares: Bool) {
        guard model.preferences.companionSharesSettings != shares else { return }
        Haptics.selection()
        withAnimation(Motion.spatial) { model.preferences.companionSharesSettings = shares }
    }

    private var appearance: some View {
        ListGroup("Aspetto") {
            WatchAccentPicker(selection: stringBinding("accentColor", default: phoneValue("accentColor")?.string ?? accentPresets[0].hex))
            SelectRow("Stile dei colori", icon: "colorStyle", selection: enumBinding("colorStyle", default: ColorStyle.tonalSpot),
                      options: ColorStyle.allCases.map { ($0, $0.title, nil) })
            SelectRow("Contrasto", icon: "contrast", selection: enumBinding("contrast", default: ContrastLevel.standard),
                      options: ContrastLevel.allCases.map { ($0, $0.title, nil) })
        }
    }

    private var choices: some View {
        ListGroup("Voti e orario") {
            SelectRow("Media", icon: "grades", selection: enumBinding("averageMode", default: AverageMode.subjectAverages),
                      options: [(.subjectAverages, "Per materia", nil), (.allGrades, "Di tutti i voti", nil)])
            ToggleRow("Usa i pesi dei voti", icon: "target", isOn: boolBinding("weightedAverage", default: false))
            ToggleRow("Mostra le verifiche", icon: "test", isOn: boolBinding("timetableShowsTests", default: true))
            ToggleRow("Nascondi i compiti fatti", icon: "checklist", isOn: boolBinding("hideCompletedHomework", default: false))
        }
    }

    // MARK: Notifiche

    private var notifications: some View {
        let tiles: [[NewsKind]] = [[.grades, .agenda, .notices], [.absences, .notes]]
        return VStack(alignment: .leading, spacing: 0) {
            ListHeader("Notifiche al polso")
            VStack(spacing: 2) {
                ForEach(tiles.indices, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(Array(tiles[row].enumerated()), id: \.element) { column, kind in
                            WatchNewsTile(kind: kind, isOn: newsBinding(kind),
                                          shape: .connectedTile(row: row, column: column, rows: tiles.count + 1, columns: tiles[row].count))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                ToggleRow("Nascondi i dettagli", subtitle: "Voti e testi si leggono solo aprendo BCW Companion",
                          icon: "visibilityOff", isOn: boolBinding("notificationsHideDetails", default: false))
                    .background(Theme.card, in: UnevenRoundedRectangle.connectedTile(row: tiles.count, column: 0, rows: tiles.count + 1, columns: 1))
            }
            ListFooter("Una novità non arriva due volte: l'orologio controlla da sé solo quando l'iPhone non l'ha fatto di recente.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Dettagli

    @ViewBuilder private var details: some View {
        let info = CompanionHero.info(link)
        if info != nil || link.lastReceived != nil {
            ListGroup("Dettagli") {
                if let last = CompanionHero.lastContact(link) {
                    ValueRow("Ultimo contatto", value: CompanionHero.moment(last), icon: "link")
                }
                if let refreshed = info?.refreshedAt {
                    ValueRow("Dati di Classeviva", value: CompanionHero.moment(refreshed), icon: "school")
                }
                if let info {
                    ValueRow("Versione", value: "\(info.version) (\(info.build))", icon: "watch", monospaced: true)
                }
            }
        }
    }

    /// Il colore del tema dell'orologio, per la card in cima.
    private func watchAccent(dark: Bool) -> Color? {
        guard let hex = watchValue("accentColor")?.string else { return nil }
        return ThemeStore.shared.swatch(hex, dark: dark).first
    }

    // MARK: Valori dell'orologio

    /// Valore di questo iPhone (l'orologio, finché non ha mandato le sue, parte da queste).
    private func phoneValue(_ key: String) -> JSONValue? {
        model.preferences.syncedValues[key] ?? ThemeStore.shared.syncedValues[key]
    }

    private func watchValue(_ key: String) -> JSONValue? {
        link.watchSettings[key] ?? (CompanionLink.watchOnlyKeys.contains(key) ? nil : phoneValue(key))
    }

    private func boolBinding(_ key: String, default value: Bool) -> Binding<Bool> {
        Binding {
            watchValue(key)?.bool ?? value
        } set: {
            link.setWatchSetting(key, .bool($0))
        }
    }

    private func stringBinding(_ key: String, default value: String) -> Binding<String> {
        Binding {
            watchValue(key)?.string ?? value
        } set: {
            link.setWatchSetting(key, .string($0))
        }
    }

    private func enumBinding<Value: RawRepresentable & Hashable>(_ key: String, default value: Value) -> Binding<Value>
        where Value.RawValue == String {
        Binding {
            watchValue(key)?.string.flatMap(Value.init(rawValue:)) ?? value
        } set: {
            link.setWatchSetting(key, .string($0.rawValue))
        }
    }

    private func newsBinding(_ kind: NewsKind) -> Binding<Bool> {
        let current = Set((link.watchSettings["newsNotifications"]?.array ?? []).compactMap(\.string))
        return Binding {
            current.contains(kind.rawValue)
        } set: { on in
            var kinds = current
            if on { kinds.insert(kind.rawValue) } else { kinds.remove(kind.rawValue) }
            link.setWatchSetting("newsNotifications", .array(kinds.sorted().map { .string($0) }))
        }
    }
}

// MARK: - Card in cima

/// La card in cima: a sinistra l'Apple Watch disegnato con lo stato sullo schermo, a destra il riassunto
/// (account, sincronizzazione), sotto le azioni che servono in quello stato.
private struct CompanionHero: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let status: CompanionStatus
    /// Colore del tema dell'orologio, se ha impostazioni sue.
    var accent: Color?

    private var link: CompanionLink { CompanionLink.shared }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 18) {
                drawing
                recap
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            actions
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
        .animation(Motion.spatial, value: status)
        .animation(Motion.spatial, value: link.isSyncing)
    }

    // MARK: Orologio

    private var drawing: some View {
        let isGhost = status == .unpaired
        return ZStack {
            // La forma grande dietro cambia con lo stato, come il segno sullo schermo.
            MorphShape(status.backdrop)
                .fill(status.container)
                .frame(width: 138, height: 138)
            WatchArt(width: 84, ghost: isGhost, accent: accent, band: accent.map { $0.mix(Theme.surfaceContainerHighest, 0.55) }
                     ?? Theme.primary.mix(Theme.surfaceContainerHighest, 0.4)) {
                if status == .loading || link.isSyncing {
                    LoadingIndicator(size: 52, color: status == .loading ? DeviceTone.accent.fill : status.tone.fill)
                } else if isGhost {
                    DeviceBadge(icon: status.icon, tone: status.tone, shape: status.shape, size: 44)
                } else {
                    DeviceBadge(icon: status.icon, tone: status.tone, shape: status.shape, size: 48)
                }
            }
        }
        .frame(width: 138, height: 160)
    }

    // MARK: Riassunto

    private var recap: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("BCW Companion")
                    .textCase(.uppercase)
                    .font(.m3(11, weight: 700))
                    .tracking(0.6)
                    .foregroundStyle(Theme.onSurfaceVariant)
                Text(status.title)
                    .font(.m3(22, weight: 600, rounded: true))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(status.title)
                    .transition(.fadeThrough)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let message = status.message {
                Text(message)
                    .font(.m3(14))
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                facts
            }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let info = Self.info(link) {
                fact(info.isDemo ? "Demo" : info.accountName ?? "Nessun account", detail: accountDetail(info)) {
                    Avatar(initials: info.accountInitials ?? "?", size: 28, shape: .cookie9Sided, tint: Theme.primary)
                }
            }
            if let last = Self.lastContact(link) {
                fact(status == .connected ? "Risponde adesso" : Self.moment(last),
                     detail: status == .connected ? "Sincronizzata ora" : "Ultimo contatto") {
                    Shaped(shape: .circle, fill: Theme.surfaceContainerHighest, size: 28) {
                        Icon(status == .connected ? "link" : "schedule", size: 17).foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
            }
        }
    }

    private func fact(_ title: String, detail: String?, @ViewBuilder leading: () -> some View) -> some View {
        HStack(spacing: 8) {
            leading()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.m3(14, weight: 600))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let detail {
                    Text(detail)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func accountDetail(_ info: CompanionWatchInfo) -> String? {
        if info.isDemo { return "Dati inventati" }
        if let user = info.cloudUser { return "Account BCW \(user)" }
        return info.accountCount > 1 ? "e altri \(info.accountCount - 1)" : "Classeviva"
    }

    // MARK: Azioni

    @ViewBuilder private var actions: some View {
        switch status {
        case .locked:
            Button("Sblocca con BCW+, \(PlusStore.shared.price)") { PlusStore.shared.presentPaywall() }
                .buttonStyle(.m3(.filled, wide: true))
        case .connected, .synced, .quiet, .neverOpened, .needsAccount:
                HStack(spacing: 8) {
                    Button {
                        link.offerAccounts()
                    } label: {
                        Label { Text("Invia account") } icon: { Icon("send", size: 18) }
                    }
                    .buttonStyle(.m3(status == .needsAccount || status == .neverOpened ? .filled : .tonal, wide: true))
                    Button {
                        link.syncNow()
                        if status != .connected {
                            host?.showToast("Impostazioni e orario arriveranno all'apertura di BCW Companion", icon: "watch")
                        }
                    } label: {
                        Label { Text("Sincronizza") } icon: { Icon("refresh", size: 18) }
                    }
                    .buttonStyle(.m3(.tonal, wide: true))
                    .disabled(link.isSyncing)
                }
        case .notInstalled, .unpaired, .failed, .loading:
            EmptyView()
        }
    }

    // MARK: Notizie dall'orologio

    static func info(_ link: CompanionLink) -> CompanionWatchInfo? {
        #if !APPSTORE
        if let simulated = DebugOverrides.shared.companion { return simulated == .neverOpened ? nil : .sample(simulated) }
        #endif
        return link.watchInfo
    }

    static func lastContact(_ link: CompanionLink) -> Date? {
        #if !APPSTORE
        if let simulated = DebugOverrides.shared.companion {
            switch simulated {
            case .neverOpened: return nil
            case .quiet: return Date(timeIntervalSinceNow: -20 * 24 * 3600)
            default: return Date(timeIntervalSinceNow: -18 * 60)
            }
        }
        #endif
        return link.lastReceived
    }

    static func moment(_ date: Date) -> String {
        date.relativeShortDayName + " alle " + date.time
    }
}

// MARK: - Uguali o separate

/// L'iPhone e l'orologio con lo stesso colore, uniti, o con due colori diversi.
private struct SettingsPairPreview: View {
    let joined: Bool
    /// Il colore dell'orologio, se è già separato.
    var watch: Color?

    var body: some View {
        let first = Theme.primary, second = joined ? Theme.primary : watch ?? Theme.tertiary
        HStack(spacing: 0) {
            PhoneArt(width: 42) {
                MaterialShape(.cookie9Sided).fill(first).frame(width: 20, height: 20)
            }
            ZStack {
                if joined { Capsule().fill(Theme.primary).frame(width: 26, height: 3) }
                Icon(joined ? "link" : "x", size: 14)
                    .foregroundStyle(joined ? Theme.onPrimary : Theme.onSurfaceVariant)
                    .frame(width: 22, height: 22)
                    .background(joined ? Theme.primary : Theme.surfaceContainerLowest, in: .circle)
            }
            .frame(width: 30)
            WatchArt(width: 40, accent: watch, band: second.mix(Theme.surfaceContainerHighest, 0.5)) {
                MaterialShape(joined ? .cookie9Sided : .clover4Leaf).fill(second).frame(width: 18, height: 18)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Il colore d'accento dell'orologio: gli stessi campioni di Aspetto, più quello in uso se è scelto a mano.
private struct WatchAccentPicker: View {
    @Binding var selection: String
    @Environment(\.phoneLandscape) private var phoneLandscape

    var body: some View {
        let theme = ThemeStore.shared
        let current = ThemeStore.normalize(selection) ?? defaultAccent
        let presets = accentPresets.map(\.hex)
        let colors = presets.contains(current) ? presets : presets + [current]
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Colore")
                    .font(.m3(16, weight: 500))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(accentPresets.first { $0.hex == current }?.name ?? "Scelto a mano")
                    .font(.m3(14))
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: phoneLandscape ? 10 : 5), spacing: 14) {
                ForEach(colors, id: \.self) { hex in
                    Button {
                        Haptics.selection()
                        withAnimation(Motion.spatial) { selection = hex }
                    } label: {
                        // L'orologio è sempre scuro: i campioni sono quelli del tema scuro.
                        AccentSwatch(colors: theme.swatch(hex, dark: true), selected: hex == current, icon: hex == current ? "check" : nil)
                    }
                    .buttonStyle(SwatchButtonStyle())
                    .accessibilityLabel(accentPresets.first { $0.hex == hex }?.name ?? "Colore scelto a mano")
                    .accessibilityAddTraits(hex == current ? .isSelected : [])
                }
            }
        }
        .padding(16)
    }
}

// MARK: - Notifiche

/// Un tipo di novità in un riquadro che si accende (come le funzioni intelligenti).
private struct WatchNewsTile: View {
    let kind: NewsKind
    @Binding var isOn: Bool
    let shape: UnevenRoundedRectangle
    @State private var pressed = false

    var body: some View {
        Button {
            Haptics.selection()
            isOn.toggle()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 0) {
                    Icon(kind.icon, size: 24)
                    Spacer(minLength: 4)
                    M3SwitchTrack(isOn: isOn, pressed: pressed)
                }
                Text(kind.shortTitle)
                    .font(.m3(14, weight: 600))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isOn ? Theme.onSecondaryContainer : Theme.onSurfaceVariant)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isOn ? Theme.secondaryContainer : Theme.card, in: shape)
            .overlay {
                shape.fill(Theme.onSurface.opacity(pressed ? 0.1 : 0))
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .animation(Motion.effects, value: isOn)
        }
        .buttonStyle(PressReportingStyle(pressed: $pressed))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title)
        .accessibilityValue(isOn ? "Accesa" : "Spenta")
        .accessibilityAddTraits([.isButton, .isToggle])
    }
}

private extension NewsKind {
    /// Nei riquadri, tre per riga sull'iPhone.
    var shortTitle: String {
        switch self {
        case .grades: "Voti"
        case .notices: "Bacheca"
        case .notes: "Note e annotazioni"
        case .absences: "Assenze e ritardi"
        case .agenda: "Compiti e verifiche"
        }
    }
}

// MARK: - Senza BCW Companion sull'orologio

/// Come averla sull'orologio, in tre passi.
private struct CompanionInstallSteps: View {
    let paired: Bool

    var body: some View {
        ListGroup("Come averla") {
            if !paired { step(1, "Abbina un Apple Watch", "Dall'app Watch di questo iPhone.") }
            step(paired ? 1 : 2, "Apri l'app Watch", "BCW Companion è tra le app disponibili, in fondo all'elenco.")
            step(paired ? 2 : 3, "Tocca Installa", "Poi aprila sull'orologio e scegli \"Accedi con l'iPhone\".")
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        ListRow(title, subtitle: detail, minHeight: 64) {
            Shaped(shape: [.cookie9Sided, .clover4Leaf, .sunny][(number - 1) % 3], fill: Theme.primaryContainer, size: 36) {
                Text("\(number)")
                    .font(.numeral(16, weight: 700))
                    .foregroundStyle(Theme.onPrimaryContainer)
            }
        } trailing: {
            EmptyView()
        }
    }
}

/// Che cosa fa BCW Companion, in riquadri attaccati.
private struct CompanionFeatures: View {
    private let items: [(icon: String, title: String, detail: String)] = [
        ("timer", "Adesso", "La lezione in corso e quanto manca"),
        ("timetable", "Orario", "Giorno per giorno, con le verifiche"),
        ("checklist", "Compiti", "Li spunti dal polso"),
        ("grades", "Voti", "Medie e ultimi voti"),
        ("widgets", "Complicazioni", "Lezione, verifica e media sul quadrante"),
        ("bell", "Notifiche", "Le novità, anche senza iPhone"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ListHeader("Che cosa fa al polso")
            VStack(spacing: 2) {
                ForEach(0..<items.count / 2, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<2, id: \.self) { column in
                            tile(items[row * 2 + column], shape: .connectedTile(row: row, column: column, rows: items.count / 2, columns: 2))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ item: (icon: String, title: String, detail: String), shape: UnevenRoundedRectangle) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Icon(item.icon, size: 24)
                .foregroundStyle(Theme.primary)
                .padding(.bottom, 8)
            Text(item.title)
                .font(.m3(15, weight: 600))
                .foregroundStyle(Theme.ink)
            Text(item.detail)
                .font(.m3(13))
                .foregroundStyle(Theme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.card, in: shape)
        .accessibilityElement(children: .combine)
    }
}
