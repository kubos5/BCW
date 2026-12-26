import SwiftUI

/// Impostazioni › Companion: BCW Companion su Apple Watch (richiesta dell'utente, 4.2). Stato del
/// collegamento, account da inviare all'orologio, impostazioni uguali all'iPhone o separate e, se separate,
/// quelle dell'orologio; sempre le notifiche dell'orologio, che sono solo sue.
///
/// Le modifiche fatte qui vanno all'orologio con `CompanionLink.setWatchSetting` e arrivano anche se
/// BCW Companion è chiusa (alla prossima apertura, o subito se è raggiungibile).
struct CompanionSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    private var link: CompanionLink { CompanionLink.shared }

    var body: some View {
        @Bindable var preferences = model.preferences
        let shares = preferences.companionSharesSettings

        if BuildVariant.isAppStore && !PlusStore.shared.isUnlocked {
            ListGroup(footer: "BCW Companion è inclusa in BCW+, insieme a orario, funzioni intelligenti, widget e attività in diretta.") {
                ButtonRow("Sblocca BCW Companion", icon: "lock", subtitle: "Con BCW+, \(PlusStore.shared.price)") {
                    PlusStore.shared.presentPaywall()
                }
            }
        }

        ListGroup("Apple Watch", footer: statusFooter) {
            ValueRow("BCW Companion", value: statusText, icon: "watch")
            if let last = link.lastReceived, link.isWatchAppInstalled {
                ValueRow("Ultimo contatto", value: lastContact(last), icon: "schedule")
            }
        }

        ListGroup("Account", footer: "BCW Companion accede da sé a Classeviva e all'account BCW. Da qui le mandi gli account di questo iPhone, senza scriverli sull'orologio. Quelli con SPID o CIE restano sull'iPhone.") {
            ButtonRow("Invia gli account all'Apple Watch", icon: "userPlus") {
                link.sendAccounts()
                host?.showToast(link.isReachable ? "Account inviati" : "Gli account arriveranno all'apertura di BCW Companion")
            }
            .disabled(!link.isWatchAppInstalled || !link.hasAccountsToSend)
        }

        ListGroup("Sincronizzazione", footer: shares
                  ? "Aspetto, voti e orario sono uguali su iPhone e Apple Watch: cambiandoli da una parte cambiano anche dall'altra."
                  : "BCW Companion ha impostazioni sue, che cambi qui sotto o dall'orologio. Compiti fatti e orario restano in comune.") {
            ToggleRow("Impostazioni uguali all'iPhone", icon: "link", isOn: $preferences.companionSharesSettings)
        }

        if !shares {
            ListGroup("Aspetto su Apple Watch", footer: "Lo sfondo dell'orologio va dal nero al colore del tema.") {
                SelectRow("Colore", selection: stringBinding("accentColor", default: phoneValue("accentColor")?.string ?? accentPresets[0].hex),
                          options: accentOptions)
                SelectRow("Stile dei colori", selection: enumBinding("colorStyle", default: ColorStyle.tonalSpot),
                          options: ColorStyle.allCases.map { ($0, $0.title, nil) })
                SelectRow("Contrasto", selection: enumBinding("contrast", default: ContrastLevel.standard),
                          options: ContrastLevel.allCases.map { ($0, $0.title, nil) })
            }
            ListGroup("Voti su Apple Watch") {
                SelectRow("Calcolo della media", selection: enumBinding("averageMode", default: AverageMode.subjectAverages),
                          options: AverageMode.allCases.map { ($0, $0.title, nil) })
                ToggleRow("Usa i pesi dei voti", isOn: boolBinding("weightedAverage", default: false))
            }
            ListGroup("Orario e compiti su Apple Watch") {
                ToggleRow("Mostra le verifiche", icon: "test", isOn: boolBinding("timetableShowsTests", default: true))
                ToggleRow("Nascondi i compiti fatti", icon: "checklist", isOn: boolBinding("hideCompletedHomework", default: false))
            }
        }

        ListGroup("Notifiche su Apple Watch", footer: "BCW Companion controlla le novità da sé quando l'iPhone non l'ha fatto di recente, così non arrivano due volte. La prima volta l'orologio chiede il permesso.") {
            ForEach(NewsKind.allCases) { kind in
                ToggleRow(kind.title, icon: kind.icon, isOn: newsBinding(kind))
            }
            ToggleRow("Nascondi i dettagli", icon: "visibilityOff", isOn: boolBinding("notificationsHideDetails", default: false))
        }
    }

    // MARK: Stato

    private var statusText: String {
        if !link.isActivated { return "Non disponibile" }
        if !link.isPaired { return "Nessun Apple Watch" }
        if !link.isWatchAppInstalled { return "Non installata" }
        return link.isReachable ? "Collegata" : "Installata"
    }

    private var statusFooter: String? {
        if link.isActivated && link.isPaired && !link.isWatchAppInstalled {
            return "Si installa dall'app Watch dell'iPhone, tra le app disponibili."
        }
        if link.isWatchAppInstalled && !link.isReachable {
            return "Le modifiche arrivano all'orologio alla prossima apertura di BCW Companion."
        }
        return nil
    }

    private func lastContact(_ date: Date) -> String {
        date.relativeDayName + " alle " + date.time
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

    /// I colori proposti in Aspetto; un colore scelto a mano sull'orologio o sull'iPhone resta tra le scelte.
    private var accentOptions: [(value: String, title: String, icon: String?)] {
        var options = accentPresets.map { (value: $0.hex, title: $0.name, icon: String?.none) }
        if let current = watchValue("accentColor")?.string, !options.contains(where: { $0.value == current }) {
            options.append((current, "Colore personalizzato", nil))
        }
        return options
    }
}
