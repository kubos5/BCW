import SwiftUI

/// Giustificazione online di un'assenza, un ritardo o un'uscita, da un account genitore (richiesta
/// dell'utente, 4.1): motivo tra quelli della scuola, motivazione, per le assenze fino a quando, per
/// ritardi e uscite l'orario (e chi accompagna, per le uscite) e le altre informazioni che la scuola
/// chiede. Dopo l'invio l'evento resta "in approvazione" finché la scuola non lo approva.
struct JustificationSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let event: AbsenceEvent
    let config: JustificationConfig

    @State private var causal = ""
    @State private var reason = ""
    @State private var endDate: Date
    @State private var minutes: Int
    @State private var pickup = ""
    @State private var otherInfo: Set<Int> = []
    @State private var isSending = false
    @State private var errorMessage: String?
    @FocusState private var focused: Field?

    private enum Field { case reason, pickup }

    init(event: AbsenceEvent, config: JustificationConfig) {
        self.event = event
        self.config = config
        _endDate = State(initialValue: event.date.startOfDay)
        _minutes = State(initialValue: Self.minutes(from: event.time) ?? (event.kind == .earlyExit ? 12 * 60 : 8 * 60 + 30))
    }

    private var canSend: Bool {
        !causal.isEmpty && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ListGroup {
                        AbsenceRow(absence: event)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        FormField("Motivo") {
                            SelectButton(selection: $causal, options: [("", "Scegli un motivo", nil)]
                                + config.causals.map { ($0.code, $0.title, nil) }, label: "Motivo", expands: true, lineLimit: 2)
                        }
                        if event.kind == .absence {
                            HStack(spacing: 10) {
                                FormField("Dal") { FormFieldValue(event.date.longDay) }
                                FormField("Al") { DateField(date: $endDate, range: endRange) }
                            }
                        } else {
                            FormField(event.kind == .earlyExit ? "Orario di uscita" : "Orario di entrata") {
                                TimeField(minutes: $minutes, expands: true)
                            }
                        }
                        if event.kind == .earlyExit {
                            FormField("Chi accompagna (facoltativo)") {
                                TextField("Nome e cognome", text: $pickup)
                                    .focused($focused, equals: .pickup)
                                    .textContentType(.name)
                                    .modifier(FieldStyle())
                            }
                        }
                        FormField("Motivazione") {
                            TextField("Per esempio: visita medica", text: $reason, axis: .vertical)
                                .lineLimit(3...6)
                                .focused($focused, equals: .reason)
                                .modifier(FieldStyle())
                        }
                    }

                    if !config.otherInfo.isEmpty {
                        ListGroup("Altre informazioni") {
                            ForEach(config.otherInfo) { info in
                                ToggleRow(info.title, isOn: Binding {
                                    otherInfo.contains(info.id)
                                } set: { isOn in
                                    if isOn { otherInfo.insert(info.id) } else { otherInfo.remove(info.id) }
                                })
                            }
                        }
                    }

                    if let errorMessage {
                        LoginErrorBox(message: errorMessage)
                    }

                    Text("La giustificazione va alla scuola, anche su Classeviva: finché non la approva l'evento resta «in approvazione».")
                        .font(.m3(13))
                        .foregroundStyle(Theme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .animation(Motion.spatial, value: errorMessage)
            }
            .scrollDismissesKeyboard(.interactively)
            .sheetChrome("Giustifica", leading: .cancel { dismiss() },
                         trailing: [.confirm(isSending ? "Invio…" : "Invia", disabled: !canSend) { send() }])
        }
        .m3Sheet()
    }

    /// Per le assenze, fino a quando: dal giorno dell'evento, al massimo per i giorni che la scuola
    /// consente e non oltre oggi.
    private var endRange: ClosedRange<Date> {
        let start = event.date.startOfDay
        let last = min(Date().startOfDay, start.adding(days: config.maxPeriodDays - 1))
        return start...max(start, last)
    }

    private func send() {
        guard canSend else { return }
        focused = nil
        isSending = true
        errorMessage = nil
        let type = event.justificationType
        let day = CVDate.dayKey(event.date)
        let request = JustificationRequest(
            evtType: type,
            causalCode: causal,
            dateStart: day,
            dateEnd: type == 0 ? CVDate.dayKey(endDate) : day,
            time: type == 0 ? nil : TimeOfDay.string(minutes),
            reason: reason.trimmingCharacters(in: .whitespacesAndNewlines),
            pickup: type == 2 ? pickup.trimmingCharacters(in: .whitespaces).nilIfEmpty : nil,
            hPos: event.hour.flatMap { $0 > 0 ? $0 : nil },
            otherInfo: otherInfo.sorted().map(JustificationRequest.InfoID.init)
        )
        Task {
            defer { isSending = false }
            do {
                try await model.justify(request)
                Haptics.success()
                host?.showToast("Giustificazione inviata: ora la scuola deve approvarla", icon: "checkCircle")
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// "08:40" → minuti dalla mezzanotte.
    private static func minutes(from time: String?) -> Int? {
        guard let parts = time?.split(separator: ":"), parts.count >= 2,
              let hours = Int(parts[0]), let minutes = Int(parts[1]) else { return nil }
        return hours * 60 + minutes
    }

    /// Campo di testo come gli altri campi del modulo (contenitore, angoli ampi).
    private struct FieldStyle: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(.m3(15))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Theme.surfaceContainerHighest, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
        }
    }
}
