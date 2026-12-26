import QuickLook
import SwiftUI
import WebKit

extension View {
    /// Anteprima di un file scaricato: Quick Look e, per i documenti di LibreOffice e OpenOffice che non apre, una
    /// versione semplificata (`OpenDocument`).
    func filePreview(_ url: Binding<URL?>) -> some View { modifier(FilePreview(url: url)) }
}

private struct FilePreview: ViewModifier {
    @Binding var url: URL?

    private struct Document: Identifiable {
        let id: URL
    }

    private var document: Document? {
        url.flatMap { OpenDocument.canPreview($0.lastPathComponent) ? Document(id: $0) : nil }
    }

    func body(content: Content) -> some View {
        content
            .quickLookPreview(Binding { document == nil ? url : nil } set: { url = $0 })
            .sheet(item: Binding { document } set: { if $0 == nil { url = nil } }) { OpenDocumentSheet(file: $0.id) }
    }
}

/// Un documento OpenDocument in una pagina semplice, con "Apri con un'altra app" per l'originale.
private struct OpenDocumentSheet: View {
    private enum Phase { case loading, ready(String), failed }

    let file: URL
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.loading

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    LoadingIndicator()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .ready(let html):
                    DocumentPage(html: html)
                        .ignoresSafeArea(edges: .bottom)
                case .failed:
                    EmptyState(title: "Anteprima non disponibile", icon: "file",
                               description: "Il file non si riesce a leggere: aprilo con un'altra app.") {
                        ShareLink(item: file) { Label("Apri con…", icon: "share") }
                            .buttonStyle(.m3(.filled, size: .m))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if case .ready = phase {
                    ShareLink(item: file) { Label("Apri con…", icon: "share") }
                        .buttonStyle(.m3(.tonal, size: .m))
                        .padding(.bottom, 8)
                }
            }
            .sheetChrome(file.lastPathComponent, leading: .close { dismiss() })
        }
        .m3Sheet(size: .page)
        .task {
            let theme = ThemeStore.shared.values
            let html = await Self.read(file, light: .init(theme.light.roles, .plain), dark: .init(theme.dark.roles, .plainDark))
            withAnimation(Motion.effects) { phase = html.map(Phase.ready) ?? .failed }
        }
    }

    /// Un documento con molte immagini si legge lontano dall'interfaccia.
    @concurrent private static func read(_ file: URL, light: OpenDocument.Palette, dark: OpenDocument.Palette) async -> String? {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 100 << 20,
              let bytes = (try? Data(contentsOf: file)).map([UInt8].init) else { return nil }
        return OpenDocument.html(light: light, dark: dark) { name in ZipArchive.file(in: bytes) { $0 == name } }
    }
}

private extension OpenDocument.Palette {
    /// I ruoli del tema in uso: lo sfondo è quello dei fogli.
    init(_ roles: [String: String], _ plain: Self) {
        self.init(surface: roles["surface-container-low"] ?? plain.surface, container: roles["surface-container-high"] ?? plain.container,
                  ink: roles["on-surface"] ?? plain.ink, secondary: roles["on-surface-variant"] ?? plain.secondary,
                  outline: roles["outline-variant"] ?? plain.outline, primary: roles["primary"] ?? plain.primary)
    }
}

/// La pagina del documento: niente JavaScript, niente rete, i collegamenti si aprono fuori.
private struct DocumentPage: UIViewRepresentable {
    let html: String
    @Environment(\.openURL) private var openURL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        // Le ultime righe si scorrono sopra "Apri con…", che sta sopra la pagina.
        view.scrollView.contentInset.bottom = 56
        view.navigationDelegate = context.coordinator
        view.loadHTMLString(html, baseURL: nil)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) { context.coordinator.open = { openURL($0) } }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var open: (URL) -> Void = { _ in }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard action.navigationType == .linkActivated else {
                return decisionHandler(action.request.url?.scheme == "about" ? .allow : .cancel)
            }
            if let url = action.request.url { open(url) }
            decisionHandler(.cancel)
        }
    }
}
