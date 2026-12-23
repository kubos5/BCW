import SwiftUI

/// Impostazioni › Funzioni intelligenti (4.2): ciò che BCW ricava dai testi del registro, con BCW+. Senza si vede tutto,
/// spento, come le opzioni dell'orario.
struct SmartSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        let locked = !PlusStore.shared.isUnlocked
        if locked {
            ListGroup(footer: "Verifiche riconosciute, riassunto della giornata, ricerca con le frasi, piano di studio e previsione della media si sbloccano con BCW+: un pagamento unico di \(PlusStore.shared.price).") {
                Button {
                    PlusStore.shared.presentPaywall()
                } label: {
                    NavigationRow("Le funzioni intelligenti richiedono BCW+", subtitle: "Scopri BCW+", icon: "lock", tint: Theme.primary)
                }
                .buttonStyle(.listRow)
            }
        }
        Group {
            EngineSettingsSection()
            agenda
            ListGroup("Ricerca", footer: "Con le frasi puoi scrivere \"verifiche di matematica a gennaio\" o \"voti sotto il 6\", anche con qualche errore di battitura. Spenta, cerca il testo così com'è.") {
                ToggleRow("Capisci le frasi", icon: "search", isOn: model.isOn(.search))
            }
            ListGroup("Bacheca", footer: "Quando apri una comunicazione BCW cerca nel testo e negli allegati moduli, pagamenti, adesioni e appuntamenti, e ti propone di ricordarli. Quelle da leggere non vengono aperte da sole.") {
                ToggleRow("Trova le scadenze", icon: "hourglass", isOn: model.isOn(.notices))
            }
            ListGroup("Studio", footer: "Il riassunto racconta verifiche, compiti, eventi e voti del giorno. \"Cosa studiare\" raccoglie lezioni e materiale dall'ultima verifica della materia; il piano, in Tu, distribuisce lo studio nei giorni prima.") {
                ToggleRow("Riassunto della giornata", icon: "sparkles", isOn: model.isOn(.summary))
                ToggleRow("Cosa studiare e piano di studio", icon: "target", isOn: model.isOn(.study))
                ToggleRow("Previsione della media", icon: "trendingUp", isOn: model.isOn(.forecast))
            }
        }
        .locked(locked)
    }

    private var agenda: some View {
        let corrections = model.preferences.eventCorrections.count
        return ListGroup("Agenda", footer: "BCW legge il testo degli eventi e li mostra per quello che sono, con una piccola icona accanto al titolo. Sul registro non cambia nulla. Per correggerne uno tienilo premuto.") {
            ToggleRow("Riconosci verifiche e compiti", icon: "test", isOn: model.isOn(.events))
            if corrections > 0 {
                ButtonRow("Togli le tue correzioni", icon: "arrowUturn", subtitle: corrections == 1 ? "1 evento corretto da te" : "\(corrections) eventi corretti da te") {
                    withAnimation(Motion.spatial) { model.preferences.clearEventCorrections() }
                    model.remindersChanged()
                    host?.showToast("Correzioni tolte.")
                }
            }
        }
    }
}

extension AppModel {
    /// L'interruttore di una funzione intelligente: la scelta resta anche senza BCW+.
    func isOn(_ feature: SmartFeature) -> Binding<Bool> {
        Binding { self.preferences.smartFeatures.contains(feature) } set: { self.setSmart(feature, $0) }
    }
}
