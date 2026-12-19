import SwiftUI

/// Voti: media generale con i periodi, medie delle materie e voti recenti (senza andamento, obiettivo
/// ed "E se prendessi…", che restano sull'iPhone).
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
                    GradesSections(book: book, period: nil)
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
                GradesSections(book: book, period: period.position)
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(period.name)
        .watchBackground()
    }
}

/// Materie e voti recenti (dell'anno o di un periodo).
private struct GradesSections: View {
    let book: GradeBook
    let period: Int?

    var body: some View {
        let subjects = book.subjects(in: period).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        let recent = book.grades(in: period).sorted { $0.date > $1.date }.prefix(10)
        WatchEyebrow("Materie")
            .padding(.top, 4)
        WatchListGroup {
            ForEach(subjects) { subject in
                NavigationLink {
                    SubjectGradesView(subject: subject, period: period)
                } label: {
                    AverageRow(title: subject.name.nameCased, average: subject.average,
                               detail: subject.lastGrade.map { "Ultimo: \($0.displayValue)" })
                }
                .buttonStyle(.watchRow)
            }
        }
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
                    .padding(.horizontal, 14)
            }
            .frame(width: 96, height: 96)
            Text(title)
                .font(.m3(14, weight: 600))
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Riga con una media: nome, dettaglio e media nel suo tono.
private struct AverageRow: View {
    let title: String
    let average: Double?
    var detail: String?

    var body: some View {
        WatchRow {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.m3(14, weight: 600))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    if let detail {
                        Text(detail)
                            .font(.m3(11))
                            .foregroundStyle(Theme.secondaryInk)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                GradeBadge(text: GradeFormat.short(average.map { ($0 * 100).rounded() / 100 }), tone: Theme.tone(value: average), size: 36)
            }
        }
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
                    Text(showsSubject ? grade.subjectName.nameCased : grade.kind)
                        .font(.m3(13, weight: 600))
                        .foregroundStyle(Theme.ink)
                        .strikethrough(grade.canceled)
                        .lineLimit(2)
                    Text(showsSubject ? "\(WatchDates.short(grade.date)) · \(grade.kind)" : WatchDates.short(grade.date))
                        .font(.m3(11))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .opacity(grade.canceled ? 0.6 : 1)
    }
}

/// Media e voti di una materia.
private struct SubjectGradesView: View {
    let subject: SubjectSummary
    let period: Int?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                AverageHeader(average: subject.average, title: subject.name.nameCased,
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
private struct GradeDetail: View {
    let grade: Grade

    var body: some View {
        let tone = Theme.tone(grade)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    GradeBadge(text: grade.displayValue, tone: tone, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(grade.subjectName.nameCased)
                            .font(.m3(14, weight: 600))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(3)
                        Text(grade.kind)
                            .font(.m3(12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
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
            .padding(.horizontal, 4)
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
