import SwiftUI

// L'introduzione delle funzioni intelligenti (5.0): dopo le notifiche e prima dell'accesso, così il download di un
// modello comincia presto.

/// Ciò che BCW fa da sola leggendo il registro: un esempio che cambia con gli interruttori, e le funzioni una per una.
/// Fanno tutte parte di BCW+: nella build dell'App Store, senza, si vedono e si può scoprire BCW+ o andare avanti.
struct OnboardingSmartPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    var body: some View {
        let unlocked = PlusStore.shared.isUnlocked
        let features = model.preferences.smartFeatures
        OnboardingPage(title: "BCW ti dà una mano",
                       subtitle: "Legge quello che scrivono i docenti e lo mette in ordine per te. "
                           + (unlocked ? "Spegni ciò che non ti serve." : "Queste funzioni fanno parte di\u{00A0}BCW+.")) {
            VStack(spacing: 8) {
                SmartReadingPreview(events: !unlocked || features.contains(.events), summary: !unlocked || features.contains(.summary))
                Text("Dati di esempio, non veri.")
                    .font(.m3(12))
                    .tracking(0.3)
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .staggered(1)
            ListGroup {
                ForEach(SmartFeature.shown) { feature in
                    let pitch = feature.pitch
                    if unlocked {
                        ToggleRow(pitch.title, subtitle: pitch.detail, icon: feature.icon, isOn: model.isOn(feature))
                    } else {
                        ListRow(pitch.title, subtitle: pitch.detail) { FormIcon(feature.icon) } trailing: { EmptyView() }
                    }
                }
            }
            .staggered(2)
        } actions: {
            if unlocked {
                NextButton(action: next)
            } else {
                Button { PlusStore.shared.presentPaywall() } label: {
                    Label { Text("Scopri BCW+") } icon: { Icon("lock") }
                }
                .buttonStyle(.m3(.filled, size: .m, wide: true))
                Button("Continua senza", action: next)
                    .buttonStyle(.m3(.text, size: .s, wide: true))
            }
        }
    }
}

/// Chi legge il registro: solo le regole, un modello sul dispositivo o un servizio con la propria chiave. Un modello da
/// scaricare si scarica da qui e intanto si va avanti; l'esempio sotto mostra che cosa cambia.
struct OnboardingModelPage: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void

    var body: some View {
        let choice = model.smart.choice
        ModelInstallReader(model: choice.model) { install, download in
            OnboardingPage(title: "Aggiungi un modello",
                           subtitle: "Tutto quello che hai visto lo fanno già le regole di BCW. Un modello AI capisce anche gli avvisi scritti in modo strano.") {
                VStack(spacing: 12) {
                    EngineChoices()
                    // A che punto è quello scelto.
                    if let device = choice.model, let install {
                        ListGroup { DeviceModelStatus(model: device, install: install) }
                            .transition(.expand)
                    }
                }
                .staggered(1)
                ModelGains(withModel: choice != .rules)
                    .staggered(2)
            } actions: {
                if case let .missing(action, _, _) = install {
                    Button(action: download) {
                        Label { Text(action) } icon: { Icon("download") }
                    }
                    .buttonStyle(.m3(.filled, size: .m, wide: true))
                    Button("Lo farò dopo", action: next)
                        .buttonStyle(.m3(.text, size: .s, wide: true))
                } else {
                    NextButton(action: next)
                }
            }
        }
    }
}
