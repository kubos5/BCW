import SwiftUI

/// Accesso a BCW Companion: con gli account dell'iPhone (dopo una conferma sul telefono), con
/// Classeviva o con l'account BCW scritti sull'orologio, oppure la demo.
struct WatchLoginView: View {
    @Environment(AppModel.self) private var model
    @State private var link = CompanionLink.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                // In attesa dell'iPhone tutto lo schermo è per l'animazione.
                if link.accountRequest != .waiting {
                    VStack(spacing: 10) {
                        WatchLogo()
                            .padding(.top, 2)
                        Text("BCW Companion")
                            .font(.m3(13, weight: 550))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    .transition(.opacity)
                }

                switch link.accountRequest {
                case .waiting:
                    PhoneSignInCard()
                case .failed(let message):
                    Text(message)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onErrorContainer)
                        .multilineTextAlignment(.center)
                        .watchCard(Theme.errorContainer, vertical: 10)
                    phoneButton
                case .idle:
                    phoneButton
                }

                WatchEyebrow("Oppure accedi qui")
                    .padding(.top, 4)
                NavigationLink {
                    ClassevivaLoginForm(mode: .signIn)
                } label: {
                    WatchLabel("Classeviva", icon: "school", size: 16)
                }
                .buttonStyle(.watchTonal)
                NavigationLink {
                    CloudLoginForm()
                } label: {
                    WatchLabel("Account BCW", icon: "cloud", size: 16)
                }
                .buttonStyle(.watchTonal)
                Button("Prova la demo") {
                    model.startDemo()
                }
                .buttonStyle(.watchRow)
                .font(.m3(14, weight: 600))
                .foregroundStyle(Theme.primary)
                .padding(.top, 2)
            }
            .padding(.horizontal, 2)
            .animation(Motion.spatial, value: link.accountRequest)
        }
        .watchBackground()
        .onDisappear {
            if link.accountRequest != .waiting { link.cancelAccountRequest() }
        }
    }

    private var phoneButton: some View {
        Button {
            link.requestAccounts()
        } label: {
            WatchLabel("Accedi con l'iPhone", icon: "iphone", size: 16)
        }
        .buttonStyle(.watchFilled)
    }
}

/// "Accedi con l'iPhone" in attesa della conferma: l'account vola dall'iPhone all'orologio, come nel dialogo
/// che intanto si apre sull'iPhone. Nella schermata di accesso e in Account.
struct PhoneSignInCard: View {
    private var link: CompanionLink { CompanionLink.shared }

    var body: some View {
        VStack(spacing: 8) {
            AccountTransferArt(mode: .asking, height: WatchScreen.isSmall ? 76 : 88)
                .padding(.vertical, 2)
            Text("Conferma sull'iPhone")
                .font(.m3(WatchScreen.isSmall ? 13 : 14, weight: 600))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if !WatchScreen.isSmall {
                Text("Apri BCW sull'iPhone e tocca Invia.")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
            }
            Button("Annulla") { link.cancelAccountRequest() }
                .buttonStyle(.watchTonal)
        }
        .frame(maxWidth: .infinity)
        .watchCard()
    }
}

/// Logo di BCW: la scritta e la barra sotto nel colore del marchio, come nell'introduzione dell'app.
struct WatchLogo: View {
    var size: CGFloat = 34

    var body: some View {
        VStack(spacing: size * 0.18) {
            Text("BCW")
                .font(.m3(size, weight: 800, rounded: true))
                .tracking(-size * 0.01)
                .foregroundStyle(Theme.ink)
            Capsule()
                .fill(Theme.brand)
                .frame(width: size * 1.9, height: size * 0.15)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("BCW")
    }
}

/// Accesso con le credenziali di Classeviva (anche per aggiungere un account o abbinare il primo
/// all'account BCW).
struct ClassevivaLoginForm: View {
    enum Mode {
        /// Primo accesso.
        case signIn
        /// Un altro account, con l'app già aperta.
        case add
        /// Account BCW senza account abbinati: si abbina il primo.
        case linkFirst
    }

    let mode: Mode
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var choices: [LoginChoice] = []

    private var title: String {
        switch mode {
        case .signIn: "Classeviva"
        // Più lungo ("Aggiungi account") verrebbe tagliato accanto alla freccia indietro.
        case .add: "Aggiungi"
        case .linkFirst: "Abbina un account"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if mode == .linkFirst {
                    Text("Abbina il primo account Classeviva al tuo account BCW\(model.cloud.map { " \($0.user.username)" } ?? "").")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, WatchMetrics.inset)
                }
                if choices.isEmpty {
                    fields
                } else {
                    profileChoices
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onErrorContainer)
                        .multilineTextAlignment(.center)
                        .watchCard(Theme.errorContainer, vertical: 10)
                }
                if mode == .linkFirst {
                    Button("Esci da BCW", role: .destructive) {
                        Task { await model.cloudSignOut() }
                    }
                    .buttonStyle(.watchRow)
                    .font(.m3(14, weight: 600))
                    .foregroundStyle(Theme.error)
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(title)
        .watchBackground()
    }

    private var fields: some View {
        VStack(spacing: 8) {
            // "Nome utente o email" non stava nel campo sui 40 mm.
            TextField("Utente o email", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $password)
            Button {
                signIn(ident: nil)
            } label: {
                if isLoading { ProgressView().tint(Theme.onPrimary) } else { Text(mode == .linkFirst ? "Abbina" : "Accedi") }
            }
            .buttonStyle(.watchFilled)
            .disabled(username.isEmpty || password.isEmpty || isLoading)
        }
    }

    private var profileChoices: some View {
        VStack(spacing: 6) {
            WatchEyebrow("Scegli il profilo")
            WatchListGroup {
                ForEach(choices) { choice in
                    Button {
                        signIn(ident: choice.ident)
                    } label: {
                        WatchRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.name.nameCased)
                                    .font(.m3(14, weight: 600))
                                    .foregroundStyle(Theme.ink)
                                if !choice.school.isEmpty {
                                    Text(choice.school)
                                        .font(.m3(11))
                                        .foregroundStyle(Theme.secondaryInk)
                                        .lineLimit(2)
                                }
                            }
                        }
                    }
                    .buttonStyle(.watchRow)
                    .disabled(isLoading)
                }
            }
        }
    }

    private func signIn(ident: String?) {
        guard !username.isEmpty, !password.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        Task {
            defer { isLoading = false }
            do {
                try await model.signIn(username: username, password: password, ident: ident)
                Haptics.success()
                if mode == .add { dismiss() }
            } catch APIError.needsProfileChoice(let options) {
                choices = options
            } catch let error as URLError {
                errorMessage = error.code == .notConnectedToInternet
                    ? "Nessuna connessione a Internet."
                    : "Impossibile contattare Classeviva."
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Accesso all'account BCW (o creazione di uno nuovo).
struct CloudLoginForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var registering = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Entri in tutti gli account abbinati, con impostazioni e orario sincronizzati.")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, WatchMetrics.inset)
                TextField("Nome utente", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Password", text: $password)
                if registering {
                    SecureField("Ripeti la password", text: $confirm)
                }
                Button {
                    submit()
                } label: {
                    if isLoading { ProgressView().tint(Theme.onPrimary) } else { Text(registering ? "Crea account" : "Accedi") }
                }
                .buttonStyle(.watchFilled)
                .disabled(username.isEmpty || password.isEmpty || isLoading)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onErrorContainer)
                        .multilineTextAlignment(.center)
                        .watchCard(Theme.errorContainer, vertical: 10)
                }
                Button(registering ? "Ho già un account" : "Crea un account BCW") {
                    withAnimation(Motion.spatial) {
                        registering.toggle()
                        errorMessage = nil
                    }
                }
                .buttonStyle(.watchRow)
                .font(.m3(13, weight: 600))
                .foregroundStyle(Theme.primary)
                .padding(.top, 2)
                Text(BCWServer.displayName)
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Account BCW")
        .watchBackground()
    }

    private func submit() {
        let name = username.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !password.isEmpty else { return }
        if registering {
            guard password.count >= 8 else {
                errorMessage = "La password deve avere almeno 8 caratteri."
                return
            }
            guard password == confirm else {
                errorMessage = "Le due password non coincidono."
                return
            }
        }
        isLoading = true
        errorMessage = nil
        Task {
            defer { isLoading = false }
            do {
                try await model.cloudSignIn(username: name, password: password, register: registering)
                password = ""
                confirm = ""
                Haptics.success()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
