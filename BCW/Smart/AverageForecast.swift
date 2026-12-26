import Foundation

/// Dove arriverà una media: un intervallo, non un numero solo, perché i voti che mancano non si conoscono.
nonisolated struct Forecast: Hashable {
    let low: Double
    let high: Double
    let expected: Double
    let current: Double
    /// Quanti voti in più si sono contati.
    let newGrades: Int
    /// Di quanto cambia in media un voto rispetto a quello prima: positivo = i voti stanno salendo.
    let trend: Double
    /// I voti su argomenti vicini alla prossima prova, che contano di più.
    var similarGrades = 0

    /// 1 = sale, -1 = scende, 0 = resta com'è.
    var direction: Int { abs(expected - current) < 0.08 ? 0 : expected > current ? 1 : -1 }
}

/// Un voto contato nella previsione.
struct CountedGrade: Hashable, Identifiable {
    let grade: Grade
    /// Quanto pesa sul prossimo voto atteso rispetto a quello che pesa di più.
    let importance: Double
    /// Su un argomento vicino alla prossima prova.
    let isSimilar: Bool
    var id: Int { grade.id }
}

/// Da dove viene la previsione di una materia: i voti contati (dal più recente), il prossimo voto atteso e di quanto variano i voti.
struct ForecastBasis: Hashable {
    let grades: [CountedGrade]
    let nextGrade: Double
    let spread: Double
}

/// La previsione della media, calcolata da BCW con la statistica e mai da un modello: il voto atteso viene dai
/// voti recenti (che contano di più) e dalla tendenza, frenata quando i voti sono pochi; l'ampiezza
/// dell'intervallo da quanto i voti sono stati diversi tra loro. Circa 8 volte su 10 la media finisce lì dentro.
enum AverageForecast {
    /// Con meno voti la previsione non direbbe niente.
    static let minimum = 3
    private static let halfLife = 6.0
    /// Prima di conoscere i voti di qualcuno, due prove della stessa materia differiscono di circa un voto.
    private static let priorDeviation = 1.0
    private static let priorWeight = 3.0
    private static let width = 1.28
    /// Una materia può cambiare passo (argomento nuovo, docente nuovo): l'incertezza cresce con i voti che mancano.
    private static let paceDeviation = 0.06
    /// Quanto conta di più un voto su un argomento vicino a quello della prossima prova.
    private static let similarWeight = 2.5

    private struct NextGrade {
        let mean: Double
        let trend: Double
        /// Quanto varia un voto.
        let deviation: Double
        /// Quanto è incerta la media stimata.
        let meanDeviation: Double
    }

    /// I voti recenti contano di più, e quelli su argomenti vicini ancora di più.
    private static func weights(_ count: Int, _ similar: Set<Int>) -> [Double] {
        (0..<count).map { pow(0.5, Double(count - 1 - $0) / halfLife) * (similar.contains($0) ? similarWeight : 1) }
    }

    private static func counted(_ grades: [Grade]) -> [Grade] {
        grades.filter(\.countsTowardAverage).sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    /// I voti simili alla prossima prova; se lo sono tutti, nessuno conta di più.
    private static func near(_ grades: [Grade], _ similar: Set<Int>) -> Set<Int> {
        let near = Set(grades.indices.filter { similar.contains(grades[$0].id) })
        return near.count < grades.count ? near : []
    }

    private static func clamped(_ value: Double) -> Double { min(max(value, 1), 10) }

    /// Su quali voti si basa `subject`, con gli stessi pesi.
    static func basis(_ grades: [Grade], similar: Set<Int> = []) -> ForecastBasis? {
        let valid = counted(grades)
        guard valid.count >= minimum else { return nil }
        let near = near(valid, similar)
        let next = next(valid.compactMap(\.value), near)
        let weights = weights(valid.count, near)
        let top = weights.max() ?? 1
        return ForecastBasis(
            grades: valid.indices.reversed().map { CountedGrade(grade: valid[$0], importance: weights[$0] / top, isSimilar: near.contains($0)) },
            nextGrade: clamped(next.mean + next.trend * 0.5), spread: next.deviation
        )
    }

    private static func next(_ values: [Double], _ similar: Set<Int> = []) -> NextGrade {
        let weights = weights(values.count, similar)
        let total = weights.reduce(0, +)
        func sum(_ term: (Int) -> Double) -> Double { values.indices.reduce(0) { $0 + term($1) } }
        let mean = sum { values[$0] * weights[$0] } / total
        let center = sum { Double($0) * weights[$0] } / total
        let spread = sum { weights[$0] * pow(Double($0) - center, 2) }
        let raw = spread > 0 ? sum { weights[$0] * (Double($0) - center) * (values[$0] - mean) } / spread : 0
        // Con pochi voti una "tendenza" è quasi sempre un caso: si crede solo a una parte, che cresce con i voti.
        let count = Double(values.count)
        let trend = min(max(raw * (count / (count + 12)), -0.25), 0.25)
        let residuals = sum { weights[$0] * pow(values[$0] - mean - trend * (Double($0) - center), 2) }
        let effective = total * total / sum { weights[$0] * weights[$0] }
        let variance = (residuals * effective / (effective - 1) + priorWeight * pow(priorDeviation, 2)) / (total + priorWeight)
        return NextGrade(mean: clamped(mean + trend * (count - 1 - center) * 0.5), trend: trend,
                         deviation: variance.squareRoot(), meanDeviation: (variance / effective).squareRoot())
    }

    /// La media di una materia dopo altri `count` voti. `similar` = i voti su argomenti vicini alla prossima prova.
    static func subject(_ grades: [Grade], count: Int, weighted: Bool, similar: Set<Int> = []) -> Forecast? {
        subjectWithVariance(grades, count: count, weighted: weighted, similar: similar)?.forecast
    }

    private static func subjectWithVariance(_ grades: [Grade], count: Int, weighted: Bool, similar: Set<Int>) -> (forecast: Forecast, variance: Double)? {
        let valid = counted(grades)
        guard valid.count >= minimum, count >= 1, let current = GradeBook.average(of: valid, weighted: weighted) else { return nil }
        let values = valid.compactMap(\.value)
        let next = next(values)
        let near = near(valid, similar)
        // Solo il primo voto che arriva è su quell'argomento: gli altri si stimano come sempre.
        let first = near.isEmpty ? next : self.next(values, near)
        let weights = valid.reduce(0.0) { $0 + (weighted && ($1.weight ?? 1) > 0 ? $1.weight ?? 1 : 1) }
        let new = Double(count)
        let extra = weighted ? weights / Double(valid.count) : 1
        let future = (1...count).map { clamped(($0 == 1 ? first : next).mean + next.trend * Double($0) * 0.5) }
        let share = extra * new / (weights + extra * new)
        let expected = current * (1 - share) + future.reduce(0, +) / new * share
        // Il caso di ogni voto si compensa con gli altri, l'errore sulla stima no.
        let variance = pow(share, 2) * (pow(next.deviation, 2) / new + pow(next.meanDeviation, 2) + pow(paceDeviation * (1 + new), 2))
        let half = max(width * variance.squareRoot(), 0.05)
        return (Forecast(low: clamped(expected - half), high: clamped(expected + half), expected: expected, current: current,
                         newGrades: count, trend: next.trend, similarGrades: near.count), variance)
    }

    /// La media generale, con il modo di calcolo scelto. `upcoming` dice quanti voti aspettarsi per ogni materia;
    /// le materie con pochi voti restano come sono.
    static func overall(_ book: GradeBook, period: Int?, upcoming: [Int: Int], similar: Set<Int> = []) -> Forecast? {
        guard let current = book.average(period: period) else { return nil }
        var expected = 0.0
        var variance = 0.0
        var trend = 0.0
        var added = 0
        var similarUsed = 0
        var total = 0.0
        for subject in book.subjects(in: period) {
            guard let average = subject.average else { continue }
            let count = upcoming[subject.subjectId] ?? 0
            let result = subjectWithVariance(subject.grades, count: count, weighted: book.weighted, similar: similar)
            let own = subject.grades.filter(\.countsTowardAverage).count
            // Nella media di tutti i voti una materia pesa quanto i voti che ha.
            let weight = book.mode == .subjectAverages ? 1 : Double(own + (result == nil ? 0 : count))
            expected += (result?.forecast.expected ?? average) * weight
            variance += (result?.variance ?? 0) * weight * weight
            total += weight
            if let forecast = result?.forecast {
                added += count
                similarUsed += forecast.similarGrades
                trend += forecast.trend * Double(count)
            }
        }
        guard added > 0, total > 0 else { return nil }
        expected /= total
        let half = max(width * variance.squareRoot() / total, 0.05)
        return Forecast(low: clamped(expected - half), high: clamped(expected + half), expected: expected, current: current,
                        newGrades: added, trend: trend / Double(added), similarGrades: similarUsed)
    }

    /// Quanti voti aspettarsi in una materia: le prove già in agenda, ma almeno uno.
    static func expectedGrades(testsInAgenda: Int) -> Int { min(max(testsInAgenda, 1), 5) }
}
