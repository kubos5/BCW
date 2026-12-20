import SwiftUI

/// Voti: media generale, la voce delle medie delle materie (in una pagina a parte, richiesta dell'utente,
/// dicembre 2026), i periodi e i voti recenti (senza andamento, obiettivo ed "E se prendessi…", che restano
/// sull'iPhone).
struct GradesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let book = model.gradeBook
        ScrollView {
            VStack(spacing: 8) {
                if book.grades.isEmpty {
                    if model.isRefreshing && model.lastUpdated == nil {
                        ProgressView().tint(Theme.primary).padding(.top, 30)
                    } else {
                        WatchEmptyState(icon: "grades", title: "Ancora nessun voto", shape: .sunny)
                    }
                } else {
                    AverageHeader(average: book.average(), title: "Media generale", subtitle: model.preferences.averageMode.title)
                    SubjectsLink(book: book, period: nil)
                    let periods = book.activePeriods
                    if periods.count > 1 {
                        WatchEyebrow("Periodi")
                            .padding(.top, 4)
                        WatchListGroup {
                            ForEach(periods) { period in
                                NavigationLink {
                                    PeriodGradesView(period: period)
                                } label: {
                                    AverageRow(title: period.name, average: book.average(period: period.position),
                                               detail: count(book.grades(in: period.position)))
                                }
                                .buttonStyle(.watchRow)
                            }
                        }
                    }
                    RecentGrades(book: book, period: nil)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Voti")
        .watchPageBackground()
    }

    private func count(_ grades: [Grade]) -> String {
        "\(grades.count) \(grades.count == 1 ? "voto" : "voti")"
    }
}

/// Media e voti di un periodo.
private struct PeriodGradesView: View {
    let period: Period
    @Environment(AppModel.self) private var model

    var body: some View {
        let book = model.gradeBook
        ScrollView {
            VStack(spacing: 8) {
                AverageHeader(average: book.average(period: period.position), title: period.name)
                SubjectsLink(book: book, period: period)
                RecentGrades(book: book, period: period.position)
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(period.name)
        .watchBackground()
    }
}

/// Voce che apre le medie delle materie (dell'anno o di un periodo): quante sono e quante sotto il 6.
private struct SubjectsLink: View {
    let book: GradeBook
    let period: Period?

    var body: some View {
        let subjects = book.subjects(in: period?.position)
        let insufficient = subjects.filter { ($0.average ?? 10) < 6 }.count
        let count = "\(subjects.count) \(subjects.count == 1 ? "materia" : "materie")"
        let detail = insufficient == 0 ? count
            : "\(count) · \(insufficient == 1 ? "1 insufficienza" : "\(insufficient) insufficienze")"
        WatchListGroup {
            NavigationLink {
                SubjectAveragesView(period: period)
            } label: {
                WatchRow {
                    HStack(spacing: 8) {
                        // Sui 40 mm senza la forma: accanto il titolo andava su tre righe e veniva troncato.
                        if !WatchScreen.isSmall {
                            ShapeIcon(icon: "school", shape: .cookie9Sided, fill: Theme.secondaryContainer,
                                      ink: Theme.onSecondaryContainer, size: 30)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            WordText("Medie delle materie", size: 14)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(2)
                            Text(detail)
                                .font(.m3(11))
                                .foregroundStyle(insufficient == 0 ? Theme.secondaryInk : Theme.error)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Icon("chevronRight", size: 14)
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
            }
            .buttonStyle(.watchRow)
        }
        .padding(.top, 4)
    }
}

/// Le medie delle materie (dell'anno o di un periodo), ognuna apre i suoi voti.
private struct SubjectAveragesView: View {
    let period: Period?
    @Environment(AppModel.self) private var model

    var body: some View {
        let subjects = model.gradeBook.subjects(in: period?.position)
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        ScrollView {
            VStack(spacing: 8) {
                if let period {
                    WatchEyebrow(period.name)
                }
                WatchListGroup {
                    ForEach(subjects) { subject in
                        NavigationLink {
                            SubjectGradesView(subject: subject, period: period?.position)
                        } label: {
                            AverageRow(title: subject.name, average: subject.average,
                                       detail: subject.lastGrade.map { "Ultimo: \($0.displayValue)" })
                        }
                        .buttonStyle(.watchRow)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Materie")
        .watchBackground()
    }
}

/// Gli ultimi 10 voti (dell'anno o di un periodo).
private struct RecentGrades: View {
    let book: GradeBook
    let period: Int?

    var body: some View {
        let recent = book.grades(in: period).sorted { $0.date > $1.date }.prefix(10)
        WatchEyebrow("Voti recenti")
            .padding(.top, 4)
        WatchListGroup {
            ForEach(Array(recent)) { grade in
                NavigationLink {
                    GradeDetail(grade: grade)
                } label: {
                    GradeRow(grade: grade, showsSubject: true)
                }
                .buttonStyle(.watchRow)
            }
        }
    }
}

/// Media in grande dentro l'anello di avanzamento.
struct AverageHeader: View {
    let average: Double?
    let title: String
    var subtitle: String?

    var body: some View {
        let tone = Theme.tone(value: average)
        VStack(spacing: 4) {
            ZStack {
                WatchRing(progress: (average ?? 0) / 10, color: tone.color, track: tone.container.opacity(0.45), lineWidth: 8)
                Text(GradeFormat.average(average))
                    .font(.numeral(26))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
            }
            .frame(width: 96, height: 96)
            Text(title)
                .font(.m3(14, weight: 600))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, WatchMetrics.inset)
        .accessibilityElement(children: .combine)
    }
}

/// Riga con una media (di una materia o di un periodo): nome, dettaglio, il numero nel suo tono e sotto la
/// barra da 0 a 10.
private struct AverageRow: View {
    let title: String
    let average: Double?
    var detail: String?

    var body: some View {
        let tone = Theme.tone(value: average)
        WatchRow {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        WordText(title, size: 14)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(4)
                        if let detail {
                            Text(detail)
                                .font(.m3(11))
                                .foregroundStyle(Theme.secondaryInk)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    WatchAverage(average: average)
                }
                WatchProgressBar(progress: (average ?? 0) / 10, color: tone.color, track: tone.container.opacity(0.6), height: 5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Un voto: valore nel suo tono, materia (o tipo) e data.
struct GradeRow: View {
    let grade: Grade
    var showsSubject = false

    var body: some View {
        WatchRow {
            HStack(spacing: 8) {
                GradeBadge(text: grade.displayValue, tone: Theme.tone(grade), size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    WordText(showsSubject ? grade.subjectName : grade.kind, size: 13)
                        .foregroundStyle(Theme.ink)
                        .strikethrough(grade.canceled)
                        .lineLimit(3)
                    PairText(first: WatchDates.short(grade.date), second: showsSubject ? grade.kind : "")
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                }
                Spacer(minLength: 0)
            }
        }
        .opacity(grade.canceled ? 0.6 : 1)
    }
}

/// Media e voti di una materia.
struct SubjectGradesView: View {
    let subject: SubjectSummary
    let period: Int?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                AverageHeader(average: subject.average, title: subject.name,
                              subtitle: "\(subject.grades.count) \(subject.grades.count == 1 ? "voto" : "voti")")
                WatchListGroup {
                    ForEach(subject.grades.sorted { $0.date > $1.date }) { grade in
                        NavigationLink {
                            GradeDetail(grade: grade)
                        } label: {
                            GradeRow(grade: grade)
                        }
                        .buttonStyle(.watchRow)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        // Il nome per intero sta sotto la media.
        .navigationTitle("Materia")
        .watchBackground(Theme.tone(value: subject.average).container)
    }
}

/// Tutti i dati di un voto.
struct GradeDetail: View {
    let grade: Grade

    var body: some View {
        let tone = Theme.tone(grade)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    GradeBadge(text: grade.displayValue, tone: tone, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        WordText(grade.subjectName, size: 14)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(3)
                        Text(grade.kind)
                            .font(.m3(12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
                .padding(.horizontal, WatchMetrics.inset)
                WatchListGroup {
                    detailRow("Data", grade.date.longDay)
                    if !grade.periodName.isEmpty { detailRow("Periodo", grade.periodName) }
                    if let teacher = grade.teacherName { detailRow("Docente", teacher) }
                    if let weight = grade.weight, weight != 1, weight > 0 {
                        detailRow("Peso", GradeFormat.short(weight))
                    }
                    if grade.canceled {
                        detailRow("Stato", "Annullato")
                    } else if !grade.countsTowardAverage {
                        detailRow("Media", "Non fa media")
                    }
                }
                if let notes = grade.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.m3(13))
                        .foregroundStyle(Theme.ink)
                        .watchCard()
                }
                if let skill = grade.skillDescription {
                    Text(skill)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .watchCard()
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Voto")
        .watchBackground(tone.container)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        WatchRow {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.m3(11, weight: 600))
                    .foregroundStyle(Theme.secondaryInk)
                Text(value)
                    .font(.m3(13))
                    .foregroundStyle(Theme.ink)
            }
        }
    }
}
