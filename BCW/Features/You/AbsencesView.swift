import SwiftUI

struct AbsencesView: View {
    @Environment(AppModel.self) private var model
    @State private var kind: AbsenceEvent.Kind?
    @State private var onlyPending = false
    /// iPad largo con la pagina larga almeno 792 punti: contatori e filtri a sinistra, mesi a destra.
    @State private var isSplit = false
    /// Giustificazioni online della scuola (solo account genitore; `nil` se non attive o non arrivate).
    @State private var justification: JustificationConfig?
    @State private var justifying: AbsenceEvent?

    private var filtered: [AbsenceEvent] {
        model.absences.filter { a in
            (kind == nil || a.kind == kind || (kind == .late && a.kind == .shortLate))
                && (!onlyPending || !a.isJustified)
        }
    }

    private var byMonth: [(Date, [AbsenceEvent])] {
        Dictionary(grouping: filtered, by: { $0.date.startOfMonth })
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        ZStack {
            if isSplit {
                // iPad largo: contatori, avviso e filtri in una colonna laterale, i mesi a destra.
                SplitPage(sideWidth: 340, refresh: { await refresh() }) {
                    VStack(alignment: .leading, spacing: 18) {
                        AttendanceCard()
                        counters
                        warning
                        FlowLayout(spacing: 8) { chips }
                    }
                } main: {
                    months
                }
                .animation(Motion.spatial, value: filtered)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        AttendanceCard()
                        counters
                        warning
                        ChipRow { chips }
                        months
                    }
                    .pagePadding()
                    .padding(.bottom, 32)
                    .animation(Motion.spatial, value: filtered)
                }
                .tracksPageScroll()
                .refreshable { await refresh() }
            }
        }
        // Sull'iPad largo, da 792 punti di pagina, in due colonne.
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .themedBackground()
        .pageChrome("Assenze e ritardi", style: .inline)
        // Account genitore: le giustificazioni online, se la scuola le ha attivate (richiesta dell'utente, 4.1).
        .task(id: model.sessionID) {
            justification = model.isParentAccount ? await model.justificationConfig() : nil
        }
        .sheet(item: $justifying) { event in
            if let justification {
                JustificationSheet(event: event, config: justification)
            }
        }
    }

    /// Il calendario dice quanti sono i giorni di lezione, per la card in cima.
    private func refresh() async {
        async let absences: Void = model.loadAbsences()
        async let calendar: Void = model.loadCalendar()
        _ = await (absences, calendar)
    }

    /// L'evento si può giustificare da qui (account genitore, tipo attivo, entro i giorni della scuola).
    private func canJustify(_ event: AbsenceEvent) -> Bool {
        guard model.isParentAccount, let justification else { return false }
        return justification.allows(event)
    }

    @ViewBuilder
    private var warning: some View {
        if !model.unjustifiedAbsences.isEmpty {
            HStack(spacing: 12) {
                Icon("alertCircleFill", size: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.unjustifiedAbsences.count == 1
                         ? "Hai un evento da giustificare"
                         : "Hai \(model.unjustifiedAbsences.count) eventi da giustificare")
                        .font(.m3(14, weight: 600))
                    if model.unjustifiedAbsences.contains(where: canJustify) {
                        Text(model.unjustifiedAbsences.count == 1 ? "Puoi giustificarlo da qui, con «Giustifica»."
                             : "Puoi giustificarli da qui, con «Giustifica».")
                            .font(.m3(13))
                    }
                }
            }
            .foregroundStyle(Theme.onPoorContainer)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.poorContainer, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
        }
    }

    @ViewBuilder
    private var chips: some View {
        FilterChip(title: "Da giustificare", icon: "alertCircle", isSelected: onlyPending) {
            onlyPending.toggle()
        }
        FilterChip(title: "Tutti", isSelected: kind == nil) { kind = nil }
        ForEach([AbsenceEvent.Kind.absence, .late, .earlyExit]) { k in
            FilterChip(title: k.pluralTitle, icon: k.icon, isSelected: kind == k) {
                kind = kind == k ? nil : k
            }
        }
    }

    /// I mesi, ognuno in una lista segmentata (sull'iPad largo in colonne, come la versione web).
    @ViewBuilder
    private var months: some View {
        if filtered.isEmpty {
            EmptyState("Nessun evento", icon: "checkCircle", description: "Nessuna assenza, ritardo o uscita registrati.")
        } else {
            AdaptiveColumns(minimum: 380, spacing: 20) {
                ForEach(byMonth, id: \.0) { month, events in
                    ListGroup(month.monthYear) {
                        ForEach(events) { event in
                            VStack(alignment: .leading, spacing: 10) {
                                // Data, icona e stato restano centrati sull'intera riga,
                                // anche quando dettaglio e motivo occupano più righe.
                                HStack(spacing: 12) {
                                    VStack(spacing: 0) {
                                        Text(event.date.it("d"))
                                            .font(.numeral(22))
                                            .foregroundStyle(Theme.ink)
                                        Text(event.date.weekdayShort.uppercased())
                                            .font(.m3(11, weight: 600))
                                            .foregroundStyle(Theme.secondaryInk)
                                    }
                                    .frame(width: 44)
                                    AbsenceRow(absence: event, showsReason: true)
                                }
                                if canJustify(event) {
                                    Button {
                                        justifying = event
                                    } label: {
                                        Label { Text(event.isRejected ? "Giustifica di nuovo" : "Giustifica") } icon: { Icon("signature") }
                                    }
                                    .buttonStyle(.m3(.tonal, size: .xs))
                                    .padding(.leading, 56)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
        }
    }

    private var counters: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            GridRow {
                StatTile(title: "Assenze", value: "\(count(.absence))", icon: AbsenceEvent.Kind.absence.icon, tint: Theme.poor,
                         shape: .clover4Leaf, corners: .leading, vertical: true)
                StatTile(title: "Ritardi", value: "\(count(.late) + count(.shortLate))",
                         icon: AbsenceEvent.Kind.late.icon, tint: Theme.fair, shape: .sunny, corners: .center, vertical: true)
                StatTile(title: "Uscite", value: "\(count(.earlyExit))", icon: AbsenceEvent.Kind.earlyExit.icon, tint: Theme.neutral,
                         shape: .cookie6Sided, corners: .trailing, vertical: true)
            }
        }
    }

    private func count(_ kind: AbsenceEvent.Kind) -> Int {
        model.absences.filter { $0.kind == kind }.count
    }
}
