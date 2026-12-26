import SwiftUI

extension AppModel {
    /// L'account BCW con cui si è entrati (in DEBUG anche quello finto di `-BCWFakeCloudUser nome`).
    var shownCloudUser: BCWUser? { Self.fakeCloudUser ?? cloud?.user }

    static var fakeCloudUser: BCWUser? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "BCWFakeCloudUser").map { BCWUser(id: "prova", username: $0) }
        #else
        return nil
        #endif
    }
}

/// Account sull'orologio: cambio, aggiunta (anche dall'iPhone), demo, account BCW e uscita.
struct WatchAccountsView: View {
    @Environment(AppModel.self) private var model
    @State private var link = CompanionLink.shared
    @State private var confirmingSignOut = false
    @State private var confirmingCloudSignOut = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let user = model.shownCloudUser {
                    WatchEyebrow("Account BCW")
                    cloudCard(user)
                    if !model.accounts.isEmpty {
                        WatchEyebrow("Account abbinati")
                            .padding(.top, 4)
                    }
                } else if !model.accounts.isEmpty {
                    WatchEyebrow("Account")
                }
                if !model.accounts.isEmpty {
                    WatchListGroup {
                        ForEach(model.accounts) { account in
                            let active = !model.isDemo && account.id == model.activeAccountID
                            Button {
                                guard !active else { return }
                                Haptics.selection()
                                model.switchAccount(to: account.id)
                            } label: {
                                WatchRow {
                                    HStack(spacing: 8) {
                                        ShapeBadge(text: account.initials, shape: .cookie9Sided,
                                                   fill: active ? Theme.primary : Theme.secondaryContainer,
                                                   ink: active ? Theme.onPrimary : Theme.onSecondaryContainer, size: 30)
                                        VStack(alignment: .leading, spacing: 1) {
                                            WordText(account.name.nameCased, size: 13)
                                                .foregroundStyle(Theme.ink)
                                                .lineLimit(2)
                                            if let school = account.school, !school.isEmpty {
                                                Text(school)
                                                    .font(.m3(11))
                                                    .foregroundStyle(Theme.secondaryInk)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                        if active {
                                            Icon("check", size: 18).foregroundStyle(Theme.primary)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.watchRow)
                            .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }
                }

                if model.isDemo {
                    WatchListGroup {
                        WatchRow {
                            HStack(spacing: 8) {
                                ShapeIcon(icon: "sparkles", shape: .sunny, fill: Theme.primary, ink: Theme.onPrimary, size: 30)
                                Text("Demo")
                                    .font(.m3(13, weight: 600))
                                    .foregroundStyle(Theme.ink)
                                Spacer(minLength: 0)
                                Icon("check", size: 18).foregroundStyle(Theme.primary)
                            }
                        }
                    }
                }

                VStack(spacing: 6) {
                    NavigationLink {
                        ClassevivaLoginForm(mode: .add)
                    } label: {
                        WatchLabel(model.isCloud ? "Abbina un account" : "Aggiungi account", icon: "userPlus", size: 16)
                    }
                    .buttonStyle(.watchTonal)

                    switch link.accountRequest {
                    case .waiting:
                        HStack(spacing: 6) {
                            ProgressView().tint(Theme.primary).frame(width: 20)
                            Text("Conferma sull'iPhone…")
                                .font(.m3(12))
                                .foregroundStyle(Theme.secondaryInk)
                        }
                        Button("Annulla") { link.cancelAccountRequest() }
                            .buttonStyle(.watchTonal)
                    case .failed(let message):
                        Text(message)
                            .font(.m3(11))
                            .foregroundStyle(Theme.error)
                            .multilineTextAlignment(.center)
                        phoneButton
                    case .idle:
                        phoneButton
                    }

                    if !model.isCloud {
                        NavigationLink {
                            CloudLoginForm()
                        } label: {
                            WatchLabel("Accedi con l'account BCW", icon: "cloud", size: 16)
                        }
                        .buttonStyle(.watchTonal)
                    }
                    if !model.isDemo {
                        Button("Prova la demo") { model.startDemo() }
                            .buttonStyle(.watchTonal)
                    }
                }
                .padding(.top, 4)

                VStack(spacing: 6) {
                    if model.isDemo {
                        Button("Esci dalla demo", role: .destructive) { model.signOut() }
                    } else if model.isCloud {
                        Button("Esci da BCW", role: .destructive) { confirmingCloudSignOut = true }
                    } else if model.activeAccount != nil {
                        Button("Esci da questo account", role: .destructive) { confirmingSignOut = true }
                    }
                }
                .buttonStyle(WatchFilledButtonStyle(fill: Theme.errorContainer, ink: Theme.onErrorContainer))
                .padding(.top, 6)
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Account")
        .watchBackground()
        .confirmationDialog("Uscire da questo account?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Esci", role: .destructive) { model.signOut() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("L'account viene tolto solo da questo Apple Watch.")
        }
        .confirmationDialog("Uscire da BCW?", isPresented: $confirmingCloudSignOut, titleVisibility: .visible) {
            Button("Esci", role: .destructive) { Task { await model.cloudSignOut() } }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Gli account abbinati restano sul tuo account BCW. Su questo Apple Watch tornano gli account salvati qui.")
        }
    }

    /// L'account BCW con cui si è entrati (il nome utente, com'è stato scelto).
    private func cloudCard(_ user: BCWUser) -> some View {
        WatchListGroup {
            WatchRow {
                HStack(spacing: 8) {
                    ShapeIcon(icon: "cloud", shape: .cookie9Sided, fill: Theme.primaryContainer,
                              ink: Theme.onPrimaryContainer, size: 30)
                    WordText(user.username, size: 14, weight: 650)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var phoneButton: some View {
        Button {
            link.requestAccounts()
        } label: {
            WatchLabel("Account dell'iPhone", icon: "iphone", size: 16)
        }
        .buttonStyle(.watchTonal)
    }
}
