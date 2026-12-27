import SwiftUI

/// Le impostazioni della generazione, nel foglio e nell'introduzione (disposizione della 5.0, richiesta dell'utente: non
/// più un elenco di opzioni una sotto l'altra). Prima, in grande, le due cose che servono sempre: quando comincia la
/// prima ora e quanto dura. Attaccata sotto c'è la giornata che ne esce, dove si toccano i passaggi tra le ore per
/// mettere gli intervalli. Il resto, che va quasi sempre bene com'è, sta in una frase con le scelte da toccare.
struct TimetableGenerationFields: View {
    @Environment(AppModel.self) private var model
    @Binding var settings: GenerationSettings
    @State private var pickingStart = false

    /// Con ore fuori dalle mezz'ore, applicando la bozza, l'orario passa all'allineamento libero.
    private var leavesAlignment: Bool {
        model.timetable.alignment == .automatic
            && !(settings.firstHourStart % 30 == 0 && (settings.hourLength == 30 || settings.hourLength == 60))
    }

    var body: some View {
        // Lo spazio di ogni parte che si apre sta dentro la parte stessa: chiudendosi non lascia vuoti.
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                startTile
                lengthTile
            }
            .fixedSize(horizontal: false, vertical: true)
            SchoolDay(settings: $settings)
                .padding(.top, 2)
            CollapsibleContent(isExpanded: leavesAlignment, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    Icon("alignFree", size: 20)
                    Text("BCW tiene questi orari esatti: applicando la bozza l'orario passerà all'allineamento libero.")
                        .font(.m3(13))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.horizontal, 8)
            }
            GenerationSentence(settings: $settings)
                .padding(.top, 20)
        }
        .animation(Motion.spatial, value: leavesAlignment)
        .sheet(isPresented: $pickingStart) {
            M3TimePickerSheet(minutes: settings.firstHourStart) { minutes in
                withAnimation(Motion.spatial) { settings.firstHourStart = minutes }
            }
        }
    }

    private var startTile: some View {
        Button { pickingStart = true } label: {
            BigTile(label: "Prima ora", value: TimeOfDay.string(settings.firstHourStart), container: Theme.primaryContainer,
                    foreground: Theme.onPrimaryContainer, corners: Self.corners(topLeading: true)) {
                HStack(spacing: 6) {
                    Icon("schedule", size: 18)
                    Text("Cambia")
                        .font(.m3(14, weight: 600))
                }
            }
        }
        .buttonStyle(.pressable(radius: Theme.radii.xs, pressed: Theme.radii.xs))
        .accessibilityLabel("Inizio della prima ora")
        .accessibilityValue(TimeOfDay.string(settings.firstHourStart))
    }

    private var lengthTile: some View {
        BigTile(label: "Durata di un'ora", value: "\(settings.hourLength)", unit: "min", container: Theme.secondaryContainer,
                foreground: Theme.onSecondaryContainer, corners: Self.corners(topLeading: false)) {
            HStack(spacing: 8) {
                lengthButton("minus", "5 minuti in meno", by: -5)
                lengthButton("plus", "5 minuti in più", by: 5)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func lengthButton(_ icon: String, _ label: String, by step: Int) -> some View {
        let range = 30...120
        return Button {
            Haptics.selection()
            withAnimation(Motion.spatial) {
                settings.hourLength = min(range.upperBound, max(range.lowerBound, settings.hourLength + step))
            }
        } label: {
            Icon(icon, size: 20)
                .foregroundStyle(Theme.onSecondaryContainer)
                .frame(width: 52, height: 40)
                .background(Theme.surface.opacity(0.6), in: .rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable(radius: 20, pressed: 12))
        .disabled(step < 0 ? settings.hourLength <= range.lowerBound : settings.hourLength >= range.upperBound)
        .accessibilityLabel(label)
        .accessibilityValue("\(settings.hourLength) minuti")
    }

    private static func corners(topLeading: Bool) -> RectangleCornerRadii {
        let large = Theme.radii.xl, small = Theme.radii.xs
        return RectangleCornerRadii(topLeading: topLeading ? large : small, bottomLeading: small, bottomTrailing: small,
                                    topTrailing: topLeading ? small : large)
    }
}

/// Un numero grande con il suo comando: le due domande principali.
private struct BigTile<Control: View>: View {
    let label: String
    let value: String
    var unit: String?
    let container: Color
    let foreground: Color
    let corners: RectangleCornerRadii
    @ViewBuilder let control: () -> Control

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.m3(14, weight: 600))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.numeral(44, weight: 600))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if let unit {
                    Text(unit)
                        .font(.m3(16, weight: 600))
                }
            }
            Spacer(minLength: 0)
            control()
                .frame(minHeight: 40)
        }
        .foregroundStyle(foreground)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(container, in: .rect(cornerRadii: corners, style: .continuous))
        .contentShape(.rect)
    }
}

// MARK: - La giornata

/// La giornata di scuola com'è con quelle ore: un blocco per ora con gli orari sotto. Un tocco sul passaggio tra due ore
/// ci mette un intervallo; toccandone uno, sulla giornata o nella sua etichetta, si cambia o si toglie.
private struct SchoolDay: View {
    @Environment(AppModel.self) private var model
    @Binding var settings: GenerationSettings
    @State private var selected: UUID?

    /// Quante ore si disegnano: quelle che la scuola ha davvero, se si sa.
    private var hours: Int {
        let usual = 6
        let seen = model.lessonsByDay.values.lazy.flatMap(\.self).map(\.hour).max() ?? usual
        return min(8, max(usual - 1, seen))
    }

    var body: some View {
        let breaks = settings.breaks.sorted { $0.start < $1.start }
        let hours = hours
        VStack(alignment: .leading, spacing: 0) {
            DayStrip(settings: settings, hours: hours, selected: selected) { id in
                toggle(id)
            } onBetween: { hour in
                add(at: settings.firstHourStart + settings.hourLength * hour - 10)
            }
            FlowLayout(spacing: 8) {
                ForEach(breaks) { rule in
                    FilterChip(title: "\(TimeOfDay.string(rule.start)) · \(rule.duration) min", icon: "coffee",
                               isSelected: selected == rule.id) { toggle(rule.id) }
                }
                FilterChip(title: "Aggiungi intervallo", icon: "plus", isSelected: false) {
                    add(at: breaks.last.map { $0.start + 120 } ?? settings.firstHourStart + settings.hourLength * 3 - 10)
                }
                if breaks.isEmpty {
                    Text("o tocca tra due ore")
                        .font(.m3(13))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .frame(minHeight: 32)
                }
            }
            .padding(.top, 14)
            CollapsibleContent(isExpanded: selected != nil, spacing: 14) {
                if let index = settings.breaks.firstIndex(where: { $0.id == selected }) {
                    editor(settings.breaks[index].id)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(Theme.surfaceContainerHigh,
                    in: .rect(cornerRadii: RectangleCornerRadii(topLeading: Theme.radii.xs, bottomLeading: Theme.radii.xl,
                                                                bottomTrailing: Theme.radii.xl, topTrailing: Theme.radii.xs),
                              style: .continuous))
    }

    /// Per id e non per posizione: togliendo un intervallo la riga che si chiude legge ancora il suo.
    private func editor(_ id: UUID) -> some View {
        HStack(spacing: 12) {
            TimeField(minutes: value(of: id, \.start, default: 0))
            Spacer(minLength: 0)
            M3Stepper(value: value(of: id, \.duration, default: 10), range: 5...60, step: 5) { "\($0) min" }
            IconButton("trash", label: "Rimuovi l'intervallo", kind: .danger, size: 40) {
                withAnimation(Motion.spatial) {
                    selected = nil
                    settings.breaks.removeAll { $0.id == id }
                }
            }
        }
    }

    private func value(of id: UUID, _ field: WritableKeyPath<GenerationSettings.BreakRule, Int>, default fallback: Int) -> Binding<Int> {
        Binding {
            settings.breaks.first { $0.id == id }?[keyPath: field] ?? fallback
        } set: { value in
            guard let index = settings.breaks.firstIndex(where: { $0.id == id }) else { return }
            withAnimation(Motion.spatial) { settings.breaks[index][keyPath: field] = value }
        }
    }

    private func toggle(_ id: UUID) {
        Haptics.selection()
        withAnimation(Motion.spatial) { selected = selected == id ? nil : id }
    }

    private func add(at start: Int) {
        Haptics.selection()
        let rule = GenerationSettings.BreakRule(start: min(max(0, start), 23 * 60), duration: 10)
        withAnimation(Motion.spatial) {
            settings.breaks.append(rule)
            selected = rule.id
        }
    }
}

private struct DayStrip: View {
    let settings: GenerationSettings
    let hours: Int
    let selected: UUID?
    let onBreak: (UUID) -> Void
    let onBetween: (Int) -> Void

    private var start: Int { settings.firstHourStart }
    private var length: Int { settings.hourLength * hours }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 2) {
                        ForEach(1...hours, id: \.self) { block($0) }
                    }
                    ForEach(settings.breaks.filter { $0.start + $0.duration > start && $0.start < start + length }) { rule in
                        breakPill(rule, width: width)
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tapped(at: $0.location.x, width: width) })
            }
            .frame(height: 60)
            // Gli orari sui bordi delle ore, ognuno centrato sul suo.
            GeometryReader { geometry in
                ForEach(0...hours, id: \.self) { hour in
                    Text(TimeOfDay.string((start + settings.hourLength * hour) % (24 * 60)))
                        .font(.numeral(11, weight: 600))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .fixedSize()
                        .position(x: geometry.size.width * CGFloat(hour) / CGFloat(hours), y: 8)
                }
            }
            .frame(height: 16)
        }
        // Posto a metà del primo e dell'ultimo orario.
        .padding(.horizontal, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hours) ore da \(settings.hourLength) minuti, dalle \(TimeOfDay.string(start)) alle \(TimeOfDay.string(start + length))")
    }

    private func block(_ hour: Int) -> some View {
        let leading = hour == 1 ? Theme.radii.l : Theme.radii.xs
        let trailing = hour == hours ? Theme.radii.l : Theme.radii.xs
        return Text("\(hour)ª")
            .font(.numeral(17, weight: 600))
            .foregroundStyle(Theme.onSurfaceVariant)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surfaceContainerLowest,
                        in: .rect(cornerRadii: RectangleCornerRadii(topLeading: leading, bottomLeading: leading,
                                                                    bottomTrailing: trailing, topTrailing: trailing),
                                  style: .continuous))
    }

    private func breakPill(_ rule: GenerationSettings.BreakRule, width: CGFloat) -> some View {
        let isOn = rule.id == selected
        let x = { (minute: Int) in width * min(1, max(0, CGFloat(minute - start) / CGFloat(length))) }
        let natural = x(rule.start + rule.duration) - x(rule.start)
        // Anche dieci minuti si devono vedere e toccare.
        let shown = max(natural, 20)
        return Icon("coffee", size: 14)
            .foregroundStyle(isOn ? Theme.onTertiary : Theme.onTertiaryContainer)
            .frame(width: shown, height: 60)
            .background(isOn ? Theme.tertiary : Theme.tertiaryContainer,
                        in: .rect(cornerRadius: isOn ? Theme.radii.s : shown / 2, style: .continuous))
            .padding(.horizontal, 2)
            .background(Theme.surfaceContainerHigh)
            .offset(x: min(max(0, x(rule.start) - (shown - natural) / 2 - 2), max(0, width - shown - 4)))
            .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func tapped(at x: CGFloat, width: CGFloat) {
        let minute = CGFloat(start) + x / width * CGFloat(length)
        let reach = 14 / width * CGFloat(length)
        let near = settings.breaks.filter { minute > CGFloat($0.start) - reach && minute < CGFloat($0.start + $0.duration) + reach }
        if let touched = near.min(by: { distance($0, minute) < distance($1, minute) }) {
            onBreak(touched.id)
        } else {
            let hour = Int(((minute - CGFloat(start)) / CGFloat(settings.hourLength)).rounded())
            onBetween(min(hours - 1, max(1, hour)))
        }
    }

    private func distance(_ rule: GenerationSettings.BreakRule, _ minute: CGFloat) -> CGFloat {
        abs(CGFloat(rule.start) + CGFloat(rule.duration) / 2 - minute)
    }
}

// MARK: - Il resto, in una frase

/// "Il modello guarda / le ultime 6 settimane e usa / i nomi corti per le materie": le parole colorate sono le scelte. Una
/// scelta per riga, sempre, e in testa alla riga (richiesta dell'utente): con un'opzione più corta o più lunga si sposta
/// solo il seguito della sua riga e l'altezza non cambia.
private struct GenerationSentence: View {
    @Environment(AppModel.self) private var model
    @Binding var settings: GenerationSettings

    private static let weeks = [(2, "le ultime 2 settimane"), (4, "le ultime 4 settimane"), (6, "le ultime 6 settimane"),
                                (10, "le ultime 10 settimane"), (0, "tutto l'anno")]

    var body: some View {
        let preferences = model.preferences
        VStack(alignment: .leading, spacing: 8) {
            if model.smart.canWrite {
                line("guarda", label: "Chi ricava l'orario", value: preferences.timetableUsesModel ? "Il modello" : "BCW",
                     icon: preferences.timetableUsesModel ? "sparkles" : nil) {
                    MenuItem("Il modello", subtitle: "Riconosce supplenze, scambi e orari cambiati da poco",
                             checked: preferences.timetableUsesModel) { preferences.timetableUsesModel = true }
                    MenuItem("BCW", subtitle: "Tiene le materie che si ripetono alla stessa ora",
                             checked: !preferences.timetableUsesModel) { preferences.timetableUsesModel = false }
                }
            } else {
                words("BCW guarda")
                    .frame(minHeight: 36)
            }
            line("e usa", label: "Lezioni da esaminare",
                 value: Self.weeks.first { $0.0 == settings.weeks }?.1 ?? "le ultime \(settings.weeks) settimane") {
                ForEach(Self.weeks, id: \.0) { weeks, title in
                    MenuItem(title.capitalizedFirst, checked: weeks == settings.weeks) { settings.weeks = weeks }
                }
            }
            line("per le materie", label: "Nomi delle materie",
                 value: preferences.timetableShortNames ? "i nomi corti" : "i nomi del registro") {
                MenuItem("I nomi corti", subtitle: "Per esempio Italiano o Arte, solo nell'orario",
                         checked: preferences.timetableShortNames) { preferences.timetableShortNames = true }
                MenuItem("I nomi del registro", subtitle: "Per esempio Lingua e letteratura italiana",
                         checked: !preferences.timetableShortNames) { preferences.timetableShortNames = false }
            }
            if model.smart.isPaused {
                HStack(alignment: .top, spacing: 12) {
                    Icon("leaf", size: 20)
                    Text("Con il risparmio energetico il modello è in pausa: l'orario lo ricavano le regole.")
                        .font(.m3(13))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.m3(17, weight: 450))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
    }

    /// Una riga della frase: la scelta e le parole che la seguono.
    private func line(_ text: String, label: String, value: String, icon: String? = nil,
                      @ViewBuilder items: @escaping () -> some View) -> some View {
        HStack(spacing: 8) {
            AppMenu(alignment: .leading) {
                items()
            } label: {
                HStack(spacing: 4) {
                    if let icon { Icon(icon, size: 18) }
                    // Se le parole non ci stanno si rimpicciolisce la scelta: la riga non va mai a capo.
                    Text(value)
                        .font(.m3(16, weight: 600))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Icon("chevronDown", size: 18)
                }
                .foregroundStyle(Theme.onSecondaryContainer)
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(minHeight: 36)
                .background(Theme.secondaryContainer, in: .rect(cornerRadius: 18, style: .continuous))
                .contentShape(.rect(cornerRadius: 18))
            }
            .buttonStyle(.pressable(radius: 18, pressed: 10))
            .accessibilityLabel(label)
            .accessibilityValue(value)
            words(text)
        }
        .animation(Motion.spatialFast, value: value)
    }
}
