import SwiftUI
import WidgetKit

/// Widget senza un contenitore condiviso con l'app (4.1): l'App Group della firma non è quello che app
/// ed estensione cercano, o non c'è (IPA installati con alcune app, build con un altro team senza
/// cambiare `BCW_APP_GROUP`). Prima il widget, senza dati, chiedeva di accedere anche con l'accesso
/// fatto: ora dice la verità. Un tocco apre l'app.
struct UnavailableWidgetView: View {
    let family: WidgetFamily
    let palette: WidgetPalette

    var body: some View {
        switch family {
        case .accessoryInline:
            Label { Text("Widget non disponibili") } icon: { Image("m.widgets").renderingMode(.template) }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                WidgetIcon("widgets", size: 22)
                    .widgetAccentable()
            }
            .accessibilityLabel("Widget non disponibili in questa installazione")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    WidgetIcon("widgets", size: 13)
                        .widgetAccentable()
                    Text("Non disponibili")
                        .font(palette.font(15, weight: 650, rounded: true))
                        .lineLimit(1)
                }
                Text("Questa installazione di BCW non condivide i dati")
                    .font(palette.font(12))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            WidgetEmptyState(icon: "widgets", title: "Widget non disponibili",
                             message: family == .systemSmall
                                ? "Questa installazione non condivide i dati con i widget."
                                : "Questa installazione di BCW non ha un App Group in comune con i widget, che non possono leggere i dati.",
                             palette: palette, compact: family == .systemSmall)
        }
    }
}
