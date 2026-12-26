import SwiftUI

/// Pagine che si aprono da righe e menu presenti in più schede (4.2): "Cosa studiare" di una verifica e la
/// comunicazione di un promemoria si raggiungono dalla Dashboard, dall'Agenda, dalla ricerca e da Tu. Si aprono sopra
/// la pagina in vista, nella sua stessa pila.
enum PageRoute: Hashable {
    /// "Cosa studiare" per una verifica (id dell'evento).
    case study(event: Int)
    /// Da dove viene la previsione della media, generale (`subject` `nil`) o di una materia.
    case forecast(subject: Int?, period: Int?)
    /// Una comunicazione della Bacheca.
    case notice(Int)

    @ViewBuilder
    var destination: some View {
        switch self {
        case let .study(event): StudyView(eventId: event)
        case let .forecast(subject, period): ForecastView(subject: subject, period: period)
        case let .notice(id): NoticeRouteView(id: id)
        }
    }
}

/// La pagina da aprire sopra quella in vista. Una classe, così la riga che la usa non si ricalcola a ogni
/// aggiornamento della pagina (una chiusura nell'ambiente cambierebbe ogni volta).
@Observable
final class PageRouter {
    fileprivate var route: PageRoute?
    fileprivate var isOpen = false

    func open(_ route: PageRoute) {
        self.route = route
        isOpen = true
    }
}

extension EnvironmentValues {
    @Entry var pageRouter: PageRouter?
}

extension View {
    /// Le righe della pagina possono aprirne altre (`pageRouter`). `pageChrome` lo mette da sé.
    func opensPages() -> some View { modifier(OpensPages()) }
}

private struct OpensPages: ViewModifier {
    @State private var router = PageRouter()

    func body(content: Content) -> some View {
        content
            .environment(\.pageRouter, router)
            // Con `isPresented` la pagina resta com'era anche mentre esce, e più pagine della stessa pila possono
            // avere ognuna la sua destinazione.
            .navigationDestination(isPresented: $router.isOpen) {
                if let route = router.route { route.destination }
            }
    }
}

/// La comunicazione di un promemoria: nel frattempo la scuola può averla tolta.
private struct NoticeRouteView: View {
    @Environment(AppModel.self) private var model
    let id: Int

    var body: some View {
        if let notice = model.notices.first(where: { $0.id == id }) {
            NoticeDetailView(notice: notice)
                .themedBackground()
                .pageChrome("", style: .inline)
        } else {
            EmptyState("Comunicazione non trovata", icon: "megaphone", description: "Forse la scuola l'ha tolta dalla Bacheca.")
                .frame(maxHeight: .infinity)
                .themedBackground()
                .pageChrome("Bacheca", style: .inline)
        }
    }
}
