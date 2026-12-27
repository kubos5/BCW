import SwiftUI
import WebKit

extension View {
    /// "Entra con SPID o CIE" (5.0): il foglio con la pagina di Classeviva. L'account è già salvato quando
    /// `signedIn` viene chiamato, a foglio chiuso: aprirlo (`AppModel.enter`) può cambiare tutta l'interfaccia
    /// sotto. `explains`: prima una breve spiegazione (non quando si rifà un accesso scaduto).
    func identityLogin(isPresented: Binding<Bool>, explains: Bool = true,
                       signedIn: @escaping (AppModel.IdentitySignIn) -> Void) -> some View {
        modifier(IdentityLoginPresentation(isPresented: isPresented, explains: explains, signedIn: signedIn))
    }
}

/// L'accesso con SPID o CIE da rifare, chiesto dall'avviso di Dashboard e Voti: lo apre `RootView`, perché
/// l'avviso può sparire (o la pagina cambiare disposizione) mentre si è in un'altra app per approvare.
@Observable
final class IdentityLoginPresenter {
    static let shared = IdentityLoginPresenter()
    var isPresented = false
}

private struct IdentityLoginPresentation: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    let explains: Bool
    let signedIn: (AppModel.IdentitySignIn) -> Void
    @State private var signIn: AppModel.IdentitySignIn?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            guard let signIn else { return }
            self.signIn = nil
            signedIn(signIn)
        } content: {
            IdentityLoginSheet(explains: explains) { signIn = $0 }
                .environment(model)
                .appTheme()
        }
    }
}

/// Il pulsante dell'accesso con SPID o CIE, sotto quello con la password.
struct IdentityLoginButton: View {
    var size: M3ButtonSize = .m
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                Text("Entra con SPID o CIE")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Pill(text: "beta", small: true)
            }
        }
        .buttonStyle(.m3(.outlined, size: size, wide: true))
        .accessibilityLabel("Entra con SPID o CIE, in beta")
    }
}

/// Accedendo a un account BCW con account con SPID o CIE sul dispositivo: che cosa succede loro.
struct IdentityCloudNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.isCloud, model.accounts.contains(where: \.usesIdentity) {
            Text("Gli account in cui entri con SPID o CIE non si possono ancora abbinare: restano su questo \(ThisDevice.name), accanto a quelli abbinati.")
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct IdentityLoginSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let signedIn: (AppModel.IdentitySignIn) -> Void
    @State private var flow = IdentityLoginFlow()
    @State private var explaining: Bool

    init(explains: Bool, signedIn: @escaping (AppModel.IdentitySignIn) -> Void) {
        self.signedIn = signedIn
        _explaining = State(initialValue: explains)
    }

    var body: some View {
        NavigationStack {
            Group {
                if explaining {
                    explanation
                } else {
                    switch flow.phase {
                    case .page:
                        page
                    case .entering:
                        VStack(spacing: 16) {
                            LoadingIndicator(size: 56)
                            Text("Accesso a Classeviva…")
                                .font(.m3(16))
                                .foregroundStyle(Theme.secondaryInk)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .failed(let message):
                        ScrollView {
                            EmptyState("Accesso non riuscito", icon: "alertTriangle", description: message) {
                                Button("Ricomincia", action: start)
                                    .buttonStyle(.m3(.filled))
                            }
                        }
                    }
                }
            }
            // Mentre Classeviva apre l'account il token è già speso: si aspetta la risposta.
            .sheetChrome("SPID o CIE", leading: flow.phase == .entering ? nil : .cancel { dismiss() },
                         trailing: restarts ? [SheetAction(title: "Ricomincia", icon: "refresh", action: start)] : [])
        }
        .onAppear { if !explaining, flow.webView == nil { start() } }
        .onDisappear { flow.close() }
        // Scorrendo la pagina verso l'alto il foglio si chiuderebbe a metà dell'accesso.
        .interactiveDismissDisabled(!explaining)
        .m3Dialog("Serve l'app CieID", isPresented: $flow.cieIDMissing,
                  message: "Per leggere la Carta d'identità elettronica con il telefono serve CieID, l'app del Ministero dell'Interno. Installala, attiva la tua carta e torna qui.") {
            [.cancel(), DialogAction(title: "Installa", style: .strong) { UIApplication.shared.open(IdentityLogin.cieIDStoreURL) }]
        }
        .m3Dialog("SPID o CIE", isPresented: Binding(get: { flow.notice != nil }, set: { if !$0 { flow.notice = nil } }),
                  message: flow.notice) {
            [.cancel("OK")]
        }
        // La finestra si chiude prima dell'azione del pulsante: senza un pulsante (tocco fuori) vale "Annulla".
        .m3Dialog(flow.prompt?.host ?? "", isPresented: Binding(get: { flow.prompt != nil }, set: { shown in
            if !shown { DispatchQueue.main.async { flow.answerPrompt(false) } }
        }), message: flow.prompt?.message) {
            let confirm = DialogAction(title: "OK", style: .strong) { flow.answerPrompt(true) }
            return flow.prompt?.asks == true ? [.cancel(), confirm] : [confirm]
        }
        .m3Sheet(size: .page)
    }

    private var restarts: Bool { !explaining && flow.phase == .page }

    private func start() {
        explaining = false
        flow.start { token in
            signedIn(try await model.signInWithIdentity(token))
            Haptics.success()
            dismiss()
        }
    }

    // MARK: Spiegazione

    private var explanation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Entra con la tua identità digitale, senza la password di Classeviva. Questa funzione è in beta: potrebbe non riuscire con tutti i gestori SPID.")
                    .font(.m3(16))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                ListGroup {
                    point("globe", "Si apre il sito di Classeviva, che ti manda da SPID o CIE. BCW non vede e non salva i loro codici.")
                    point("users", "Se hai più figli, ripeti l'accesso per ognuno: sul sito scegli un profilo alla volta.")
                    point("refresh", "Circa ogni 30 giorni Classeviva può chiederti di rifarlo.")
                    point("cloud", model.isCloud
                          ? "L'account resta su questo \(ThisDevice.name), accanto a quelli abbinati: per ora non si abbina all'account BCW, quindi non lo ritrovi sugli altri dispositivi né su Apple Watch."
                          : "L'account resta su questo \(ThisDevice.name): per ora non si abbina a un account BCW e non va su Apple Watch.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Continua", action: start)
                .buttonStyle(.m3(.filled, size: .m, wide: true))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(Theme.surfaceContainerLow)
        }
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 16) {
            Icon(icon)
                .foregroundStyle(Theme.primary)
            Text(text)
                .font(.m3(15))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pagina

    private var page: some View {
        VStack(spacing: 0) {
            // Il sito su cui si stanno scrivendo i propri codici, sempre in vista.
            HStack(spacing: 6) {
                Icon("lock", size: 14)
                Text(flow.host)
                    .font(.m3(13))
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .foregroundStyle(Theme.secondaryInk)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Sito: \(flow.host)")
            ProgressView(value: flow.isLoading ? max(0.05, flow.progress) : 1)
                .progressViewStyle(.linear)
                .tint(Theme.primary)
                .opacity(flow.isLoading ? 1 : 0)
                .accessibilityHidden(true)
            if let view = flow.webView {
                WebPage(view: view)
                    .id(ObjectIdentifier(view))
                    // La tastiera la gestisce la pagina.
                    .ignoresSafeArea(edges: .bottom)
            } else {
                Spacer(minLength: 0)
            }
        }
    }
}

private struct WebPage: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
