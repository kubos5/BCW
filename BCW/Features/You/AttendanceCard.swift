import SwiftUI

/// In cima ad Assenze e ritardi: quante assenze finora e quante se ne possono ancora fare. I giorni di lezione vengono
/// dal calendario della scuola: senza, la card non c'è.
struct AttendanceCard: View {
    @Environment(AppModel.self) private var model
    /// Foglio delle assenze consentite (matita).
    @State private var editingLimit = false

    var body: some View {
        let attendance = Attendance(days: model.calendarDays, absences: model.absences,
                                    customLimit: model.preferences.absenceLimit(owner: model.cacheOwner))
        // Un contenitore sempre presente: serve anche a chiedere il calendario.
        VStack(spacing: 0) {
            if let attendance {
                AttendanceSummary(attendance: attendance) { editingLimit = true }
            }
        }
        .task(id: model.cacheOwner) { if model.calendarDays.isEmpty { await model.loadCalendar() } }
        .sheet(isPresented: $editingLimit) {
            if let attendance {
                let defaultLimit = Attendance.defaultLimit(schoolDays: attendance.schoolDays)
                AbsenceLimitSheet(current: attendance.limit, defaultLimit: defaultLimit, isCustom: attendance.isCustomLimit) { limit in
                    // Il valore di serie non si salva: se cambiano i giorni di lezione resta un quarto.
                    model.preferences.setAbsenceLimit(limit == defaultLimit ? nil : limit, owner: model.cacheOwner)
                }
            }
        }
    }
}

/// Le assenze dell'anno (4.1.2; in Assenze e ritardi dalla 4.2, richiesta dell'utente, come Android): i giorni di assenza finora, la parte dei
/// giorni di lezione in classe e da assente in una barra divisa e quante assenze restano prima del limite
/// della scuola (di serie un quarto dei giorni di lezione; si cambia con la matita).
private struct AttendanceSummary: View {
    let attendance: Attendance
    let editLimit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Frequenza")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(attendance.absences)")
                    .font(.numeral(45))
                    .foregroundStyle(Theme.ink)
                Text(attendance.absences == 1 ? "giorno di assenza finora" : "giorni di assenza finora")
                    .font(.m3(16))
                    .foregroundStyle(Theme.secondaryInk)
            }
            if let present = attendance.presentShare, let absent = attendance.absentShare {
                AttendanceBar(present: present, absent: absent)
                HStack(spacing: 6) {
                    legend("Presenze \(Self.percent(present))", color: Theme.good)
                    Spacer(minLength: 12)
                    legend("Assenze \(Self.percent(absent))", color: Theme.poor)
                }
                .accessibilityElement(children: .combine)
            }
            M3Divider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(remainingText)
                        .font(.m3(15, weight: 600))
                        .foregroundStyle(attendance.remaining > 0 ? Theme.ink : Theme.poor)
                    Text(limitText)
                        .font(.m3(13))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                IconButton("edit", label: "Cambia le assenze consentite", action: editLimit)
            }
        }
        .card(padding: 18)
    }

    private func legend(_ text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(text)
                .font(.m3(13, weight: 550))
                .foregroundStyle(Theme.ink)
        }
    }

    private var remainingText: String {
        let remaining = attendance.remaining
        if remaining > 0 { return remaining == 1 ? "Puoi fare ancora 1 assenza" : "Puoi fare ancora \(remaining) assenze" }
        if remaining == 0 { return "Hai raggiunto il limite di assenze" }
        return -remaining == 1 ? "Hai superato il limite di 1 assenza" : "Hai superato il limite di \(-remaining) assenze"
    }

    private var limitText: String {
        let days = attendance.limit == 1 ? "1 giorno" : "\(attendance.limit) giorni"
        return attendance.isCustomLimit ? "Limite della scuola: \(days)" : "Limite: \(days), un quarto dei giorni di lezione"
    }

    /// "95%", "4,8%": al massimo un decimale, in italiano.
    private static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0...1)).locale(Locale(identifier: "it_IT")))
    }
}

/// Presenze e assenze in una barra divisa, con lo spazio tra le due parti come le barre di Material 3. Una
/// parte piccolissima resta almeno un punto tondo.
private struct AttendanceBar: View {
    let present: Double
    let absent: Double

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let split = present > 0 && absent > 0
            let gap: CGFloat = split ? 4 : 0
            let available = max(proxy.size.width - gap, 0)
            let absentWidth = split ? min(max(available * absent, height), available - height) : (absent > 0 ? available : 0)
            HStack(spacing: gap) {
                if present > 0 {
                    Capsule().fill(Theme.good).frame(width: max(available - absentWidth, 0))
                }
                if absent > 0 {
                    Capsule().fill(Theme.poor).frame(width: absentWidth)
                }
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// Le assenze che la scuola consente in un anno, se non sono un quarto dei giorni di lezione (4.1.2, come
/// Android). Il valore di serie non si salva (resta un quarto anche se cambiano i giorni di lezione).
private struct AbsenceLimitSheet: View {
    @Environment(\.dismiss) private var dismiss
    let defaultLimit: Int
    let isCustom: Bool
    let save: (Int?) -> Void
    @State private var text: String

    init(current: Int, defaultLimit: Int, isCustom: Bool, save: @escaping (Int?) -> Void) {
        self.defaultLimit = defaultLimit
        self.isCustom = isCustom
        self.save = save
        _text = State(initialValue: String(current))
    }

    /// Il numero scritto, da 0 a 366 giorni.
    private var value: Int? {
        Int(text.trimmingCharacters(in: .whitespaces)).flatMap { (0...366).contains($0) ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("I giorni di assenza che la tua scuola consente in un anno. Di serie sono un quarto dei giorni di lezione (\(defaultLimit)): per la validità dell'anno serve la frequenza di almeno tre quarti dell'orario.")
                        .font(.m3(15))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ListGroup(footer: value == nil ? "Scrivi un numero di giorni da 0 a 366." : nil) {
                        TextFieldRow("Giorni", text: $text, icon: "calendar")
                            .keyboardType(.numberPad)
                    }
                    if isCustom {
                        ListGroup {
                            ButtonRow("Usa il valore di serie (\(defaultLimit))", icon: "history") {
                                save(nil)
                                dismiss()
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .sheetChrome("Assenze consentite", leading: .cancel { dismiss() },
                         trailing: [.confirm("Salva", disabled: value == nil) {
                             guard let value else { return }
                             save(value)
                             dismiss()
                         }])
        }
        .onChange(of: text) { _, new in
            let digits = String(new.filter(\.isWholeNumber).prefix(3))
            if digits != new { text = digits }
        }
        .m3Sheet()
        .m3Detents([.medium, .large])
    }
}
