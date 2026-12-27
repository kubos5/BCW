import SwiftUI

/// Impostazioni › Funzioni intelligenti (disposizione della 5.0, richiesta dell'utente, come BCW per Android: prima era un
/// elenco lungo di opzioni, ognuna con il suo paragrafo). Due sole domande, in una schermata: chi legge il registro, in
/// grande con il suo stato, e che cosa fa per te, sei riquadri che si accendono con un tocco. Al posto delle spiegazioni
/// ognuno mostra un esempio di ciò che si ottiene. Tutto ciò che riguarda i modelli sta in `SmartModelView`.
struct SmartSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        let unlocked = PlusStore.shared.isUnlocked
        let corrections = model.preferences.eventCorrections.count
        if unlocked {
            ReaderCard()
        } else {
            PlusInvite()
        }
        FeatureTiles()
        if corrections > 0, unlocked {
            ListGroup {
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

// MARK: - Chi legge il registro

/// Il motore scelto e come sta. Tutto il riquadro apre la pagina del modello.
private struct ReaderCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let choice = model.smart.choice
        ModelInstallReader(model: choice.model) { install, _ in
            NavigationLink {
                SmartModelView()
            } label: {
                BigCard(label: "Legge il registro", value: name(choice), icon: choice.icon, action: choice == .rules ? "Aggiungi un modello" : "Cambia") {
                    status(choice, install: install)
                }
            }
            .buttonStyle(.bigCard)
        }
    }

    private func name(_ choice: EngineChoice) -> String {
        switch choice {
        case .rules: "Le regole di BCW"
        case .device(let model): model.title
        case .cloud: "Il tuo servizio"
        }
    }

    @ViewBuilder
    private func status(_ choice: EngineChoice, install: ModelInstall?) -> some View {
        let smart = model.smart
        if choice == .rules {
            CardNote("Fanno tutto da sole, senza scaricare niente", icon: "checkCircle")
        } else if choice == .cloud, !smart.hasConsent {
            CardNote("Rivedi cosa esce dall'\(ThisDevice.name): \(smart.meanwhile)", icon: "info")
        } else if case let .missing(_, _, failed) = install {
            CardNote("\(failed ? "Non si è scaricato" : "Da scaricare"): \(smart.meanwhile)", icon: failed ? "alertCircle" : "download")
        } else if case let .arriving(_, progress, _) = install {
            let isApple = choice.model == .apple
            CardNote("\(isApple ? "iOS la sta preparando" : "Si sta scaricando"): \(smart.meanwhile)", icon: isApple ? "hourglass" : "download")
            WavyProgress(value: progress, total: 1, track: Theme.onPrimaryContainer.opacity(0.2))
                .padding(.top, 10)
        } else if case .off = install {
            CardNote("È spenta nelle Impostazioni di iOS: \(smart.meanwhile)", icon: "info")
        } else if smart.isPaused {
            CardNote("In pausa con il risparmio energetico: \(smart.meanwhile)", icon: "leaf")
        } else if let error = smart.error(of: choice) {
            CardNote(error, icon: "alertCircle")
        } else if choice == .cloud {
            CardNote("I testi che servono vanno a \(smart.cloud.host)", icon: "cloud")
        } else {
            CardNote("\(choice.model == .apple ? "Pronta" : "Pronto"). I testi non escono dall'\(ThisDevice.name)", icon: "checkCircle")
        }
    }
}

/// Senza BCW+ al posto del motore c'è l'invito: sotto si vede che cosa si sblocca.
private struct PlusInvite: View {
    var body: some View {
        Button {
            PlusStore.shared.presentPaywall()
        } label: {
            BigCard(label: "Si sbloccano con", value: "BCW+", icon: "lock", action: "Scopri BCW+") {
                CardNote("Un pagamento unico di \(PlusStore.shared.price), niente abbonamenti", icon: "checkCircle")
            }
        }
        .buttonStyle(.bigCard)
    }
}

/// La cosa più importante della pagina, in grande: si tocca tutta.
private struct BigCard<Status: View>: View {
    let label: String
    let value: String
    let icon: String
    let action: String
    @ViewBuilder let status: () -> Status

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.m3(14, weight: 600))
                    Text(value)
                        .font(.m3(30, weight: 600, rounded: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Shaped(shape: .cookie12Sided, fill: Theme.primary, size: 60) {
                    Icon(icon, size: 28)
                        .foregroundStyle(Theme.onPrimary)
                }
            }
            VStack(alignment: .leading, spacing: 0, content: status)
                .padding(.top, 8)
            HStack(spacing: 4) {
                Text(action)
                    .font(.m3(14, weight: 600))
                Icon("chevronRight", size: 18)
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(minHeight: 40)
            .background(Theme.surface.opacity(0.6), in: .capsule)
            .padding(.top, 14)
        }
        .foregroundStyle(Theme.onPrimaryContainer)
        .multilineTextAlignment(.leading)
        .padding(18)
        .background(Theme.primaryContainer)
    }
}

private struct CardNote: View {
    let text: String
    let icon: String

    init(_ text: String, icon: String) {
        self.text = text
        self.icon = icon
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Icon(icon, size: 18)
            Text(text)
                .font(.m3(14))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension ButtonStyle where Self == PressableStyle {
    static var bigCard: PressableStyle { PressableStyle(radius: Theme.radii.xl, pressedRadius: Theme.radii.l) }
}

// MARK: - Che cosa fa per te

/// Le funzioni in riquadri attaccati, due per riga; tre dove c'è posto.
private struct FeatureTiles: View {
    @State private var isWide = false

    var body: some View {
        let columns = isWide ? 3 : 2
        let features = SmartFeature.shown
        let rows = features.count / columns
        VStack(alignment: .leading, spacing: 0) {
            ListHeader("Che cosa fa per te")
            VStack(spacing: 2) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<columns, id: \.self) { column in
                            FeatureTile(feature: features[row * columns + column], shape: shape(row, column, rows: rows, columns: columns))
                        }
                    }
                    // I riquadri di una riga sono alti come il più alto.
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            ListFooter(PlusStore.shared.isUnlocked
                ? "Gli esempi sono inventati. Il registro non cambia, e se BCW sbaglia un evento lo correggi tenendolo premuto."
                : "Gli esempi sono inventati.")
        }
        .widthAtLeast(560, isOn: $isWide)
    }

    /// Gli angoli ampi stanno solo ai quattro capi del gruppo.
    private func shape(_ row: Int, _ column: Int, rows: Int, columns: Int) -> UnevenRoundedRectangle {
        func corner(_ isEnd: Bool) -> CGFloat { isEnd ? Theme.radii.xl : Theme.radii.xs }
        let top = row == 0, bottom = row == rows - 1, leading = column == 0, trailing = column == columns - 1
        return UnevenRoundedRectangle(topLeadingRadius: corner(top && leading), bottomLeadingRadius: corner(bottom && leading),
                                      bottomTrailingRadius: corner(bottom && trailing), topTrailingRadius: corner(top && trailing), style: .continuous)
    }
}

/// Una funzione: accesa ha il suo colore, e l'esempio si legge bene. Senza BCW+ ha un lucchetto e porta all'acquisto.
private struct FeatureTile: View {
    @Environment(AppModel.self) private var model
    let feature: SmartFeature
    let shape: UnevenRoundedRectangle
    @State private var pressed = false

    var body: some View {
        let isLocked = !PlusStore.shared.isUnlocked
        let isOn = !isLocked && model.preferences.smartFeatures.contains(feature)
        let sample = feature.sample
        Button {
            if isLocked {
                PlusStore.shared.presentPaywall()
            } else {
                Haptics.selection()
                model.setSmart(feature, !isOn)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Icon(feature.icon, size: 24)
                    Spacer(minLength: 8)
                    if isLocked { Icon("lock", size: 20) } else { M3SwitchTrack(isOn: isOn, pressed: pressed) }
                }
                .frame(minHeight: 32)
                .padding(.leading, 4)
                Text(sample.name)
                    .font(.m3(15, weight: 600))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 0) {
                    Text(sample.label)
                        .font(.m3(11, weight: 650))
                        .tracking(0.3)
                        .foregroundStyle(Theme.primary)
                    Text(sample.example)
                        .font(.m3(14, weight: 500))
                        .foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.7)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.surfaceContainerLowest, in: .rect(cornerRadius: Theme.radii.m, style: .continuous))
                // Senza BCW+ gli esempi restano pieni: servono a far vedere che cosa si sblocca.
                .opacity(isOn || isLocked ? 1 : 0.5)
            }
            .multilineTextAlignment(.leading)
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
        .accessibilityLabel(sample.name)
        .accessibilityValue(isLocked ? "Si sblocca con BCW+" : isOn ? "Accesa" : "Spenta")
        .accessibilityHint("Per esempio, \(sample.label): \(sample.example)")
        .accessibilityAddTraits(isLocked ? .isButton : [.isButton, .isToggle])
    }
}
