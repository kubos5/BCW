import SwiftUI

// Gli eventi letti da BCW (4.2): l'icona accanto al titolo, le domande, le correzioni e ciò che si trova sotto una
// verifica. Tutto dipende da `AgendaEvent.smart`, che senza la funzione (o senza BCW+) non c'è.

extension AppModel {
    /// Aggiunge qualcosa alla correzione già fatta dall'utente per un evento.
    func adjust(_ event: AgendaEvent, _ change: (inout EventCorrection) -> Void) {
        var correction = preferences.eventCorrections[event.id] ?? EventCorrection()
        change(&correction)
        correction.asIs = false
        correct(event, correction)
    }

    /// Si può preparare: una prova da oggi in avanti, di una materia che si conosce.
    func canStudy(_ event: AgendaEvent) -> Bool {
        preferences.uses(.study) && event.isActiveTest && event.subjectName != nil && event.localDay >= .today
    }
}

/// A destra del titolo di un evento che BCW legge in modo diverso dal registro: una piccola icona (le stelline, o la
/// matita se l'ha corretto l'utente). Toccandola dice che cos'è cambiato.
struct SmartMark: View {
    let event: AgendaEvent
    @State private var isExplaining = false

    var body: some View {
        if let info = event.smart, let text = info.caption(for: event) {
            Button { isExplaining = true } label: {
                Icon(info.source == .user ? "edit" : "sparkles", size: 16)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .frame(width: 32, height: 32)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            // L'area da toccare è più grande dell'icona, senza allargare la riga del titolo.
            .padding(-6)
            .popover(isPresented: $isExplaining) {
                Text(text)
                    .font(.m3(14))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 260, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .presentationCompactAdaptation(.popover)
            }
            .accessibilityLabel(text)
        }
    }
}

/// Lo stato di una verifica che non si fa più in quel giorno.
struct EventChangePill: View {
    let event: AgendaEvent

    var body: some View {
        switch event.smart?.change {
        case .cancelled: pill("Annullata")
        case .postponed: pill("Rinviata")
        case .movedTo: pill("Spostata")
        default: EmptyView()
        }
    }

    private func pill(_ text: String) -> some View {
        Pill(text: text, color: Theme.secondaryInk, bold: true)
    }
}

/// Sotto un evento su cui BCW non è sicura: la domanda con le due risposte.
struct SmartEventNote: View {
    @Environment(AppModel.self) private var model
    let event: AgendaEvent

    var body: some View {
        // Le domande servono finché c'è tempo per rispondere.
        if let question = event.smart?.question, event.localDay >= .today {
            switch question {
            case .isTest:
                ask("È una verifica?", yes: "Sì", no: "No") {
                    $0.kind = .test
                } otherwise: {
                    $0.kind = event.kind == .test ? .event : event.kind
                }
            case let .isOnDay(day, lesson):
                let target = day.longDay
                ask(lesson ? "\(event.localDay.weekdayName.capitalizedFirst) non hai \(SubjectNames.inSentence(event.title)). La verifica è \(target)?"
                    : "Nel testo c'è un altro giorno. La verifica è \(target)?",
                    yes: SmartText.elided("Sposta al \(day.day)"), no: "Resta qui") {
                    $0.day = day
                } otherwise: {
                    $0.day = event.localDay
                }
            }
        }
    }

    private func ask(_ text: String, yes: String, no: String, confirm: @escaping (inout EventCorrection) -> Void,
                     otherwise: @escaping (inout EventCorrection) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.m3(14, weight: 550))
                .foregroundStyle(Theme.onTertiaryContainer)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 8) {
                Button(yes) { answer(confirm) }
                    .buttonStyle(AnswerStyle(filled: true))
                Button(no) { answer(otherwise) }
                    .buttonStyle(AnswerStyle(filled: false))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.tertiaryContainer, in: .rect(cornerRadius: Theme.radii.m, style: .continuous))
        .padding(.top, 8)
    }

    private func answer(_ change: @escaping (inout EventCorrection) -> Void) {
        Haptics.success()
        withAnimation(Motion.spatial) { model.adjust(event, change) }
    }

    /// Le risposte nei colori della domanda.
    private struct AnswerStyle: ButtonStyle {
        let filled: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: configuration.isPressed ? 8 : 16, style: .continuous)
            let foreground = filled ? Theme.onTertiary : Theme.onTertiaryContainer
            configuration.label
                .font(.m3(14, weight: 600))
                .foregroundStyle(foreground)
                .padding(.horizontal, 14)
                .frame(minWidth: 48, minHeight: 32)
                .background {
                    shape.fill(filled ? Theme.tertiary : .clear)
                        .overlay(shape.fill(foreground.opacity(configuration.isPressed ? 0.12 : 0)))
                }
                .contentShape(shape)
                .animation(Motion.spatialFast, value: configuration.isPressed)
        }
    }
}

/// Nel menu di un evento, le voci per correggere come lo legge BCW.
struct CorrectionMenu: View {
    @Environment(AppModel.self) private var model
    let event: AgendaEvent
    let pickDay: () -> Void

    var body: some View {
        let correction = model.preferences.eventCorrections[event.id]
        Section("Che cos'è") {
            // Un `Picker` avvisa solo se la scelta cambia davvero.
            Picker("Che cos'è", selection: Binding { event.kind } set: { kind in model.adjust(event) { $0.kind = kind } }) {
                Label("Verifica", icon: "test").tag(AgendaEvent.Kind.test)
                Label("Compito", icon: "book").tag(AgendaEvent.Kind.homework)
                Label("Evento", icon: "calendar").tag(AgendaEvent.Kind.event)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Button(action: pickDay) { Label("Cambia giorno…", icon: "editCalendar") }
        }
        let options = subjects(chosen: correction?.subjectId)
        if !options.isEmpty {
            // Il docente ha più materie e BCW non sa quale: la dice l'utente.
            Picker("Materia", selection: Binding<Int?> { event.subjectId } set: { id in model.adjust(event) { $0.subjectId = id } }) {
                ForEach(options) { subject in
                    Label("È \(SubjectNames.inSentence(subject.name))", icon: "library").tag(Int?.some(subject.id))
                }
            }
            .pickerStyle(.inline)
        }
        if let info = event.smart, info.source != .user, info.caption(for: event) != nil {
            Button { model.correct(event, EventCorrection(asIs: true)) } label: { Label("Lascia com'è sul registro", icon: "arrowUturn") }
        }
        if correction != nil {
            Button { model.correct(event, nil) } label: { Label("Togli la correzione", icon: "arrowUturn") }
        }
    }

    private func subjects(chosen id: Int?) -> [Subject] {
        let options = event.smart?.subjectOptions ?? []
        guard let id, let chosen = model.subjects.first(where: { $0.id == id }) else { return options }
        return options + [chosen]
    }
}

/// Il collegamento "Cosa studiare" sotto una verifica.
struct StudyLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Icon("book", size: 16)
                Text("Cosa studiare")
                    .font(.m3(13, weight: 600))
            }
            .foregroundStyle(Theme.onSecondaryContainer)
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .frame(height: 32)
            .background(Theme.secondaryContainer, in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressable(radius: 16, pressed: 8))
        .padding(.top, 8)
    }
}

/// Il riassunto della giornata sotto al giorno in grande: poche frasi composte dai dati (`DaySummary`).
struct DaySummaryCard: View {
    let sentences: [String]

    var body: some View {
        if !sentences.isEmpty {
            HStack(alignment: .center, spacing: 14) {
                Shaped(shape: .cookie9Sided, fill: Theme.tertiaryContainer, size: 40) {
                    Icon("sparkles", size: 20)
                        .foregroundStyle(Theme.onTertiaryContainer)
                }
                Text(sentences.joined(separator: " "))
                    .font(.m3(15, weight: 450))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(Theme.surfaceContainerLow, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }
}
