import SwiftUI

/// Mostra il dialogo degli account per BCW Companion alla radice della finestra (`RootView`).
struct CompanionAccountsPresenter: ViewModifier {
    let canPresent: Bool
    @Environment(\.phoneLandscape) private var phoneLandscape

    func body(content: Content) -> some View {
        content.m3Popup(isPresented: CompanionLink.shared.accountPrompt != nil && canPresent,
                        step: CompanionLink.shared.accountTransfer, maxWidth: phoneLandscape ? 640 : 400) {
            CompanionAccountsPopup()
        }
    }
}

/// "Accedere su Apple Watch?" (dallo schizzo dell'utente, 5.0): l'account vola dall'iPhone all'Apple Watch
/// (`AccountTransferArt`), sotto che cosa parte e la conferma. Dopo "Invia" resta aperto: l'account arriva
/// sull'orologio e, quando BCW Companion risponde, diventa il segno di spunta.
private struct CompanionAccountsPopup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.phoneLandscape) private var phoneLandscape

    private var link: CompanionLink { CompanionLink.shared }

    /// Resta quella dell'apertura anche mentre il dialogo si chiude (lo stato è già tornato a zero).
    @State private var accounts: [CompanionTransferAccount] = []
    @State private var initials: String?
    @State private var requested = true

    var body: some View {
        let transfer = link.accountTransfer
        let layout = phoneLandscape ? AnyLayout(HStackLayout(alignment: .center, spacing: 24)) : AnyLayout(VStackLayout(spacing: 20))
        layout {
            AccountTransferArt(initials: initials, mode: mode(transfer), height: phoneLandscape ? 156 : 148)
                .padding(.vertical, 18)
                .padding(.horizontal, 12)
                .frame(maxWidth: phoneLandscape ? 270 : .infinity)
                .background(Theme.surfaceContainerLowest, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text(title(transfer))
                        .font(.m3(24, weight: 550, rounded: true))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(message(transfer))
                        .font(.m3(14))
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .id(transfer)
                .transition(.fadeThrough)
                if transfer == .idle, !accounts.isEmpty {
                    list
                        .transition(.expand)
                }
                buttons(transfer)
            }
        }
        .onAppear {
            accounts = link.transferAccounts
            initials = link.transferInitials
            requested = link.accountPrompt == .requested
        }
        .onChange(of: transfer) { _, transfer in
            if transfer == .delivered { Haptics.success() }
        }
        // Chiesti dall'orologio mentre il dialogo era già aperto dalle Impostazioni.
        .onChange(of: link.accountPrompt) { _, prompt in
            if let prompt { requested = prompt == .requested }
        }
    }

    private func mode(_ transfer: CompanionLink.AccountTransfer) -> AccountTransferArt.Mode {
        switch transfer {
        case .idle: accounts.isEmpty ? .idle : .asking
        case .sending: .sending
        case .delivered: .delivered
        case .queued: .queued
        }
    }

    // MARK: Testi

    private func title(_ transfer: CompanionLink.AccountTransfer) -> String {
        switch transfer {
        case .idle: accounts.isEmpty ? "Nessun account da inviare" : requested ? "Accedere su Apple Watch?" : "Inviare gli account?"
        case .sending: "Invio in corso…"
        case .delivered: "Accesso riuscito"
        case .queued: "Manca solo l'orologio"
        }
    }

    private func message(_ transfer: CompanionLink.AccountTransfer) -> String {
        switch transfer {
        case .idle where accounts.isEmpty:
            Keychain.loadAccounts().isEmpty
                ? "Su questo iPhone non c'è nessun account salvato: accedi dall'orologio."
                : "Gli account in cui entri con SPID o CIE restano su questo iPhone: sull'orologio accedi con le credenziali di Classeviva."
        case .idle where requested:
            "BCW Companion vuole entrare con \(accounts.count == 1 ? "questo account" : "questi account"). Invia solo se l'orologio è tuo."
        case .idle:
            "BCW Companion entrerà con \(accounts.count == 1 ? "questo account" : "questi account"), senza scrivere nulla sull'orologio."
        case .sending:
            "Tieni aperta BCW Companion sull'orologio."
        case .delivered:
            accounts.count == 1 ? "BCW Companion è entrata con il tuo account." : "BCW Companion è entrata con i tuoi account."
        case .queued:
            "L'orologio non risponde. Apri BCW Companion: \(accounts.count == 1 ? "l'account arriverà" : "gli account arriveranno") da sé."
        }
    }

    // MARK: Account

    /// Al massimo tre righe (due in orizzontale), le altre si contano.
    private var list: some View {
        let limit = phoneLandscape ? 2 : 3
        let shown = accounts.count > limit ? Array(accounts.prefix(limit - 1)) : accounts
        return ListGroup(background: Theme.surfaceContainerLowest) {
            ForEach(shown) { account in
                row(account.name, detail: account.detail) {
                    if let initials = account.initials {
                        Avatar(initials: initials, size: 32, shape: .cookie9Sided, tint: Theme.primary)
                    } else {
                        Shaped(shape: .clover4Leaf, fill: Theme.primaryContainer, size: 32) {
                            Icon("cloud", size: 18).foregroundStyle(Theme.onPrimaryContainer)
                        }
                    }
                }
            }
            if accounts.count > shown.count {
                row("Altri \(accounts.count - shown.count)", detail: nil) {
                    Shaped(shape: .circle, fill: Theme.surfaceContainerHighest, size: 32) {
                        Icon("users", size: 18).foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
            }
        }
    }

    private func row(_ title: String, detail: String?, @ViewBuilder leading: () -> some View) -> some View {
        HStack(spacing: 12) {
            leading()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.m3(15, weight: 600))
                    .foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail)
                        .font(.m3(12))
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pulsanti

    @ViewBuilder private func buttons(_ transfer: CompanionLink.AccountTransfer) -> some View {
        if transfer == .idle, !accounts.isEmpty {
            HStack(spacing: 8) {
                Button(requested ? "Non inviare" : "Annulla") { link.dismissAccountPrompt() }
                    .buttonStyle(.m3(.tonal, wide: true))
                    .keyboardShortcut(.cancelAction)
                Button("Invia") {
                    Haptics.tap()
                    link.sendAccounts()
                }
                .buttonStyle(.m3(.filled, wide: true))
                .keyboardShortcut(.defaultAction)
            }
        } else {
            Button(transfer == .sending ? "Chiudi" : "OK") {
                // Senza account l'orologio che li aveva chiesti lo viene a sapere dall'invio vuoto.
                if transfer == .idle, requested { link.sendAccounts() } else { link.dismissAccountPrompt() }
            }
            .buttonStyle(.m3(transfer == .sending ? .tonal : .filled, wide: true))
            .keyboardShortcut(.defaultAction)
        }
    }
}
