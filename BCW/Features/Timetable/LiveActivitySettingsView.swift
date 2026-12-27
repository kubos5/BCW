import SwiftUI

/// Impostazioni › Orario › Attività in diretta (richiesta dell'utente, 4.1): avvio automatico, formato
/// del tempo nella Dynamic Island, cosa segue la barra (5.0) e cosa fa un tocco sull'attività. Tutto solo su
/// questo dispositivo.
/// Con la scheda Orario nascosta l'attività è spenta (`LiveActivityManager`) e qui non si accende; la
/// scelta resta e torna riaccendendo la scheda.
struct LiveActivitySettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        let enabled = model.liveActivities.areActivitiesEnabled
        let available = enabled && preferences.showsTimetableTab
        // L'iPad non ha la Dynamic Island: l'attività sta solo nella schermata di blocco.
        let places = WindowClass.isPad ? "nella schermata di blocco" : "nella schermata di blocco e nella Dynamic Island"
        ScrollView {
            VStack(spacing: 24) {
                ListGroup(footer: !enabled
                          ? "Le attività in diretta di BCW sono spente nelle Impostazioni di iOS (BCW › Attività in diretta)."
                          : !preferences.showsTimetableTab
                          ? "Con la scheda Orario nascosta l'attività in diretta è spenta: riaccendi la scheda per usarla."
                          : "La lezione in corso e il tempo che manca \(places). Si avvia anche dalla card di oggi, e ogni evento può fare eccezione.") {
                    ToggleRow("Attività in diretta", subtitle: "Si avvia da sola nei giorni di lezione", icon: "lockClock",
                              isOn: preferences.liveActivitiesSwitch)
                        .disabled(!available)
                    if !enabled {
                        ButtonRow("Apri le Impostazioni di iOS", icon: "externalLink") { Platform.openNotificationSettings() }
                    }
                }

                Group {
                    // Solo per la Dynamic Island, che sull'iPad non c'è.
                    if !WindowClass.isPad {
                        ListGroup("Dynamic Island", footer: "Di serie il tempo ai lati della fotocamera è compatto: 1h23, 45min, 15s.") {
                            ToggleRow("Ora estesa", subtitle: "Come 1:23:45", icon: "timer",
                                      isOn: $preferences.liveActivityExtendedTime)
                        }
                    }

                    ListGroup("Barra", footer: "Di serie la barra segue solo la lezione in corso, o l'attesa e l'intervallo. Con tutta la giornata ogni lezione ha un tratto nel colore della materia.") {
                        SelectRow("Avanzamento", icon: "timeline", selection: $preferences.liveActivityProgress,
                                  options: [(.lesson, "Lezione in corso", nil), (.day, "Tutta la giornata", nil)])
                    }

                    ListGroup("Tocco", footer: "«Mostra l'evento» apre la lezione in corso o la prossima, o l'intervallo; a lezioni finite il giorno.") {
                        SelectRow("Toccando l'attività", icon: "hand", selection: $preferences.liveActivityTapAction,
                                  options: [(.open, "Apri BCW", nil), (.timetable, "Apri l'orario", nil),
                                            (.event, "Mostra l'evento", nil)])
                    }
                }
                .disabled(!available)
                .opacity(available ? 1 : 0.5)
            }
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome("Attività in diretta", style: .inline)
    }
}

extension Preferences {
    /// L'interruttore dell'attività in diretta: spento con la scheda Orario nascosta, senza perdere la
    /// scelta (riaccendendo la scheda torna com'era).
    var liveActivitiesSwitch: Binding<Bool> {
        Binding { self.liveActivities && self.showsTimetableTab } set: { self.liveActivities = $0 }
    }
}
