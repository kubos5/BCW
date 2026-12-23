import Charts
import SwiftUI

// La previsione della media (4.2, richiesta dell'utente): il grafico dell'andamento continua con una linea tratteggiata
// in un ventaglio, sotto c'è il collegamento alla pagina con i dati usati. Il calcolo è di `AverageForecast`.

extension Forecast {
    /// Un valore previsto ha un decimale solo: di più sembrerebbe una certezza.
    static func oneDecimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "it_IT")))
    }

    /// "7,1 – 7,6".
    var range: String { range { "\($0) – \($1)" } }
    /// "tra 7,1 e 7,6", dentro a una frase.
    var spokenRange: String { range { "tra \($0) e \($1)" } }

    private func range(_ text: (String, String) -> String) -> String {
        let low = Forecast.oneDecimal(low), high = Forecast.oneDecimal(high)
        return low == high ? "circa \(low)" : text(low, high)
    }

    var gradesText: String { newGrades == 1 ? "con il prossimo voto" : "con i prossimi \(newGrades) voti" }

    fileprivate var icon: String { direction > 0 ? "trendingUp" : direction < 0 ? "trendingDown" : "timeline" }
    fileprivate var tone: Theme.Tone { direction > 0 ? .good : direction < 0 ? .poor : .neutral }
}

// MARK: - Sul grafico

/// Dove sta la previsione sull'asse del tempo di un grafico: dopo l'ultimo voto, in quasi un quarto della larghezza.
nonisolated struct ForecastSpan: Equatable {
    private static let share = 0.24

    let forecast: Forecast
    let first: Date
    /// L'ultimo voto, da cui parte il ventaglio, e la media di quel giorno.
    let last: Date
    let now: Double
    let end: Date

    init?(_ forecast: Forecast?, first: Date?, last: Date?, now: Double?) {
        guard let forecast, let first, let last, let now, first < last else { return nil }
        self.forecast = forecast
        self.first = first
        self.last = last
        self.now = now
        end = first.addingTimeInterval(last.timeIntervalSince(first) / (1 - Self.share))
    }
}

extension View {
    /// I voti si stringono a sinistra per lasciare posto alla previsione; sotto, i mesi e poi "Previsione".
    @ViewBuilder
    func forecastAxis(_ span: ForecastSpan?) -> some View {
        if let span {
            chartXScale(domain: span.first...span.end)
                .chartXAxis {
                    AxisMarks(values: ForecastAxis.months(span)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated), anchor: .topLeading).font(.m3(11, weight: 500))
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                    AxisMarks(values: [span.end]) { _ in
                        AxisValueLabel(anchor: .topTrailing) { Text("Previsione") }
                            .font(.m3(11, weight: 500))
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                }
        } else {
            chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated)).font(.m3(11, weight: 500))
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
            }
        }
    }
}

private enum ForecastAxis {
    /// L'inizio dei mesi con dei voti. Con pochi giorni di un mese il suo nome finirebbe addosso a quello dopo (o a
    /// "Previsione"): allora non si scrive.
    static func months(_ span: ForecastSpan) -> [Date] {
        let room = span.end.timeIntervalSince(span.first) * 0.1
        let calendar = CVDate.calendar
        guard var month = calendar.dateInterval(of: .month, for: span.first)?.start else { return [] }
        var marks: [Date] = []
        while month <= span.last {
            let shown = max(month, span.first)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            if min(next, span.last).timeIntervalSince(shown) >= room { marks.append(shown) }
            month = next
        }
        return marks
    }
}

/// Il ventaglio della previsione: si apre dalla media di adesso all'intervallo, con la linea tratteggiata verso il valore
/// più probabile e i numeri in piccolo. Disegnato sopra il grafico, non con i suoi segni, che non hanno curve così.
struct ForecastFan: View {
    let proxy: ChartProxy
    let span: ForecastSpan
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            if let plotFrame = proxy.plotFrame,
               let fromX = proxy.position(forX: span.last), let endX = proxy.position(forX: span.end),
               let now = proxy.position(forY: span.now), let center = proxy.position(forY: span.forecast.expected),
               let high = proxy.position(forY: span.forecast.high), let low = proxy.position(forY: span.forecast.low) {
                let plot = geometry[plotFrame]
                // Un intervallo stretto si deve comunque vedere.
                let shape = Shapes(start: CGPoint(x: fromX, y: now), end: endX - 3, top: min(high, center - 5),
                                   bottom: max(low, center + 5), center: center)
                ZStack(alignment: .topLeading) {
                    shape.fan
                        .fill(LinearGradient(colors: [color.opacity(0.16), color.opacity(0.42)],
                                             startPoint: .leading, endPoint: .trailing))
                    shape.edge
                        .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    shape.middle
                        .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3, 7]))
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                        .background { Circle().fill(Theme.surfaceContainerLow).padding(-2) }
                        .position(x: shape.end, y: center)
                    // Sopra il ventaglio, o sotto se in alto non c'è posto: è un dettaglio del grafico.
                    Text(span.forecast.range)
                        .font(.numeral(12, weight: 600))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .fixedSize()
                        .frame(width: plot.width, alignment: .trailing)
                        .offset(y: shape.top >= 26 ? shape.top - 25 : shape.bottom + 10)
                }
                .frame(width: plot.width, height: plot.height, alignment: .topLeading)
                .offset(x: plot.minX, y: plot.minY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Shapes {
        let start: CGPoint
        let end: CGFloat
        let top: CGFloat
        let bottom: CGFloat
        let center: CGFloat

        private func curve(_ path: inout Path, to y: CGFloat) {
            let half = (start.x + end) / 2
            path.addCurve(to: CGPoint(x: end, y: y), control1: CGPoint(x: half, y: start.y), control2: CGPoint(x: half, y: y))
        }

        var fan: Path {
            Path { path in
                path.move(to: start)
                curve(&path, to: top)
                path.addLine(to: CGPoint(x: end, y: bottom))
                let half = (start.x + end) / 2
                path.addCurve(to: start, control1: CGPoint(x: half, y: bottom), control2: CGPoint(x: half, y: start.y))
                path.closeSubpath()
            }
        }

        var edge: Path {
            Path { path in
                path.move(to: CGPoint(x: end, y: top))
                path.addLine(to: CGPoint(x: end, y: bottom))
            }
        }

        var middle: Path {
            Path { path in
                path.move(to: start)
                curve(&path, to: center)
            }
        }
    }
}

// MARK: - Sotto il grafico

private struct ForecastIcon: View {
    let forecast: Forecast
    let size: CGFloat

    var body: some View {
        Shaped(shape: .cookie9Sided, fill: forecast.tone.container, size: size) {
            Icon(forecast.icon, size: size / 2)
                .foregroundStyle(forecast.tone.onContainer)
        }
    }
}

/// Con quanti voti è fatta la previsione e la pagina con i dettagli.
struct ForecastLink: View {
    let forecast: Forecast
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ForecastIcon(forecast: forecast, size: 40)
                ForecastTitle(forecast: forecast, size: 15)
                Icon("chevronRight", size: 20)
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .background(Theme.surfaceContainerHigh, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
        }
        .buttonStyle(.pressable(radius: Theme.radii.l, pressed: Theme.radii.m))
        .accessibilityLabel("Previsione: \(forecast.spokenRange) \(forecast.gradesText)")
        .accessibilityHint("Mostra da dove viene")
    }
}

private struct ForecastTitle: View {
    let forecast: Forecast
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Previsione")
                .font(.m3(size, weight: 600))
                .foregroundStyle(Theme.ink)
            Text(forecast.gradesText.capitalizedFirst)
                .font(.m3(13))
                .foregroundStyle(Theme.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - La pagina

/// Quanti voti o prove si vedono prima di "Mostra tutti".
private let few = 6

/// Da dove viene la previsione della media: la card con l'intervallo e i dati usati. Per una materia i voti, con quanto
/// conta ognuno; per la media generale le materie, ognuna con la sua previsione. Per tutte e due le prove in agenda che
/// si sono contate.
struct ForecastView: View {
    @Environment(AppModel.self) private var model
    let subject: Int?
    let period: Int?

    @State private var showsAllGrades = false
    @State private var showsAllTests = false
    /// iPad largo e iPhone in orizzontale: la previsione a sinistra, i dati usati a destra.
    @State private var isSplit = false

    var body: some View {
        let report = model.forecastReport(subject: subject, period: period)
        ZStack {
            if let report {
                if isSplit {
                    SplitPage(sideWidth: 380, mainMaxWidth: 760, refresh: { await refresh() }) {
                        VStack(alignment: .leading, spacing: 24) {
                            ForecastCard(forecast: report.forecast, subject: report.subjectName)
                            ForecastNumbers(report: report)
                            explanation(report)
                        }
                    } main: {
                        VStack(alignment: .leading, spacing: 24) { used(report) }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            ForecastCard(forecast: report.forecast, subject: report.subjectName)
                            ForecastNumbers(report: report)
                            used(report)
                            explanation(report)
                        }
                        .pagePadding()
                        .padding(.bottom, 32)
                    }
                    .tracksPageScroll()
                    .refreshable { await refresh() }
                }
            } else {
                EmptyState("Nessuna previsione", icon: "timeline",
                           description: "Servono almeno \(AverageForecast.minimum) voti che fanno media in un periodo ancora aperto.")
                    .frame(maxHeight: .infinity)
            }
        }
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .themedBackground()
        .pageChrome("Previsione della media", style: .inline)
    }

    private func refresh() async {
        async let grades: Void = model.loadGrades()
        async let agenda: Void = model.loadAgenda()
        _ = await (grades, agenda)
    }

    // MARK: I dati usati

    @ViewBuilder
    private func used(_ report: ForecastReport) -> some View {
        if let basis = report.basis { grades(basis) }
        if !report.subjects.isEmpty { subjects(report.subjects) }
        tests(report)
    }

    private func grades(_ basis: ForecastBasis) -> some View {
        let shown = showsAllGrades || basis.grades.count <= few + 2 ? basis.grades : Array(basis.grades.prefix(few))
        let similar = basis.grades.contains(where: \.isSimilar)
        return ListGroup("Voti usati", footer: "La barra dice quanto conta ogni voto: i più recenti contano di più\(similar ? ", e ancora di più quelli su argomenti vicini alla prossima prova" : "").") {
            ForEach(shown) { CountedGradeRow(counted: $0) }
            if shown.count < basis.grades.count {
                ButtonRow("Mostra tutti (\(basis.grades.count))", icon: "chevronDown") {
                    withAnimation(Motion.spatial) { showsAllGrades = true }
                }
            }
        }
    }

    private func subjects(_ subjects: [ForecastReport.SubjectForecast]) -> some View {
        ListGroup("Materie", footer: "Ogni materia ha la sua previsione, e la media generale viene da tutte. Con meno di \(AverageForecast.minimum) voti una materia resta com'è adesso.") {
            ForEach(subjects) { ForecastSubjectRow(subject: $0, period: period) }
        }
    }

    @ViewBuilder
    private func tests(_ report: ForecastReport) -> some View {
        let isSubject = report.subjectName != nil
        if report.tests.isEmpty {
            ListFooter(isSubject ? "In agenda non ci sono altre prove di questa materia: BCW ne conta una sola, la prossima."
                : "In agenda non ci sono altre prove: BCW ne conta una sola per ogni materia, la prossima.")
        } else {
            let shown = showsAllTests || report.tests.count <= few + 2 ? report.tests : Array(report.tests.prefix(few))
            ListGroup("Prove contate", footer: "Ogni prova in agenda vale un voto in più.\(isSubject ? "" : " Per le materie senza prove BCW ne conta una.")") {
                ForEach(shown) { event in
                    SegmentCell { AgendaEventRow(event: event, showsDate: true).equatable() }
                }
                if shown.count < report.tests.count {
                    ButtonRow("Mostra tutte (\(report.tests.count))", icon: "chevronDown") {
                        withAnimation(Motion.spatial) { showsAllTests = true }
                    }
                }
            }
        }
    }

    private func explanation(_ report: ForecastReport) -> some View {
        ListFooter("Fa tutto BCW sul dispositivo, con un calcolo e mai con un modello. Circa 8 volte su 10 la media finisce nell'intervallo; non può sapere quanto studierai."
            + (report.forecast.similarGrades > 0 ? " Quali argomenti si somigliano lo dicono le parole in comune o, se l'hai scelto, il modello." : ""))
    }
}

/// "Se continui così…": l'intervallo su una barra, con il punto della media di adesso.
private struct ForecastCard: View {
    let forecast: Forecast
    let subject: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ForecastIcon(forecast: forecast, size: 44)
                ForecastTitle(forecast: forecast, size: 16)
                Text(forecast.range)
                    .font(.numeral(24, weight: 600))
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
            }
            ForecastBar(forecast: forecast)
            Text(text)
                .font(.m3(14))
                .foregroundStyle(Theme.onSurfaceVariant)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 20, color: Theme.surfaceContainerLow, radius: Theme.radii.xl)
    }

    private var text: String {
        let grades = forecast.newGrades == 1 ? "il prossimo voto" : "i prossimi \(forecast.newGrades) voti"
        let whose = subject.map { "di \(SubjectNames.inSentence($0))" } ?? "generale"
        let direction = switch forecast.direction {
        case 1: "Gli ultimi voti spingono la media in su."
        case -1: "Gli ultimi voti tirano la media in giù."
        default: "Gli ultimi voti sono in linea con la media."
        }
        let upcoming = subject == nil ? "alle prossime prove" : "alla prossima prova"
        let similar = switch forecast.similarGrades {
        case 0: ""
        case 1: " Conta di più il voto su un argomento vicino \(upcoming)."
        default: " Contano di più i \(forecast.similarGrades) voti su argomenti vicini \(upcoming)."
        }
        return "Se continui così, con \(grades) la media \(whose) sarà \(forecast.spokenRange). \(direction)\(similar)"
    }
}

private struct ForecastBar: View {
    let forecast: Forecast

    var body: some View {
        let start = max(1, ((min(forecast.low, forecast.current) * 2 - 0.3).rounded(.down)) / 2)
        let end = min(10, ((max(forecast.high, forecast.current) * 2 + 0.3).rounded(.up)) / 2)
        VStack(spacing: 6) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let x = { (value: Double) in min(1, max(0, (value - start) / (end - start))) * width }
                let left = x(forecast.low)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.surfaceContainerHighest)
                    Capsule()
                        .fill(Theme.gradeColor(value: forecast.expected))
                        .frame(width: max(12, x(forecast.high) - left))
                        .offset(x: left)
                    Circle()
                        .fill(Theme.ink)
                        .frame(width: 12, height: 12)
                        .background { Circle().fill(Theme.surfaceContainerLow).padding(-4) }
                        .offset(x: min(width - 16, max(4, x(forecast.current) - 6)))
                }
            }
            .frame(height: 12)
            .padding(.vertical, 4)
            HStack {
                Text(GradeFormat.short(start))
                    .font(.numeral(12, weight: 500))
                Spacer()
                Text("Adesso \(GradeFormat.average(forecast.current))")
                    .font(.m3(12, weight: 550))
                Spacer()
                Text(GradeFormat.short(end))
                    .font(.numeral(12, weight: 500))
            }
            .foregroundStyle(Theme.onSurfaceVariant)
        }
        .accessibilityHidden(true)
    }
}

/// Tre numeri in una griglia collegata: per una materia il prossimo voto atteso, la tendenza e quanto variano i voti.
private struct ForecastNumbers: View {
    let report: ForecastReport

    var body: some View {
        HStack(spacing: 2) {
            if let basis = report.basis {
                StatTile(title: "Prossimo voto atteso", value: Forecast.oneDecimal(basis.nextGrade), icon: "test",
                         tint: Theme.gradeColor(value: basis.nextGrade), shape: .cookie9Sided, fillsHeight: true,
                         corners: .leading, vertical: true, titleLines: 2)
                trend(.center)
                StatTile(title: "Quanto variano i voti", value: "±\(Forecast.oneDecimal(basis.spread))", icon: "chart",
                         tint: Theme.neutral, shape: .clover4Leaf, fillsHeight: true, corners: .trailing, vertical: true,
                         titleLines: 2)
            } else {
                StatTile(title: "Materie contate", value: "\(report.subjects.count { $0.forecast != nil })", icon: "library",
                         tint: Theme.primary, shape: .cookie9Sided, fillsHeight: true, corners: .leading, vertical: true,
                         titleLines: 2)
                StatTile(title: "Voti in più", value: "\(report.forecast.newGrades)", icon: "test", tint: Theme.tertiary,
                         shape: .clover4Leaf, fillsHeight: true, corners: .center, vertical: true, titleLines: 2)
                trend(.trailing)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func trend(_ corners: UnitPoint) -> some View {
        let trend = report.forecast.trend
        let isFlat = abs(trend) < 0.05
        return StatTile(title: "Tendenza a ogni voto",
                        value: (isFlat ? "" : trend > 0 ? "+" : "−") + Forecast.oneDecimal(abs(trend)),
                        icon: isFlat ? "timeline" : trend > 0 ? "trendingUp" : "trendingDown",
                        tint: isFlat ? Theme.neutral : trend > 0 ? Theme.good : Theme.poor,
                        shape: .sunny, fillsHeight: true, corners: corners, vertical: true, titleLines: 2)
    }
}

private struct CountedGradeRow: View {
    let counted: CountedGrade

    var body: some View {
        let grade = counted.grade
        SegmentCell {
            HStack(spacing: 14) {
                GradeBadge(grade: grade, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(grade.kind)
                        .font(.m3(15, weight: 550))
                        .foregroundStyle(Theme.ink)
                    Text(grade.date.shortDay)
                        .font(.m3(13))
                        .foregroundStyle(Theme.onSurfaceVariant)
                    if counted.isSimilar {
                        Pill(text: "Argomento vicino", color: Theme.tertiary, small: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Capsule()
                    .fill(Theme.surfaceContainerHighest)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(counted.isSimilar ? Theme.tertiary : Theme.primary)
                            .frame(width: 72 * min(1, max(0.11, counted.importance)))
                    }
                    .frame(width: 72, height: 8)
                    .accessibilityElement()
                    .accessibilityLabel("Conta il \(Int((counted.importance * 100).rounded())) per cento del voto che pesa di più")
            }
        }
    }
}

/// Una materia della media generale, con la pagina della sua previsione.
private struct ForecastSubjectRow: View {
    @Environment(\.pageRouter) private var router
    let subject: ForecastReport.SubjectForecast
    let period: Int?

    var body: some View {
        if let forecast = subject.forecast {
            Button { router?.open(.forecast(subject: subject.id, period: period)) } label: {
                row(details: "Adesso \(GradeFormat.average(forecast.current)) · \(count)") {
                    Text(forecast.range)
                        .font(.numeral(16, weight: 650))
                        .foregroundStyle(Theme.gradeColor(value: forecast.expected))
                    Icon("chevronRight", size: 20)
                        .foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .buttonStyle(.listRow)
        } else {
            row(details: "\(count), troppo pochi") {
                Text(GradeFormat.average(subject.summary.average))
                    .font(.numeral(16, weight: 600))
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
        }
    }

    private var count: String {
        let count = subject.summary.grades.count(where: \.countsTowardAverage)
        return count == 1 ? "1 voto" : "\(count) voti"
    }

    private func row(details: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                SubjectTag(name: subject.summary.name, id: subject.id)
                Text(details)
                    .font(.m3(13))
                    .foregroundStyle(Theme.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            value()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}
