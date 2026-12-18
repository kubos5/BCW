import SwiftUI

// MARK: - Materie e docenti

struct SubjectsView: View {
    @Environment(AppModel.self) private var model

    private var sortedSubjects: [Subject] { model.subjects.sorted { $0.order < $1.order } }

    var body: some View {
        content
            .overlay {
                if model.subjects.isEmpty {
                    EmptyState("Nessuna materia", icon: "library")
                }
            }
            .pageChrome("Materie", style: .inline)
            .refreshable { await model.loadGrades() }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            ListGroup {
                ForEach(sortedSubjects) { subject in
                    NavigationLink {
                        SubjectDetailView(subjectId: subject.id, book: model.gradeBook, subjects: model.subjects)
                    } label: {
                        SubjectListRow(subject: subject, average: average(of: subject))
                    }
                    .buttonStyle(.listRow)
                }
            }
            // Sull'iPad largo larga al massimo 860 punti (come la versione web).
            .readableWidth()
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
    }

    private func average(of subject: Subject) -> Double? {
        model.gradeBook.subjects().first { $0.subjectId == subject.id }?.average
    }
}

private struct SubjectListRow: View {
    let subject: Subject
    let average: Double?
    var showsChevron = true

    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Theme.subjectColor(subject.id))
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(subject.name)
                    .font(.m3(16, weight: 550))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                if !subject.teachers.isEmpty {
                    Text(subject.teachers.joined(separator: ", "))
                        .font(.m3(13))
                        .foregroundStyle(Theme.secondaryInk)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer()
            Text(GradeFormat.average(average))
                .font(.numeral(18))
                .foregroundStyle(Theme.gradeColor(value: average))
            if showsChevron {
                Icon("chevronRight", size: 22)
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
        .padding(14)
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}

// MARK: - Libri di testo

struct SchoolbooksView: View {
    @Environment(AppModel.self) private var model
    @State private var loading = false

    var body: some View {
        content
            .overlay {
                if loading && model.schoolbooks.isEmpty {
                    LoadingIndicator(size: 48)
                } else if model.schoolbooks.isEmpty {
                    EmptyState("Nessun libro", icon: "library", description: "La scuola non ha pubblicato le adozioni.")
                }
            }
            .pageChrome("Libri di testo", style: .inline)
            .task {
                loading = true
                await model.loadSchoolbooks()
                loading = false
            }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(model.schoolbooks) { course in
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(course.name)
                        ListGroup {
                            ForEach(course.books) { book in
                                BookRow(book: book)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                            }
                        }
                    }
                }
            }
            .readableWidth()
            .pagePadding()
            .padding(.bottom, Theme.bottomInset)
        }
        .tracksPageScroll()
        .themedBackground()
    }
}

private struct BookRow: View {
    let book: Schoolbook

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(book.title)
                    .font(.m3(15, weight: 600))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let price = book.price, price > 0 {
                    Text(price, format: .currency(code: "EUR"))
                        .font(.m3(14).monospacedDigit())
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            Text([book.subject, book.volume].compactMap { $0 }.joined(separator: " · "))
                .font(.m3(12))
                .foregroundStyle(Theme.primary)
            Text([book.author, book.publisher].compactMap { $0 }.joined(separator: " · "))
                .font(.m3(12))
                .foregroundStyle(Theme.secondaryInk)
            HStack(spacing: 6) {
                if book.toBuy { tag("Da acquistare", Theme.fair) }
                if book.inUse { tag("Già in uso", Theme.good) }
                if book.recommended { tag("Consigliato", Theme.neutral) }
                Spacer()
                if !book.isbn.isEmpty {
                    Text("ISBN \(book.isbn)")
                        .font(.m3(11).monospacedDigit())
                        .foregroundStyle(Theme.secondaryInk)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Pill(text: text, color: color, small: true)
    }
}

// MARK: - Calendario scolastico

struct SchoolCalendarView: View {
    @Environment(AppModel.self) private var model
    /// iPad largo con il contenuto largo almeno 640 punti: anno e prossima vacanza affiancati.
    @State private var wideSummary = false
    /// Foglio delle assenze consentite (matita della card delle assenze).
    @State private var editingLimit = false

    /// Periodi consecutivi di vacanza nei giorni feriali.
    private var holidays: [(start: Date, end: Date)] {
        let days = model.calendarDays.sorted { $0.date < $1.date }
        var result: [(start: Date, end: Date)] = []
        var current: (start: Date, end: Date)?
        for day in days {
            if day.isHoliday && !day.date.isWeekend {
                if let c = current, day.date.timeIntervalSince(c.end) <= 3 * 86_400 {
                    current = (c.start, day.date)
                } else {
                    if let c = current { result.append(c) }
                    current = (day.date, day.date)
                }
            }
        }
        if let current { result.append(current) }
        return result
    }

    private var stats: (done: Int, total: Int) {
        let school = model.calendarDays.filter(\.isSchoolDay)
        return (school.filter { $0.date < Date().startOfDay }.count, school.count)
    }

    var body: some View {
        // Le assenze dell'anno, collegate sotto "Anno scolastico" (4.1.2, come Android).
        let attendance = Attendance(days: model.calendarDays, absences: model.absences,
                                    customLimit: model.preferences.absenceLimit(owner: model.cacheOwner))
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if wideSummary {
                    // iPad largo: anno e assenze a sinistra, la prossima vacanza, con meno contenuto,
                    // accanto e più stretta (come la versione web).
                    HStack(alignment: .top, spacing: 12) {
                        ListGroup {
                            yearProgress
                            attendanceSummary(attendance)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        nextHoliday
                            .frame(width: 300, alignment: .leading)
                            .frame(maxHeight: .infinity)
                            .background(Theme.card, in: .rect(cornerRadius: Theme.radii.li, style: .continuous))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    // Anno scolastico, assenze e prossima vacanza formano una lista segmentata.
                    ListGroup {
                        yearProgress
                        attendanceSummary(attendance)
                        nextHoliday
                    }
                }
                VStack(alignment: .leading, spacing: 24) {
                    holidayList
                }
                .readableWidth()
            }
            .widthAtLeast(640, isOn: $wideSummary)
            .pagePadding()
            .padding(.bottom, 32)
        }
        .tracksPageScroll()
        .themedBackground()
        .pageChrome("Calendario", style: .inline)
        .task { if model.calendarDays.isEmpty { await model.loadCalendar() } }
        // Le assenze servono alla card sotto l'anno scolastico (di solito ci sono già dall'aggiornamento).
        .task(id: model.cacheOwner) { if model.absences.isEmpty { await model.loadAbsences() } }
        .sheet(isPresented: $editingLimit) {
            if let attendance {
                AbsenceLimitSheet(current: attendance.limit,
                                  defaultLimit: Attendance.defaultLimit(schoolDays: attendance.schoolDays),
                                  isCustom: attendance.isCustomLimit) { limit in
                    let owner = model.cacheOwner
                    let defaultLimit = Attendance.defaultLimit(schoolDays: attendance.schoolDays)
                    // Il valore di serie non si salva: se cambiano i giorni di lezione resta un quarto.
                    model.preferences.setAbsenceLimit(limit == defaultLimit ? nil : limit, owner: owner)
                }
            }
        }
    }

    @ViewBuilder
    private func attendanceSummary(_ attendance: Attendance?) -> some View {
        if let attendance {
            AttendanceSummary(attendance: attendance) { editingLimit = true }
        }
    }

    @ViewBuilder
    private var yearProgress: some View {
        if stats.total > 0 {
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow(text: "Anno scolastico")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(stats.done)")
                        .font(.numeral(45))
                        .foregroundStyle(Theme.ink)
                    Text("di \(stats.total) giorni di lezione")
                        .font(.m3(16))
                        .foregroundStyle(Theme.secondaryInk)
                }
                WavyProgress(value: Double(stats.done), total: Double(max(stats.total, 1)))
                Text("Mancano \(stats.total - stats.done) giorni di scuola")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .padding(18)
        }
    }

    @ViewBuilder
    private var nextHoliday: some View {
        if let next = holidays.first(where: { $0.end >= Date().startOfDay }) {
            let daysLeft = CVDate.calendar.dateComponents([.day], from: Date().startOfDay, to: next.start).day ?? 0
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Prossima vacanza", color: Theme.primary)
                VStack(alignment: .leading, spacing: 8) {
                    Text(range(next))
                        .font(.m3(22, weight: 500, rounded: true))
                        .foregroundStyle(Theme.ink)
                    Text(daysLeft <= 0 ? "Sei in vacanza!" : "Tra \(daysLeft) giorni")
                        .font(.m3(16))
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .padding(18)
        }
    }

    @ViewBuilder
    private var holidayList: some View {
        SectionHeader("Vacanze e chiusure")
        ListGroup {
            ForEach(holidays.indices, id: \.self) { i in
                let h = holidays[i]
                HStack(spacing: 12) {
                    Icon(h.end < Date().startOfDay ? "checkCircle" : "sun")
                        .foregroundStyle(h.end < Date().startOfDay ? Theme.secondaryInk : Theme.fair)
                    Text(range(h))
                        .font(.m3(15))
                        .foregroundStyle(h.end < Date().startOfDay ? Theme.secondaryInk : Theme.ink)
                    Spacer()
                    let count = (CVDate.calendar.dateComponents([.day], from: h.start, to: h.end).day ?? 0) + 1
                    Text(count == 1 ? "1 giorno" : "\(count) giorni")
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
            }
            if holidays.isEmpty {
                Text("Il calendario non è ancora disponibile.")
                    .font(.m3(14))
                    .foregroundStyle(Theme.secondaryInk)
                    .padding(16)
            }
        }
    }

    private func range(_ h: (start: Date, end: Date)) -> String {
        h.start.isSameDay(as: h.end) ? h.start.longDay : "\(h.start.shortDay) – \(h.end.shortDay)"
    }
}

/// Le assenze dell'anno (4.1.2, richiesta dell'utente, come Android): i giorni di assenza finora, la parte dei
/// giorni di lezione in classe e da assente in una barra divisa e quante assenze restano prima del limite
/// della scuola (di serie un quarto dei giorni di lezione; si cambia con la matita).
private struct AttendanceSummary: View {
    let attendance: Attendance
    let editLimit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Assenze")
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
        .padding(18)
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
