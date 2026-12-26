import Network
import SwiftUI

/// "Da ricordare" in una comunicazione aperta (4.2): le date trovate da BCW, ognuna con la frase da cui viene e la
/// campanella che la mette nella Dashboard e nel promemoria della sera prima. `readAttachments`: gli allegati non sono
/// stati letti da soli (rete cellulare) e si possono leggere toccando.
struct NoticeDatesGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let notice: Notice
    let dates: [NoticeDate]
    let isReading: Bool
    let readAttachments: (() -> Void)?

    var body: some View {
        ListGroup("Da ricordare", footer: dates.isEmpty ? nil
            : "Date trovate da BCW: controlla sempre il testo della scuola. La campanella le mette nella Dashboard e nel promemoria della sera prima.") {
            ForEach(dates) { date in
                row(date, isReminded: model.noticeDates.isReminded(notice, date))
            }
            if isReading {
                ListRow("Leggo gli allegati…") { InlineProgress().frame(width: 24) } trailing: { EmptyView() }
            } else if let readAttachments {
                ButtonRow("Cerca le scadenze negli allegati", icon: "fileSearch", action: readAttachments)
            }
        }
    }

    private func row(_ date: NoticeDate, isReminded: Bool) -> some View {
        let tint = date.action.isDeadline ? Theme.tertiary : Theme.primary
        return HStack(spacing: 14) {
            IconBadge(icon: date.action.icon, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(date.fullTitle)
                    .font(.m3(16, weight: 600))
                    .foregroundStyle(Theme.ink)
                Text(date.when)
                    .font(.m3(14, weight: 550))
                    .foregroundStyle(tint)
                Text("“\(date.quote)”")
                    .font(.m3(13))
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .lineLimit(4)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(isReminded ? "bellActive" : "bell", label: isReminded ? "Togli il promemoria" : "Ricordamelo",
                       kind: isReminded ? .filled : .tonal) { toggle(date, isReminded: isReminded) }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .onTapGesture { toggle(date, isReminded: isReminded) }
    }

    private func toggle(_ date: NoticeDate, isReminded: Bool) {
        Haptics.selection()
        guard !isReminded else { return model.noticeDates.forget(notice, date) }
        // Nella Dashboard compare comunque; il permesso serve solo alla notifica.
        model.noticeDates.remind(notice, date)
        Task {
            let allowed = await Reminders.requestAuthorization()
            host?.showToast(allowed ? "Te lo ricordo nella Dashboard e la sera prima."
                : "Lo trovi nella Dashboard. Per la notifica serve il permesso nelle Impostazioni di iOS.", icon: "bellActive")
        }
    }
}

/// Quanto costa scaricare con la rete di adesso.
enum NetworkCost {
    /// Dati cellulare, hotspot o "Risparmio dati".
    static func isMetered(_ path: NWPath) -> Bool { path.status == .satisfied && (path.isExpensive || path.isConstrained) }
    static func isMetered() async -> Bool { await current().map(isMetered) ?? false }

    /// Si può scaricare qualcosa da soli senza pesare sul piano dati.
    static func isFree() async -> Bool { await current().map { $0.status == .satisfied && !isMetered($0) } ?? false }

    private static func current() async -> NWPath? {
        for await path in NWPathMonitor() { return path }
        return nil
    }
}
