import SwiftUI

/// Le domande del sito di supporto di BCW (https://bcw.kubos5.com/support, repository BCW-lp), aperte
/// dentro l'app (Safari in un foglio). Ogni valore è l'`id` di una domanda: il sito la apre da solo
/// quando l'indirizzo finisce con `#id` (`openFromHash` in `assets/js/support.js`).
enum SupportTopic: String, Identifiable {
    /// «Nome utente o password non validi».
    case credentials = "credenziali"
    /// Genitore con più figli: «Scegli il profilo a cui accedere».
    case profile = "profilo"
    /// «Sessione scaduta. Accedi di nuovo.»
    case session = "sessione"
    /// Classeviva non risponde o dà un errore del server.
    case classevivaErrors = "classeviva-errori"
    /// Tutta la sezione dell'accesso.
    case access = "accesso"
    /// Tutta la sezione dell'account BCW.
    case bcwAccount = "account-bcw"
    case bcwForgotPassword = "password-dimenticata"
    /// Accesso bloccato, sessione scaduta, regole di nome utente e password.
    case bcwLocked = "account-bloccato"
    case bcwServer = "server-bcw"
    /// Le notifiche arrivano in ritardo, o non arrivano.
    case lateNotifications = "notifiche-ritardo"

    var id: String { rawValue }

    var url: URL { URL(string: "https://bcw.kubos5.com/support/#\(rawValue)")! }

    /// La domanda giusta per un errore dell'accesso a Classeviva.
    static func forClassevivaLogin(_ error: Error) -> SupportTopic {
        if let bcw = error as? BCWError { return forCloud(bcw) }
        switch error as? APIError {
        case .wrongCredentials: return .credentials
        case .needsProfileChoice: return .profile
        case .notAuthenticated, .identityExpired: return .session
        case .server, .unavailable, .decoding: return .classevivaErrors
        case nil: return error is URLError ? .classevivaErrors : .access
        }
    }

    /// La domanda giusta per un errore dell'account BCW (codici di BCW-api).
    static func forCloud(_ error: Error) -> SupportTopic {
        guard let error = error as? BCWError else { return error is URLError ? .bcwServer : .bcwAccount }
        switch error.code {
        case "invalid_credentials": return .bcwForgotPassword
        case "too_many_attempts", "unauthorized", "invalid_request", "username_taken": return .bcwLocked
        case "offline": return .bcwServer
        case "classeviva_wrong_credentials": return .credentials
        case "classeviva_unauthorized": return .session
        case "classeviva_unavailable": return .classevivaErrors
        case "needs_profile_choice": return .profile
        default: return .bcwAccount
        }
    }
}

/// "Hai bisogno di aiuto?" sotto un errore: apre la domanda del sito di supporto dentro l'app.
struct SupportHelpButton: View {
    let topic: SupportTopic
    var title = "Hai bisogno di aiuto?"
    var color: Color = Theme.primary
    @State private var shown: SupportTopic?

    var body: some View {
        Button {
            Haptics.tap()
            shown = topic
        } label: {
            Label { Text(title) } icon: { Icon("help", size: 18) }
        }
        .buttonStyle(HelpLinkStyle(color: color))
        .accessibilityHint("Apre il sito di supporto di BCW")
        .supportSheet(item: $shown)
    }
}

/// Pulsante di testo nel colore indicato (anche sul contenitore degli errori), con il velo alla pressione.
private struct HelpLinkStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(M3ButtonLabelStyle(iconSize: 18))
            .font(.m3(14, weight: 600))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(color.opacity(configuration.isPressed ? 0.12 : 0), in: .capsule)
            .contentShape(.capsule)
            .animation(Motion.effectsFast, value: configuration.isPressed)
    }
}

extension View {
    /// Il sito di supporto di BCW in un foglio, sulla domanda scelta.
    func supportSheet(item: Binding<SupportTopic?>) -> some View {
        sheet(item: item) { topic in
            SafariView(url: topic.url)
                .ignoresSafeArea()
                .m3SheetSizing(.page)
        }
    }
}

/// Riquadro di un errore dell'accesso (schermata di accesso e introduzione), con "Hai bisogno di
/// aiuto?" che apre la domanda giusta del sito di supporto (richiesta dell'utente, 4.1).
struct LoginErrorBox: View {
    let message: String
    var help: SupportTopic?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Icon("alertTriangleFill", size: 20)
                Text(message)
                    .font(.m3(14))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.onPoorContainer)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, help == nil ? 12 : 2)
            if let help {
                SupportHelpButton(topic: help, color: Theme.onPoorContainer)
                    .padding(.leading, 6)
                    .padding(.bottom, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.poorContainer, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
