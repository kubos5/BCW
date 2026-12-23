import Charts
import SwiftUI

struct GradesView: View {
    @Environment(AppModel.self) private var model
    /// Cambia quando si tocca di nuovo la scheda Voti (`GradeBookView.reselection`).
    var reselection = 0
    #if DEBUG
    /// Per gli screenshot di sviluppo: `-BCWOpenSubject YES` apre la materia con il nome più
    /// lungo (il caso peggiore per la barra della finestra).
    @State private var debugSubject: SubjectSummary?
    #endif

    var body: some View {
        PlatformNavigationStack {
            GradeBookView(book: model.gradeBook, subjects: model.subjects, allowsRefresh: true, reselection: reselection)
                .navigationDestination(for: SubjectSummary.self) { summary in
                    SubjectDetailView(subjectId: summary.subjectId, book: model.gradeBook, subjects: model.subjects)
                }
                #if DEBUG
                .navigationDestination(item: $debugSubject) { summary in
                    SubjectDetailView(subjectId: summary.subjectId, book: model.gradeBook, subjects: model.subjects)
                }
                .task(id: model.grades.count) {
                    guard UserDefaults.standard.bool(forKey: "BCWOpenSubject"), debugSubject == nil else { return }
                    debugSubject = model.gradeBook.subjects().max { $0.name.count < $1.name.count }
                }
                #endif
        }
    }
}

/// Libretto voti, con titolo e filtri nella barra.
struct GradeBookView: View {
    @Environment(AppModel.self) private var model
    let book: GradeBook
    var subjects: [Subject] = []
    var allowsRefresh = false
    /// Nuovo tocco sulla scheda Voti (richiesta dell'utente): il primo torna in cima, il successivo (già
    /// in cima) riporta alla media dell'anno se era scelto un periodo. Con Liquid Glass in cima ci porta
    /// il sistema.
    var reselection = 0

    enum Section: String, CaseIterable, Identifiable {
        case recent, subjects
        var id: String { rawValue }
        var title: String { self == .recent ? "Ultimi voti" : "Materie" }
    }

    @State private var section: Section = .recent
    @State private var period: Int?
    @State private var subjectFilter: Int?
    @State private var expanded: Set<Int> = []
    /// iPad largo con la pagina larga almeno 792 punti: media e andamento a sinistra, voti a destra.
    @State private var isSplit = false
    /// iPad largo in colonna (es. verticale con la barra di navigazione): media e andamento affiancati.
    @State private var heroBesideTrend = false
    @State private var scrollPosition = ScrollPosition(edge: .top)
    /// Lo scorrimento della colonna è in cima (solo un `Bool`: cambia di rado).
    @State private var isAtTop = true
    @Environment(\.pageGutter) private var gutter
    @Environment(\.phoneLandscape) private var phoneLandscape

    private var filteredGrades: [Grade] {
        book.grades(in: period)
            .filter { subjectFilter == nil || $0.subjectId == subjectFilter }
            .sorted { $0.date > $1.date }
    }

    private var allSubjects: [(id: Int, name: String)] {
        let pairs = Dictionary(grouping: book.grades, by: \.subjectId).compactMap { id, list in
            list.first.map { (id: id, name: $0.subjectName) }
        }
        return pairs.sorted { $0.name < $1.name }
    }

    var body: some View {
        content
            .pageChrome("Voti") {
                BarMenu(icon: period != nil || subjectFilter != nil ? "filterFill" : "filter", label: "Filtri") {
                    MenuPicker(title: "Periodo", selection: $period,
                               options: [(Int?.none, "Tutto l'anno", nil)] + book.activePeriods.map { (Optional($0.position), $0.name, nil) })
                    MenuPicker(title: "Materia", selection: $subjectFilter,
                               options: [(Int?.none, "Tutte le materie", nil)] + allSubjects.map { (Optional($0.id), $0.name, nil) })
                    if period != nil || subjectFilter != nil {
                        MenuDivider()
                        MenuItem("Rimuovi filtri", icon: "xCircle", role: .destructive) {
                            period = nil
                            subjectFilter = nil
                        }
                    }
                }
            }
    }

    @ViewBuilder
    private var banner: some View {
        if allowsRefresh, let error = model.lastError {
            StatusBanner(message: error, icon: model.isOffline ? "wifiOff" : "alertTriangle")
        }
    }

    private var emptyBook: some View {
        EmptyState("Nessun voto", icon: "graduationCap",
                   description: "I voti appariranno qui non appena verranno registrati.")
    }

    private var sectionTabs: some View {
        PrimaryTabs(selection: $section, tabs: Section.allCases.map { ($0, $0.title, nil) })
            // Sul telefono da bordo a bordo; nella colonna dei voti dell'iPad largo quanto la colonna.
            .padding(.horizontal, isSplit ? 0 : -gutter)
    }

    private var content: some View {
        ZStack {
            if isSplit && !book.grades.isEmpty {
                splitContent
            } else {
                columnContent
            }
        }
        // Sull'iPad largo, da 792 punti di pagina: media e andamento a sinistra, voti a destra
        // (come la versione web). Filtri, scheda e voti espansi stanno qui, sopra il ramo.
        .widthAtLeast(SplitMetrics.threshold, isOn: $isSplit)
        .themedBackground()
        .onChange(of: reselection) { reselected() }
    }

    /// Nuovo tocco sulla scheda: in cima, poi la media dell'anno. Affiancati (iPad largo) in cima ci porta
    /// la colonna dei voti (`SplitPage`) e il periodo torna subito all'anno.
    private func reselected() {
        if !isSplit && !isAtTop {
            guard !ThemeStore.shared.liquidGlass else { return }
            withAnimation(Motion.spatialSlow) { scrollPosition.scrollTo(edge: .top) }
        } else if period != nil {
            Haptics.selection()
            withAnimation(Motion.spatial) { period = nil }
        }
    }

    /// Con il filtro su una materia la previsione è la sua, come l'andamento; negli anni passati non c'è.
    private var trendCard: some View {
        let forecast: Forecast? = if !allowsRefresh {
            nil
        } else if let subjectFilter {
            model.forecast(subject: subjectFilter, period: period)
        } else {
            model.overallForecast(period: period)
        }
        return TrendCard(book: book, period: period, subjectId: subjectFilter, forecast: forecast)
    }

    /// Telefono (e iPad stretto o in colonna): tutto in una colonna.
    private var columnContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                banner

                if book.grades.isEmpty {
                    emptyBook
                } else {
                    if heroBesideTrend {
                        // iPad in colonna: c'è spazio per media e andamento uno accanto all'altro.
                        HStack(alignment: .center, spacing: 20) {
                            AverageHero(book: book, selectedPeriod: $period, size: 168)
                                .frame(maxWidth: .infinity)
                            trendCard
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        AverageHero(book: book, selectedPeriod: $period)
                        trendCard
                    }
                    GradeSimulator(book: book, period: period, suggestedSubject: subjectFilter, collapsible: true)
                    lists
                }
            }
            .pagePadding()
            .padding(.bottom, 32)
            .modifier(FilterAnimations(period: period, subject: subjectFilter, section: section))
            .widthAtLeast(640, isOn: $heroBesideTrend)
        }
        .tracksPageScroll()
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top <= 1
        } action: { _, atTop in
            isAtTop = atTop
        }
        .refreshable {
            if allowsRefresh { await model.loadGrades() }
        }
    }

    /// iPad largo: la media e l'andamento in una colonna laterale, la scheda con i voti a destra.
    private var splitContent: some View {
        SplitPage(sideWidth: 380, mainMaxWidth: 760, refresh: allowsRefresh ? { await model.loadGrades() } : nil) {
            VStack(alignment: .leading, spacing: 24) {
                AverageHero(book: book, selectedPeriod: $period, size: phoneLandscape ? 136 : 168)
                trendCard
                GradeSimulator(book: book, period: period, suggestedSubject: subjectFilter, collapsible: true)
            }
        } main: {
            VStack(alignment: .leading, spacing: 20) {
                banner
                lists
            }
        }
        .modifier(FilterAnimations(period: period, subject: subjectFilter, section: section))
    }

    /// Schede (ultimi voti e materie), filtro ed elenco.
    private var lists: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTabs
            filters
            // Asse condiviso orizzontale tra le schede: gli ultimi voti stanno a sinistra,
            // le materie a destra.
            Group {
                switch section {
                case .recent: recentList
                case .subjects: subjectList
                }
            }
            .id(section)
            .transition(.sharedAxisX(forward: section == .subjects))
        }
    }

    /// Filtro per materia (il periodo si sceglie con il gruppo di pulsanti della media).
    @ViewBuilder
    private var filters: some View {
        let allSubjects = allSubjects
        ChipRow {
            AppMenu(alignment: .leading) {
                MenuItem("Tutte le materie", checked: subjectFilter == nil) { subjectFilter = nil }
                ForEach(allSubjects, id: \.id) { s in
                    MenuItem(s.name, checked: subjectFilter == s.id) { subjectFilter = s.id }
                }
            } label: {
                HStack(spacing: 8) {
                    Icon(subjectFilter == nil ? "library" : "check", size: 18)
                    Text(allSubjects.first { $0.id == subjectFilter }?.name ?? "Tutte le materie")
                        .lineLimit(1)
                    Icon("chevronDown", size: 18)
                }
                .font(.m3(14, weight: 550))
                .padding(.leading, 8)
                .padding(.trailing, 8)
                .frame(height: 32)
            }
            .buttonStyle(ChipStyle(selected: subjectFilter != nil))
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
            if subjectFilter != nil {
                FilterChip(title: "Rimuovi filtro", icon: "x", isSelected: false) { subjectFilter = nil }
            }
        }
    }

    /// Ultimi voti divisi per mese, ognuno in una lista segmentata.
    @ViewBuilder
    private var recentList: some View {
        let filteredGrades = filteredGrades
        if filteredGrades.isEmpty {
            EmptyState("Nessun voto", icon: "filter", description: "Nessun voto corrisponde ai filtri selezionati.")
        } else {
            let months = Dictionary(grouping: filteredGrades) { $0.date.startOfMonth }
                .sorted { $0.key > $1.key }
            VStack(alignment: .leading, spacing: 20) {
                ForEach(months, id: \.key) { month, grades in
                    ListGroup(month.monthYear) {
                        ForEach(grades) { grade in
                            GradeCard(grade: grade, book: book, isExpanded: expanded.contains(grade.id)) {
                                withAnimation(Motion.spatial) {
                                    if expanded.contains(grade.id) { expanded.remove(grade.id) } else { expanded.insert(grade.id) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var subjectList: some View {
        ListGroup {
            ForEach(book.subjects(in: period).filter { subjectFilter == nil || $0.subjectId == subjectFilter }) { summary in
                NavigationLink(value: summary) {
                    SubjectRow(summary: summary, target: model.preferences.targetAverage)
                }
                .buttonStyle(.listRow)
            }
        }
    }
}

/// Molle dei cambi di periodo, materia e scheda.
private struct FilterAnimations: ViewModifier {
    let period: Int?
    let subject: Int?
    let section: GradeBookView.Section

    func body(content: Content) -> some View {
        content
            .animation(Motion.spatial, value: period)
            .animation(Motion.spatial, value: subject)
            .animation(Motion.spatial, value: section)
    }
}

// MARK: - Media generale

/// La media in primo piano: un grande indicatore circolare ondulato al centro, sotto il periodo
/// e lo stato delle insufficienze; poi i periodi in un gruppo di pulsanti collegati, ognuno con
/// la sua media (quello scelto cambia la media mostrata e i voti sotto).
private struct AverageHero: View {
    let book: GradeBook
    @Binding var selectedPeriod: Int?
    /// Diametro dell'anello (più piccolo nella colonna laterale dell'iPad).
    var size: CGFloat = 188

    var body: some View {
        let insufficient = book.subjects(in: selectedPeriod).filter { ($0.average ?? 10) < 6 }.count
        let count = book.grades(in: selectedPeriod).filter(\.countsTowardAverage).count
        VStack(spacing: 20) {
            VStack(spacing: 14) {
                AverageRing(value: book.average(period: selectedPeriod), size: size, lineWidth: size >= 180 ? 14 : 13)
                VStack(spacing: 4) {
                    Text(selectedPeriod.flatMap { p in book.activePeriods.first { $0.position == p }?.name }
                         .map { "Media del \($0.lowercased())" } ?? "Media generale")
                        .font(.m3(22, weight: 500, rounded: true))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.opacity)
                    Text(count == 1 ? "1 voto che fa media" : "\(count) voti che fanno media")
                        .font(.m3(14))
                        .foregroundStyle(Theme.secondaryInk)
                }
                StatusChip(text: insufficient == 0 ? "Nessuna insufficienza"
                           : (insufficient == 1 ? "1 insufficienza" : "\(insufficient) insufficienze"),
                           icon: insufficient == 0 ? "checkSealFill" : "alertTriangleFill",
                           container: insufficient == 0 ? Theme.goodContainer : Theme.poorContainer,
                           foreground: insufficient == 0 ? Theme.onGoodContainer : Theme.onPoorContainer)
            }
            .frame(maxWidth: .infinity)

            if !book.activePeriods.isEmpty {
                ConnectedButtonGroup(selection: $selectedPeriod,
                                     values: [nil] + book.activePeriods.map { Optional($0.position) },
                                     height: 64) { period, selected in
                    VStack(spacing: 1) {
                        Text(period.flatMap { p in book.activePeriods.first { $0.position == p }?.name } ?? "Anno")
                            .font(.m3(12, weight: 600))
                            .opacity(selected ? 1 : 0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(GradeFormat.average(book.average(period: period)))
                            .font(.numeral(19, weight: 700))
                    }
                    .padding(.horizontal, 6)
                }
            }
        }
        .padding(.top, 4)
    }
}

/// Riga di stato con icona (es. "Nessuna insufficienza").
struct StatusLine: View {
    let text: String
    let icon: String
    var color: Color = Theme.primary

    var body: some View {
        HStack(spacing: 6) {
            Icon(icon, size: 20)
            Text(text)
                .font(.m3(14, weight: 600))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
    }
}

// MARK: - Andamento

/// Andamento della media in stile Material 3 Expressive: linea spessa e arrotondata sul colore
/// primario con l'area tonale sotto, la fascia dell'insufficienza nel contenitore rosso e l'ultimo
/// valore segnato da un punto grande. Toccando o trascinando sul grafico si legge la media di quel
/// giorno (in grande sopra il grafico).
///
/// Trascinando, il punto scelto sta in `TrendSelection`, letto solo dall'intestazione e dal segno
/// sopra il grafico (`TrendMarker`): il grafico (`TrendChart`, `Equatable`) non si ricostruisce e
/// non si anima a ogni movimento del dito. Prima la scelta era uno `@State` della card con
/// `.animation` sul `Chart`: ogni punto nuovo ricostruiva tutti i segni e faceva partire una molla
/// su tutto il grafico, e le molle sovrapposte si accumulavano finché non si fermavano
/// (scatti sempre più forti trascinando, segnalati dall'utente, 4.1).
///
/// Dopo l'ultimo voto il grafico continua con la previsione (4.2): toccandola la si legge, e sotto si apre la
/// pagina con i dettagli.
private struct TrendCard: View {
    @Environment(\.pageRouter) private var router
    let book: GradeBook
    let period: Int?
    let subjectId: Int?
    let forecast: Forecast?
    @State private var selection = TrendSelection()

    var body: some View {
        let points = book.runningAverage(for: subjectId, period: period).map { TrendPoint(date: $0.date, value: $0.value) }
        if points.count >= 2, let last = points.last, let first = points.first {
            let span = ForecastSpan(forecast, first: first.date, last: last.date, now: last.value)
            VStack(alignment: .leading, spacing: 14) {
                TrendHeader(points: points, delta: last.value - first.value, forecast: span?.forecast, selection: selection)
                TrendChart(points: points, span: span, selection: selection)
                    .equatable()
                    .frame(height: 160)
                if let span {
                    ForecastLink(forecast: span.forecast) { router?.open(.forecast(subject: subjectId, period: period)) }
                }
            }
            .card(padding: 20, color: Theme.surfaceContainerLow, radius: Theme.radii.xl)
            // Altri voti (periodo, materia): la scelta vecchia non vale più.
            .onChange(of: points) { selection.clear() }
        }
    }
}

/// Un punto dell'andamento: la media dopo i voti di quel giorno.
private nonisolated struct TrendPoint: Equatable {
    let date: Date
    let value: Double
}

/// Punto scelto trascinando sul grafico. Cambia (e avvisa chi lo legge) solo quando il dito passa a
/// un altro punto, non a ogni movimento; il feedback aptico usa sempre lo stesso generatore.
@Observable
private final class TrendSelection {
    private(set) var index: Int?
    /// Data sotto il dito, come la scrive il grafico: non osservata.
    @ObservationIgnored private(set) var rawDate: Date?
    /// Creato al primo cambio di punto: `@State` crea una scelta nuova a ogni ricostruzione della card.
    @ObservationIgnored private lazy var haptics = UISelectionFeedbackGenerator()

    func select(_ date: Date?, in points: [TrendPoint]) {
        rawDate = date
        guard let date, !points.isEmpty else {
            if index != nil { index = nil }
            return
        }
        let nearest = Self.nearest(to: date, in: points)
        guard nearest != index else { return }
        haptics.selectionChanged()
        index = nearest
        haptics.prepare()
    }

    func clear() {
        rawDate = nil
        if index != nil { index = nil }
    }

    /// Indice del punto più vicino (i punti sono in ordine di data): ricerca binaria.
    private static func nearest(to date: Date, in points: [TrendPoint]) -> Int {
        var low = 0
        var high = points.count - 1
        while low < high {
            let mid = (low + high) / 2
            if points[mid].date < date { low = mid + 1 } else { high = mid }
        }
        if low > 0, abs(points[low - 1].date.timeIntervalSince(date)) <= abs(points[low].date.timeIntervalSince(date)) {
            return low - 1
        }
        return low
    }
}

/// Media del punto scelto (o dell'ultimo voto) e variazione nel periodo.
private struct TrendHeader: View {
    let points: [TrendPoint]
    let delta: Double
    let forecast: Forecast?
    let selection: TrendSelection

    var body: some View {
        // L'indice dopo l'ultimo voto è la previsione.
        let future = selection.index == points.count ? forecast : nil
        let index = selection.index.flatMap { $0 < points.count ? $0 : nil }
        let shown = points[index ?? points.count - 1]
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Andamento della media")
                    .font(.m3(14, weight: 600))
                    .foregroundStyle(Theme.onSurfaceVariant)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(future?.range ?? GradeFormat.average(shown.value))
                        .font(.numeral(34, weight: 650))
                        .foregroundStyle(Theme.ink)
                        .fixedSize()
                    Group {
                        if let future {
                            ViewThatFits(in: .horizontal) {
                                Text(future.gradesText)
                                Text("previsione")
                                Color.clear.frame(width: 0, height: 0)
                            }
                        } else {
                            TrendDayLabel(date: index == nil ? nil : shown.date)
                        }
                    }
                        .font(.m3(13))
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            StatusChip(text: (delta >= 0 ? "+" : "−") + GradeFormat.average(abs(delta)),
                       icon: delta >= 0 ? "trendingUp" : "trendingDown",
                       container: delta >= 0 ? Theme.goodContainer : Theme.poorContainer,
                       foreground: delta >= 0 ? Theme.onGoodContainer : Theme.onPoorContainer)
        }
    }
}

/// Il giorno del punto scelto accanto alla media, sempre su una riga (4.1.2, come Android): se il giorno
/// per intero non entra se ne usa una forma più corta ("Lunedì 5 ottobre", "Lun 5 ottobre", "Lun 5 ott",
/// "5 ott"), così trascinando il grafico su schermi stretti o con il testo grande l'intestazione non va a
/// capo e il grafico non scende. Se non entra nemmeno l'ultima, si tronca.
private struct TrendDayLabel: View {
    let date: Date?

    var body: some View {
        if let date {
            ViewThatFits(in: .horizontal) {
                Text(date.longDay)
                Text("\(date.weekdayShort) \(date.it("dMMMM"))")
                Text("\(date.weekdayShort) \(date.shortDay)")
                Text(date.shortDay)
            }
        } else {
            Text("ultimo voto")
        }
    }
}

/// Il grafico senza la scelta: si ricostruisce solo se cambiano i punti.
private struct TrendChart: View, Equatable {
    let points: [TrendPoint]
    let span: ForecastSpan?
    let selection: TrendSelection

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.points == rhs.points && lhs.span == rhs.span }

    var body: some View {
        // Per ultima la previsione: si sceglie come un voto.
        let targets = points + (span.map { [TrendPoint(date: $0.end, value: $0.forecast.expected)] } ?? [])
        Chart {
            // Fascia dell'insufficienza.
            RectangleMark(yStart: .value("Base", 3), yEnd: .value("Sufficienza", 6))
                .foregroundStyle(Theme.poorContainer.opacity(0.15))
            ForEach(points.indices, id: \.self) { i in
                AreaMark(x: .value("Data", points[i].date), yStart: .value("Base", 3),
                         yEnd: .value("Media", points[i].value))
                    .foregroundStyle(Theme.primary.opacity(0.1))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Data", points[i].date), y: .value("Media", points[i].value))
                    .foregroundStyle(Theme.primary)
                    .lineStyle(StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
        }
        .chartYScale(domain: 3...10)
        .chartXSelection(value: Binding(get: { selection.rawDate },
                                        set: { selection.select($0, in: targets) }))
        .chartYAxis {
            AxisMarks(position: .trailing, values: [4, 6, 8, 10]) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(Theme.outlineVariant)
                AxisValueLabel().font(.m3(11, weight: 500)).foregroundStyle(Theme.onSurfaceVariant)
            }
        }
        .forecastAxis(span)
        .chartOverlay { proxy in
            if let span { ForecastFan(proxy: proxy, span: span, color: Theme.primary) }
            TrendMarker(proxy: proxy, targets: targets, rest: points.count - 1, selection: selection)
        }
    }
}

/// Linea tratteggiata e punto grande sopra il grafico, al punto scelto (o all'ultimo). Solo questa
/// vista cambia trascinando: la molla sposta due forme piccole, non ridisegna il grafico.
private struct TrendMarker: View {
    let proxy: ChartProxy
    let targets: [TrendPoint]
    /// Il punto senza nessuna scelta: l'ultimo voto, non la previsione.
    let rest: Int
    let selection: TrendSelection

    var body: some View {
        let index = selection.index.flatMap { $0 < targets.count ? $0 : nil }
        let point = targets[index ?? rest]
        GeometryReader { geometry in
            if let plotFrame = proxy.plotFrame,
               let x = proxy.position(forX: point.date),
               let y = proxy.position(forY: point.value) {
                let plot = geometry[plotFrame]
                ZStack {
                    // Sulla previsione no: attraverserebbe i suoi numeri.
                    if let index, index <= rest {
                        VerticalRule()
                            .stroke(Theme.outline, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 4]))
                            .frame(width: 2, height: plot.height)
                            .position(x: plot.minX + x, y: plot.midY)
                            .transition(.opacity)
                    }
                    Circle()
                        .fill(Theme.primary)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Theme.surfaceContainerLow, lineWidth: 3))
                        .position(x: plot.minX + x, y: plot.minY + y)
                }
            }
        }
        .animation(Motion.spatialFast, value: index)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Linea verticale al centro del suo riquadro.
private struct VerticalRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

// MARK: - Righe

struct GradeCard: View {
    let grade: Grade
    let book: GradeBook
    let isExpanded: Bool
    let onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 14) {
                    GradeBadge(grade: grade, size: 50)
                    VStack(alignment: .leading, spacing: 2) {
                        SubjectTag(name: grade.subjectName, id: grade.subjectId)
                        Text("\(grade.kind) · \(grade.date.shortDay)")
                            .font(.m3(14))
                            .foregroundStyle(Theme.secondaryInk)
                        if let notes = grade.notes, !isExpanded {
                            Text(notes)
                                .font(.m3(13))
                                .foregroundStyle(Theme.secondaryInk)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    Chevron(collapsed: !isExpanded, rotateUp: true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(HeaderButtonStyle())
            .accessibilityHint(isExpanded ? "Nasconde i dettagli" : "Mostra i dettagli")

            CollapsibleContent(isExpanded: isExpanded, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    if let notes = grade.notes {
                        Text(notes)
                            .font(.m3(14))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceContainerHighest, in: .rect(cornerRadius: Theme.radii.l, style: .continuous))
                    }
                    DetailRow(label: "Data", value: grade.date.longDay)
                    DetailRow(label: "Tipo", value: grade.kind)
                    if !grade.periodName.isEmpty { DetailRow(label: "Periodo", value: grade.periodName) }
                    if let teacher = grade.teacherName { DetailRow(label: "Docente", value: teacher) }
                    if let weight = grade.weight, weight != 1, weight > 0 {
                        DetailRow(label: "Peso", value: GradeFormat.short(weight * 100) + "%")
                    }
                    if let value = grade.value { DetailRow(label: "Valore", value: GradeFormat.average(value)) }
                    if !grade.countsTowardAverage {
                        StatusLine(text: grade.canceled ? "Voto annullato" : "Non fa media", icon: "info", color: Theme.neutral)
                    } else if let impact {
                        HStack {
                            Text("Effetto sulla media di materia")
                                .foregroundStyle(Theme.secondaryInk)
                            Spacer()
                            HStack(spacing: 2) {
                                Icon(impact >= 0 ? "arrowUp" : "arrowDown", size: 18)
                                Text(GradeFormat.average(abs(impact)))
                                    .font(.numeral(15, weight: 700))
                            }
                            .foregroundStyle(impact >= 0 ? Theme.good : Theme.poor)
                        }
                        .font(.m3(14))
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Di quanto questo voto ha spostato la media della materia.
    private var impact: Double? {
        let sameSubject = book.grades.filter { $0.subjectId == grade.subjectId && $0.periodPosition == grade.periodPosition }
        let before = sameSubject.filter { $0.date < grade.date || ($0.date == grade.date && $0.id < grade.id) }
        guard let avgBefore = GradeBook.average(of: before, weighted: book.weighted),
              let avgAfter = GradeBook.average(of: before + [grade], weighted: book.weighted) else { return nil }
        return avgAfter - avgBefore
    }
}

struct SubjectRow: View {
    let summary: SubjectSummary
    let target: Double

    var body: some View {
        HStack(spacing: 14) {
            AverageRing(value: summary.average, size: 52, lineWidth: 5)
            VStack(alignment: .leading, spacing: 6) {
                Text(summary.name)
                    .font(.m3(16, weight: 600))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                FlowLayout(spacing: 4) {
                    ForEach(summary.grades.prefix(6)) { g in
                        Text(g.displayValue)
                            .font(.m3(12, weight: 700))
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(Theme.gradeColor(g))
                            .padding(.horizontal, 6)
                            .frame(minWidth: 30, minHeight: 24)
                            .background(Theme.gradeColor(g).opacity(0.15), in: .rect(cornerRadius: Theme.radii.s, style: .continuous))
                    }
                }
            }
            Spacer(minLength: 4)
            Icon("chevronRight", size: 22)
                .foregroundStyle(Theme.secondaryInk)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(.rect)
    }
}
