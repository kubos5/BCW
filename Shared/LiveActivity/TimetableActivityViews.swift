import SwiftUI
import WidgetKit

// MARK: - Colori e testi

/// Colori dell'attività: i ruoli del tema di BCW per la schermata di blocco (chiara o scura, come
/// il sistema) o per la Dynamic Island (sempre quelli scuri: il fondo è nero).
struct ActivityPalette {
    let roles: TimetableActivityTheme.Roles
    let isDark: Bool

    init(theme: TimetableActivityTheme, dark: Bool) {
        roles = dark ? theme.dark : theme.light
        isDark = dark
    }

    /// Fondo della scheda nella schermata di blocco (contenitore della superficie).
    var background: Color { Color(rgb: roles.container) }
    var ink: Color { Color(rgb: roles.onSurface) }
    var secondary: Color { Color(rgb: roles.onSurfaceVariant) }
    var primary: Color { Color(rgb: roles.primary) }
    /// Pillola della lezione successiva.
    var pill: Color { Color(rgb: roles.containerHigh) }
    /// Testo e icone sopra un colore pieno (materia o primario): la superficie.
    var onTint: Color { Color(rgb: roles.surface) }

    func tint(_ tint: WidgetSnapshot.Tint) -> Color { Color(rgb: isDark ? tint.dark : tint.light) }

    /// Colore in evidenza di una fase: la materia della lezione, il primario nelle pause e alla fine.
    func accent(_ phase: TimetableActivityPhase) -> Color {
        switch phase.kind {
        case .before, .lesson: phase.lesson.map { tint($0.tint) } ?? primary
        case .pause, .finished: primary
        }
    }

    func font(_ size: CGFloat, weight: CGFloat = 400) -> Font {
        WidgetFonts.activity(size: size, weight: weight)
    }

    func numeral(_ size: CGFloat, weight: CGFloat = 600) -> Font {
        font(size, weight: weight).monospacedDigit()
    }

    /// Per il conto alla rovescia: il carattere di sistema arrotondato (`WidgetFonts.timer`).
    func timer(_ size: CGFloat, weight: CGFloat = 650) -> Font {
        WidgetFonts.timer(size: size, weight: weight)
    }
}

/// Testi di una fase, comuni alla schermata di blocco e alla Dynamic Island espansa.
struct ActivityPhaseText {
    let phase: TimetableActivityPhase
    let lessonCount: Int

    private func time(_ date: Date) -> String { WidgetDates.time(date) }

    /// Etichetta in maiuscoletto sopra il titolo.
    var eyebrow: String {
        switch phase.kind {
        case .before: "Prima lezione"
        case .lesson:
            if phase.next == nil, lessonCount > 1 { "Ultima lezione" }
            else if lessonCount > 1 { "Adesso · \(phase.position) di \(lessonCount)" }
            else { "Adesso" }
        case .pause: "Adesso"
        case .finished: "Oggi"
        }
    }

    /// Etichetta corta per la Dynamic Island espansa: accanto alla fotocamera entrano circa 90
    /// punti ("PRIMA LEZIONE" veniva tagliata, verificato), la posizione va a destra (`ordinal`).
    var shortEyebrow: String {
        switch phase.kind {
        case .before: "Prima ora"
        case .lesson: phase.next == nil && lessonCount > 1 ? "Ultima ora" : "Adesso"
        case .pause: "Adesso"
        case .finished: "Oggi"
        }
    }

    /// "2 di 5" durante una lezione (non l'ultima), se le lezioni sono più di una.
    var ordinal: String? {
        guard phase.kind == .lesson, phase.next != nil, lessonCount > 1 else { return nil }
        return "\(phase.position) di \(lessonCount)"
    }

    var title: String {
        switch phase.kind {
        case .before, .lesson: phase.lesson?.title ?? ""
        case .pause: phase.title ?? "Pausa"
        case .finished: "Lezioni finite"
        }
    }

    /// Aula e docente, o gli orari.
    var detail: String {
        switch phase.kind {
        case .before:
            guard let lesson = phase.lesson else { return "" }
            return (["Alle \(time(lesson.start))"] + [Self.place(lesson)].filter { !$0.isEmpty }).joined(separator: " · ")
        case .lesson:
            guard let lesson = phase.lesson else { return "" }
            let parts = [lesson.room, lesson.teacher].filter { !$0.isEmpty }
            return parts.isEmpty ? "\(time(lesson.start))–\(time(lesson.end))" : parts.joined(separator: " · ")
        case .pause: return "Fino alle \(time(phase.end))"
        case .finished: return "L'ultima è finita alle \(time(phase.start))"
        }
    }

    /// Accanto al conto alla rovescia: "tra" (all'inizio) o "ancora" (alla fine).
    var timerLabel: String? {
        switch phase.kind {
        case .before: "tra"
        case .lesson, .pause: "ancora"
        case .finished: nil
        }
    }

    var showsBar: Bool { phase.kind == .lesson || phase.kind == .pause }

    /// La lezione della pillola in fondo: dopo quella in evidenza, o quella che segue la pausa.
    var pillLesson: TimetableActivityLesson? {
        switch phase.kind {
        case .before, .lesson: phase.next
        case .pause: phase.lesson
        case .finished: nil
        }
    }

    /// "Poi alle 09:00 · Italiano" (nelle pause anche l'aula, dove andare): l'ora prima della
    /// materia, che se è lunga viene tagliata.
    var pill: String? {
        guard let lesson = pillLesson else { return nil }
        var text = "Poi alle \(time(lesson.start)) · \(lesson.title)"
        if phase.kind == .pause, !lesson.room.isEmpty { text += " · \(lesson.room)" }
        return text
    }

    /// Con un'ora o più alla fine della fase, al posto del conto alla rovescia l'ora d'arrivo
    /// ("alle 08:00", "fino alle 10:00"): "2:10:--" toglieva spazio all'aula e al docente.
    func longWait(now: Date = FrozenClock.now) -> (label: String, time: String)? {
        guard phase.kind != .finished, phase.countdownEnd.timeIntervalSince(now) >= 3600 else { return nil }
        return (phase.kind == .before ? "alle" : "fino alle", time(phase.countdownEnd))
    }

    /// Aula, o docente.
    static func place(_ lesson: TimetableActivityLesson) -> String {
        lesson.room.isEmpty ? lesson.teacher : lesson.room
    }

    /// Sigla della materia nella forma: una lettera, o due ("Ma", "EF").
    static func initials(_ title: String, max: Int) -> String {
        let words: [String] = title.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 2 }
        if max >= 2, words.count >= 2 {
            return words.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        }
        let letters = (words.first ?? title).filter(\.isLetter)
        guard let first = letters.first else { return "" }
        return max >= 2 ? first.uppercased() + String(letters.dropFirst().prefix(1)).lowercased() : first.uppercased()
    }
}

// MARK: - Elementi

/// La forma di M3 Expressive della fase: la sigla della materia nel suo colore (biscotto durante la
/// lezione, sole prima dell'inizio), la tazza nelle pause, la spunta alla fine.
struct ActivityPhaseShape: View {
    let phase: TimetableActivityPhase
    let palette: ActivityPalette
    let size: CGFloat
    var letters = 2

    var body: some View {
        ZStack {
            MaterialShape(shape)
                .fill(palette.accent(phase))
            switch phase.kind {
            case .before, .lesson:
                Text(ActivityPhaseText.initials(phase.lesson?.title ?? "", max: letters))
                    .font(palette.font(size * (letters >= 2 ? 0.38 : 0.5), weight: 700))
                    .foregroundStyle(palette.onTint)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(size * 0.12)
            case .pause:
                WidgetIcon("coffeeFill", size: size * 0.5)
                    .foregroundStyle(palette.onTint)
            case .finished:
                WidgetIcon("checkCircleFill", size: size * 0.56)
                    .foregroundStyle(palette.onTint)
            }
        }
        .frame(width: size, height: size)
    }

    private var shape: MaterialShapeName {
        switch phase.kind {
        case .before: .sunny
        case .lesson: .cookie12Sided
        case .pause: .cookie9Sided
        case .finished: .circle
        }
    }
}

/// Conto alla rovescia alla fine della fase, largo quanto serve.
///
/// `Text(timerInterval:)` non ha una larghezza sua: prende tutto lo spazio che gli si dà, e con
/// `fixedSize()` diventa larga NaN (su iOS 27 l'attività resta vuota). Prima la larghezza veniva da
/// un `frame(width:)` sul testo, che secondo altre segnalazioni fa smettere a iOS di disegnare
/// l'attività (rotella sopra il contenuto sbiadito). Ora la dà un segnaposto invisibile con le cifre
/// più larghe ("00:00" o "0:00:00", cifre tutte uguali con `monospacedDigit`) e il conto alla
/// rovescia sta sopra di lui (a destra, o al centro nella Dynamic Island).
/// Sotto i 10 minuti il segnaposto è "0:00": con "00:00" la compatta restava più larga del tempo.
/// Il carattere è quello di sistema arrotondato (`ActivityPalette.timer`): con Google Sans Flex
/// l'estensione andava in crash su iOS 27.0.1.
struct ActivityTimer: View {
    let start: Date
    let end: Date
    let font: Font
    let color: Color
    var alignment: Alignment = .trailing

    var body: some View {
        let now = FrozenClock.now
        // Prima dell'inizio della fase (avvio a mano molto presto) conta comunque fino alla fine.
        let interval = min(now, start)...max(now, end)
        let remaining = end.timeIntervalSince(now)
        Text(remaining >= 3600 ? "0:00:00" : remaining >= 600 ? "00:00" : "0:00")
            .font(font)
            .lineLimit(1)
            .hidden()
            .overlay(alignment: alignment) {
                Text.timer(interval)
                    .font(font)
                    .foregroundStyle(color)
                    .multilineTextAlignment(alignment == .leading ? .leading : alignment == .center ? .center : .trailing)
                    .lineLimit(1)
            }
    }
}

/// Finestra su un testo del tempo che iOS aggiorna da solo: larga quanto il testo `visible`, mostra
/// ciò che nel testo del tempo viene dopo `cut`. Le tre viste, in ordine: `cut` e `visible`
/// invisibili (danno le misure, con lo stesso carattere) e il testo del tempo.
///
/// Serve perché con il tempo che manca iOS scrive il segno meno ("-45:12", `durationOffset`) e perché
/// un testo del tempo non si può comporre a piacere: un formato scritto da noi non viene disegnato
/// (rettangolo vuoto al posto del testo, verificato), solo quelli di sistema. Il testo è allineato
/// a sinistra, quindi il segno è sempre il primo carattere e la finestra lo lascia fuori.
struct ActivityTimeWindow: Layout {
    /// Larghezza data al testo del tempo: lo spazio che prende non conta, va solo oltre la finestra.
    private static let textWidth: CGFloat = 240

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[1].sizeThatFits(.unspecified)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
        let cut = subviews[0].sizeThatFits(.unspecified).width
        subviews[2].place(at: CGPoint(x: bounds.minX - cut, y: bounds.minY),
                          proposal: ProposedViewSize(width: Self.textWidth, height: bounds.height))
    }
}

/// Il tempo nella Dynamic Island compatta, a destra della fotocamera. Qui la larghezza conta: l'isola
/// è larga quanto il contenuto, e iOS la misura solo quando ridisegna l'attività, non a ogni secondo.
///
/// iOS ridisegna quando l'app aggiorna l'attività o, una volta sola, quando scade il contenuto
/// (`staleDate`, alla fine della fase); bloccare e sbloccare lo schermo non basta, l'estensione non
/// può aggiornarla da sé e un `TimelineView` resta fermo al primo valore (tutto verificato).
///
/// Richiesta dell'utente (4.1): il tempo ha sempre il formato giusto, anche senza ridisegno ("9:59" e
/// non "09:59", "59min" e non "0h59"), ed è attaccato alla fotocamera. Quindi solo testi di sistema
/// che cambiano formato da soli, allineati a sinistra (verso la fotocamera) in uno spazio largo quanto
/// il testo più largo fino al prossimo ridisegno: se il testo si accorcia, lo spazio che avanza resta
/// sul lato esterno, mai tra il testo e la fotocamera. Quando l'app può aggiornare l'attività
/// (`timerStep`, anche in background) lo spazio sparisce e l'isola si stringe.
/// - Esteso: `Text(timerInterval:)` ("1:23:45", "59:59", "9:59"), che si ferma a zero.
/// - Compatto: "1h23", "45min" (`compactTime`). Con il contenuto scaduto (`isStale`, non arriverà altro)
///   o a meno di 130 s dalla fine (il ridisegno a fine fase può arrivare tardi) il formato esteso, che
///   si ferma a zero: nessun formato compatto di sistema lo fa (`.components` su `dateRange` non si
///   aggiorna proprio, verificato). Disegnato prima, il compatto arriva comunque a "59s" da solo.
struct ActivityIslandTimer: View {
    let phase: TimetableActivityPhase
    let font: Font
    let color: Color
    /// Formato compatto ("1h23", "45min", "15s").
    var compact = false
    var isStale = false

    private var source: TimeDataSource<Duration> { .durationOffset(to: phase.countdownEnd) }

    var body: some View {
        let remaining = phase.countdownEnd.timeIntervalSince(FrozenClock.now)
        #if DEBUG
        // Immagini dell'App Store: tempo fermo (i formati di sistema seguono l'ora vera).
        let frozen = FrozenClock.date != nil
        #else
        let frozen = false
        #endif
        // A meno di `staleFloor` dalla fine il ridisegno alla fine della fase può tardare (iOS non segna
        // scaduta un'attività prima di 120 s dall'ultimo aggiornamento): i testi compatti dopo lo zero
        // ripartirebbero a contare ("8s" tagliato, visto sul simulatore), quindi il formato che si ferma.
        if frozen || isStale || remaining < TimetableActivityPlan.staleFloor || !compact {
            ActivityTimer(start: phase.start, end: phase.countdownEnd, font: font, color: color, alignment: .leading)
        } else {
            compactTime(remaining)
        }
    }

    /// Il formato compatto. Fino a un'ora "45min", "9min", "15s": `.units` con un'unità sola passa da
    /// solo dai minuti ai secondi. Da un'ora in su "1h23" con due testi sullo stesso tempo:
    /// - le ore (`hoursStyle`, "-1h"), che sotto l'ora diventano da sole "-59min";
    /// - i minuti, presi dalla fine di un testo con ore e minuti in swahili ("saa -01 na dak 23",
    ///   `minutesStyle`). Sotto l'ora quel testo diventa "dak -59", più corto del tratto tagliato davanti
    ///   ai minuti: nella finestra non resta niente e si legge solo "59min". Se una versione di iOS
    ///   scrivesse altro (`minutesCut` lo controlla), ore e minuti con lo spazio: "1h 23min".
    @ViewBuilder private func compactTime(_ remaining: TimeInterval) -> some View {
        if remaining < 3600 {
            window(cut: Self.sign(of: remaining, Self.hoursStyle, Self.compactLocale),
                   visible: remaining >= 600 ? "00min" : remaining >= 60 ? "0min" : "00s",
                   format: Self.hoursStyle, locale: Self.compactLocale)
        } else if let cut = Self.minutesCut(remaining) {
            ZStack(alignment: .leading) {
                // Larga quanto il testo più largo fino al prossimo ridisegno: "1h23" o, sotto l'ora, "59min".
                Text(verbatim: "0h00").hidden()
                window(cut: Self.sign(of: remaining, Self.hoursStyle, Self.compactLocale), visible: "00min",
                       format: Self.hoursStyle, locale: Self.compactLocale)
                HStack(spacing: 0) {
                    // Dopo "1h" (cifre tutte larghe uguali).
                    Text(verbatim: "0h").hidden()
                    window(cut: cut, visible: "00", format: Self.minutesStyle, locale: Self.minutesLocale)
                }
            }
            .font(font)
            .lineLimit(1)
        } else {
            window(cut: Self.sign(of: remaining, Self.fallbackStyle, Self.compactLocale), visible: "0h 00min",
                   format: Self.fallbackStyle, locale: Self.compactLocale)
        }
    }

    /// Una finestra sul tempo che manca: ciò che nel testo viene dopo `cut` (di solito il segno meno),
    /// largo quanto `visible`. La lingua sta nell'ambiente: nell'attività `.locale()` sul formato
    /// viene ignorato.
    private func window<Style: DiscreteFormatStyle>(cut: String, visible: String, format: Style,
                                                   locale: Locale) -> some View
    where Style.FormatInput == Duration, Style.FormatOutput == String {
        ActivityTimeWindow {
            Text(verbatim: cut).hidden()
            Text(verbatim: visible).hidden()
            Text(source, format: format)
                .foregroundStyle(color)
                .multilineTextAlignment(.leading)
        }
        .font(font)
        .lineLimit(1)
        .clipped()
        .environment(\.locale, locale)
    }

    // Formati e calcoli, visibili anche all'autotest dei widget.

    /// "-1h", "-45min", "-15s" (per difetto, come il formato esteso).
    static let hoursStyle = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes, .seconds], width: .narrow,
                                                      maximumUnitCount: 1, fractionalPart: .hide(rounded: .towardZero))
    /// "saa -01 na dak 23" in swahili: i minuti in fondo, sempre di due cifre.
    static let minutesStyle = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes], width: .narrow,
                                                        maximumUnitCount: 2, valueLength: 2,
                                                        fractionalPart: .hide(rounded: .towardZero))
    /// "-1h 23min", se i minuti in swahili non vanno.
    static let fallbackStyle = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes], width: .narrow,
                                                         maximumUnitCount: 2, fractionalPart: .hide(rounded: .towardZero))

    /// In italiano le unità di `.units` sono staccate dal numero ("45 min"); in portoghese sono le
    /// stesse e attaccate ("45min", "1h", "15s").
    static let compactLocale = Locale(identifier: "pt_PT")
    static let minutesLocale = Locale(identifier: "sw")

    /// Ciò che viene prima del numero (il segno meno) nel tempo che manca scritto con `style`.
    static func sign(of remaining: TimeInterval, _ style: Duration.UnitsFormatStyle, _ locale: Locale) -> String {
        let text = Duration.seconds(-remaining.rounded(.down)).formatted(style.locale(locale))
        return String(text.prefix { !$0.isNumber })
    }

    /// Il tratto davanti ai minuti nel testo in swahili ("saa -01 na dak "), se sotto l'ora quel testo
    /// ("dak -59") è abbastanza più corto da sparire dalla finestra; altrimenti `nil`.
    static func minutesCut(_ remaining: TimeInterval) -> String? {
        let style = minutesStyle.locale(minutesLocale)
        // Con i minuti diversi da zero (con zero il testo non li ha: "saa -01").
        let hours = Int(remaining / 3600)
        let sample = Duration.seconds(-(hours * 3600 + 23 * 60)).formatted(style)
        guard sample.hasSuffix("23") else { return nil }
        let cut = String(sample.dropLast(2))
        let below = Duration.seconds(-(59 * 60 + 59)).formatted(style)
        // Caratteri come misura (molto) prudente: il tratto deve superare il testo corto di 3 caratteri.
        return cut.count >= below.count + 3 ? cut : nil
    }
}

/// Nella Dynamic Island stretta (iPhone in orizzontale, iOS 27: l'isola è in verticale e le regioni
/// compatte non si allargano) `limited`, altrimenti `normal` (sessione "Live Activities" della WWDC26,
/// `isDynamicIslandLimitedInWidth`). Prima di iOS 27 in orizzontale l'isola non mostra le attività.
struct DynamicIslandWidthSwitch<Normal: View, Limited: View>: View {
    var forcesLimited = false
    @ViewBuilder let normal: Normal
    @ViewBuilder let limited: Limited

    var body: some View {
        if forcesLimited {
            limited
        } else if #available(iOS 27.0, *) {
            DynamicIslandWidthReader(normal: normal, limited: limited)
        } else {
            normal
        }
    }
}

@available(iOS 27.0, *)
private struct DynamicIslandWidthReader<Normal: View, Limited: View>: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited
    let normal: Normal
    let limited: Limited

    var body: some View {
        if isLimited { limited } else { normal }
    }
}

/// "tra"/"ancora" e il conto alla rovescia, o l'ora d'arrivo se manca più di un'ora.
struct ActivityTimerColumn: View {
    let text: ActivityPhaseText
    let palette: ActivityPalette
    let color: Color
    /// Corpo delle cifre (più piccolo nella Dynamic Island, dove l'altezza è poca).
    var size: CGFloat = 24

    var body: some View {
        if let label = text.timerLabel {
            let long = text.longWait()
            VStack(alignment: .trailing, spacing: 0) {
                Text(long?.label ?? label)
                    .font(palette.font(size / 2, weight: 550))
                    .foregroundStyle(palette.secondary)
                if let long {
                    Text(long.time)
                        .font(palette.numeral(size, weight: 650))
                        .foregroundStyle(color)
                } else {
                    ActivityTimer(start: text.phase.start, end: text.phase.countdownEnd, font: palette.timer(size), color: color)
                }
            }
        }
    }
}

/// Barra di avanzamento con gli orari di inizio e fine ai lati: la fase in corso o, con `day`, tutta la
/// giornata (`LiveActivityProgress`).
struct ActivityProgressRow: View {
    let phase: TimetableActivityPhase
    var day: TimetableActivityDay?
    let palette: ActivityPalette
    var timeColor: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(WidgetDates.time(day?.start ?? phase.start))
            if let day {
                ActivityDayBar(day: day, palette: palette)
            } else {
                TimerProgress(phase.interval, countsDown: false)
                    .progressViewStyle(.linear)
                    .tint(palette.accent(phase))
            }
            Text(WidgetDates.time(day?.end ?? phase.end))
        }
        .font(palette.numeral(12, weight: 550))
        .foregroundStyle(timeColor)
    }
}

/// La giornata in tratti lunghi quanto le lezioni, ognuno nel colore della materia (pause e ore libere
/// neutre). Ogni tratto è una barra del tempo sua, che iOS riempie da sola: pieno se la lezione è finita,
/// vuoto se deve cominciare. Una barra sola con sopra una maschera a tratti resterebbe ferma (vedi "0:00" con
/// l'evento finito in CLAUDE.md).
private struct ActivityDayBar: View {
    let day: TimetableActivityDay
    let palette: ActivityPalette

    var body: some View {
        let intervals = day.intervals
        ActivityDayBarLayout(lengths: day.segments.map { CGFloat($0.length) }) {
            ForEach(day.segments.indices, id: \.self) { index in
                let tint = day.segments[index].tint.map(palette.tint) ?? palette.secondary
                TimerProgress(intervals[index], countsDown: false)
                    .progressViewStyle(.linear)
                    .tint(tint)
                    // Il colore della materia si riconosce anche nei tratti ancora vuoti.
                    .background { Capsule().fill(tint.opacity(0.3)).frame(height: 4) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Avanzamento della giornata")
    }
}

/// Mette i tratti in fila con larghezze in proporzione alla durata, a 2 punti l'uno dall'altro.
private struct ActivityDayBarLayout: Layout {
    let lengths: [CGFloat]
    private static let spacing: CGFloat = 2
    /// Un intervallo di 10 minuti in una giornata di 6 ore resta visibile.
    private static let minimum: CGFloat = 5

    private func widths(in width: CGFloat) -> [CGFloat] {
        let room = max(0, width - Self.spacing * CGFloat(max(0, lengths.count - 1)))
        let minimum = min(Self.minimum, room / CGFloat(max(1, lengths.count)))
        let total = max(1, lengths.reduce(0, +))
        // Prima il minimo a tutti, poi il resto in proporzione alla durata.
        let shared = room - minimum * CGFloat(lengths.count)
        return lengths.map { minimum + shared * $0 / total }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 200, height: 4)).width
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: 40, height: nil)).height }.max() ?? 4
        return CGSize(width: width.isFinite ? width : 200, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: nil))
            x += width + Self.spacing
        }
    }
}

/// Pillola con la lezione successiva (icona della verifica se c'è).
struct ActivityNextPill: View {
    let text: String
    let lesson: TimetableActivityLesson
    let palette: ActivityPalette
    let background: Color
    var height: CGFloat = 26

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(palette.tint(lesson.tint))
                .frame(width: 8, height: 8)
            Text(text)
                .font(palette.font(13, weight: 600))
                .lineLimit(1)
            if lesson.isTest {
                WidgetIcon("test", size: 14)
                    .accessibilityLabel("Verifica")
            }
        }
        .foregroundStyle(palette.ink)
        .padding(.horizontal, 10)
        .frame(height: height)
        .background(background, in: .capsule)
    }
}

/// Chip "Verifica" accanto all'etichetta.
struct ActivityTestChip: View {
    let palette: ActivityPalette
    let color: Color

    var body: some View {
        HStack(spacing: 3) {
            WidgetIcon("test", size: 11)
            Text("Verifica")
                .font(palette.font(11, weight: 700))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .frame(height: 17)
        .background(color.opacity(0.16), in: .capsule)
    }
}

// MARK: - Schermata di blocco

/// Schermata di blocco e banner: una scheda di Material sul contenitore della superficie (chiaro o
/// scuro come la schermata di blocco), con il colore della materia come accento.
struct TimetableActivityLockView: View {
    let state: TimetableActivityState
    let isStale: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = ActivityPalette(theme: state.theme, dark: colorScheme == .dark)
        Group {
            if let phase = state.phase(isStale: isStale) {
                content(phase, palette: palette)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .activityBackgroundTint(palette.background)
        .activitySystemActionForegroundColor(palette.secondary)
    }

    private func content(_ phase: TimetableActivityPhase, palette: ActivityPalette) -> some View {
        let text = ActivityPhaseText(phase: phase, lessonCount: state.lessonCount)
        let accent = palette.accent(phase)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ActivityPhaseShape(phase: phase, palette: palette, size: 46)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(text.eyebrow.uppercased())
                            .font(palette.font(11.5, weight: 750))
                            .tracking(0.7)
                            .foregroundStyle(accent)
                            .lineLimit(1)
                        if phase.kind != .pause, phase.lesson?.isTest == true {
                            ActivityTestChip(palette: palette, color: accent)
                        }
                    }
                    Text(text.title)
                        .font(palette.font(21, weight: 600))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(text.detail)
                        .font(palette.font(14))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                // Tutto lo spazio tra la forma e il tempo.
                .frame(maxWidth: .infinity, alignment: .leading)
                ActivityTimerColumn(text: text, palette: palette, color: palette.ink)
                    .fixedSize()
            }
            if text.showsBar {
                ActivityProgressRow(phase: phase, day: state.day, palette: palette, timeColor: palette.secondary)
            }
            if let pill = text.pill, let lesson = text.pillLesson {
                ActivityNextPill(text: pill, lesson: lesson, palette: palette, background: palette.pill)
            }
        }
    }
}

// MARK: - Dynamic Island

/// Le viste della Dynamic Island, sul fondo nero: ruoli del tema scuro.
///
/// Compatta come chiedono le linee guida di Apple (Live Activities, "Compact presentation"): il
/// contenuto sta attaccato alla fotocamera, senza spazio in mezzo, e la forma vicino al bordo è
/// concentrica con l'isola, con margini uguali. I margini sono fissati in `TimetableLiveActivity`
/// (`contentMargins`): con quelli di sistema la forma stava a 9 punti dal bordo e a 6,3 sopra e
/// sotto, con 6,7 punti di vuoto prima della fotocamera (misurato sul simulatore). L'espansa usa i
/// margini di sistema.
struct TimetableActivityIsland {
    let state: TimetableActivityState
    let isStale: Bool
    /// Solo per la galleria: l'isola stretta (iPhone in orizzontale) anche in verticale.
    var forcesLimitedWidth = false

    /// Altezza della compatta su tutti gli iPhone con l'isola (tabella "iOS dimensions" delle
    /// linee guida).
    static let compactHeight: CGFloat = 36.67
    /// La forma a sinistra nella compatta.
    static let compactShape: CGFloat = 26
    /// Margine della forma dal bordo, uguale sopra, sotto e a sinistra: così la forma ha lo stesso
    /// centro della semicirconferenza dell'isola.
    static var compactMargin: CGFloat { (compactHeight - compactShape) / 2 }
    /// Margine del tempo dal bordo destro: con lo stesso margine della forma le cifre sembravano
    /// attaccate al bordo (il testo non segue la curva come la forma).
    static let compactTextMargin: CGFloat = 8

    var palette: ActivityPalette { ActivityPalette(theme: state.theme, dark: true) }
    var phase: TimetableActivityPhase? { state.phase(isStale: isStale) }
    var accent: Color { phase.map(palette.accent) ?? palette.primary }

    /// Compatta, a sinistra: la forma con la sigla della materia (o la tazza nelle pause).
    @ViewBuilder var compactLeading: some View {
        if let phase {
            ActivityPhaseShape(phase: phase, palette: palette, size: Self.compactShape, letters: 1)
        }
    }

    /// Compatta, a destra: il tempo che manca, attaccato alla fotocamera. Con l'isola stretta (iPhone in
    /// orizzontale, isola in verticale: il testo non ci stava) un anello di avanzamento, che si aggiorna
    /// da solo (richiesta dell'utente, 4.1).
    @ViewBuilder var compactTrailing: some View {
        if let phase {
            if phase.kind == .finished {
                WidgetIcon("checkCircleFill", size: 18)
                    .foregroundStyle(accent)
            } else {
                DynamicIslandWidthSwitch(forcesLimited: forcesLimitedWidth) {
                    ActivityIslandTimer(phase: phase, font: palette.timer(15), color: accent,
                                        compact: state.compactTime == true, isStale: isStale)
                } limited: {
                    TimerProgress(Self.countdownInterval(phase), countsDown: false)
                        .progressViewStyle(.circular)
                        .tint(accent)
                        .frame(width: Self.limitedRing, height: Self.limitedRing)
                }
            }
        }
    }

    /// Anello della compatta stretta: grande quanto la forma dall'altra parte, così sopra e sotto
    /// l'isola in verticale ha lo stesso margine (verificato sul simulatore, Safari in orizzontale).
    static let limitedRing: CGFloat = compactShape

    /// Dall'inizio della fase (o da adesso, se avviata prima) a dove arriva il conto alla rovescia.
    static func countdownInterval(_ phase: TimetableActivityPhase) -> ClosedRange<Date> {
        let now = FrozenClock.now
        let end = phase.countdownEnd
        return min(now, phase.start)...max(now.addingTimeInterval(1), end)
    }

    /// Minima: anello di avanzamento con la sigla.
    @ViewBuilder var minimal: some View {
        if let phase {
            if phase.kind == .finished {
                WidgetIcon("checkCircleFill", size: 18)
                    .foregroundStyle(accent)
            } else {
                TimerProgress(phase.interval, countsDown: false) {
                    minimalLabel(phase)
                }
                .progressViewStyle(.circular)
                .tint(accent)
            }
        }
    }

    @ViewBuilder private func minimalLabel(_ phase: TimetableActivityPhase) -> some View {
        if phase.kind == .pause {
            WidgetIcon("coffeeFill", size: 11)
                .foregroundStyle(accent)
        } else {
            Text(ActivityPhaseText.initials(phase.lesson?.title ?? "", max: 1))
                .font(palette.font(11, weight: 750))
                .foregroundStyle(accent)
        }
    }

    // Espansa. Le regioni ai lati della fotocamera hanno la stessa larghezza e quella al centro
    // sta tra le due: con la forma a sinistra e il tempo a destra i testi restavano stretti e
    // lontani dalla forma. Ai lati vanno quindi solo l'etichetta e la verifica, sotto (regione in
    // basso, larga quanto l'isola) la scheda come nella schermata di blocco.

    /// A sinistra della fotocamera: l'etichetta ("ADESSO · 2 DI 5").
    @ViewBuilder var expandedLeading: some View {
        if let phase {
            Text(ActivityPhaseText(phase: phase, lessonCount: state.lessonCount).shortEyebrow.uppercased())
                .font(palette.font(11, weight: 750))
                .tracking(0.7)
                .foregroundStyle(accent)
                // Niente `minimumScaleFactor` nella Dynamic Island: invece di rimpicciolire, il
                // testo veniva tagliato (verificato).
                .lineLimit(1)
                .padding(.leading, 8)
                .padding(.top, 3)
        }
    }

    /// A destra della fotocamera: il chip della verifica, se c'è, o la posizione della lezione.
    @ViewBuilder var expandedTrailing: some View {
        if let phase {
            if phase.kind != .pause, phase.lesson?.isTest == true {
                ActivityTestChip(palette: palette, color: accent)
                    .padding(.trailing, 8)
                    .padding(.top, 1)
            } else if let ordinal = ActivityPhaseText(phase: phase, lessonCount: state.lessonCount).ordinal {
                Text(ordinal.uppercased())
                    .font(palette.font(11, weight: 750))
                    .tracking(0.7)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .padding(.trailing, 8)
                    .padding(.top, 3)
            }
        }
    }

    @ViewBuilder var expandedBottom: some View {
        if let phase {
            let text = ActivityPhaseText(phase: phase, lessonCount: state.lessonCount)
            // Solo la riga della forma (lezioni finite, o prima dell'unica lezione): la forma sta
            // nell'angolo in basso a sinistra e va resa concentrica con l'isola.
            let alone = !text.showsBar && text.pill == nil
            // Più compatta della schermata di blocco: l'isola espansa è alta al massimo 160 punti
            // e con le misure di quella la pillola in fondo veniva tagliata (verificato).
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .center, spacing: 12) {
                    ActivityPhaseShape(phase: phase, palette: palette, size: Self.expandedShape)
                        .padding(.leading, alone ? Self.concentricShift.leading : 0)
                    VStack(alignment: .leading, spacing: 0) {
                        // Niente `minimumScaleFactor` nella Dynamic Island: con quello il titolo
                        // veniva tagliato a metà dello spazio ("Matemati…") invece di
                        // rimpicciolire (verificato); così si taglia solo se non entra davvero.
                        Text(text.title)
                            .font(palette.font(18, weight: 600))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                        Text(text.detail)
                            .font(palette.font(13))
                            .foregroundStyle(palette.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ActivityTimerColumn(text: text, palette: palette, color: accent, size: 22)
                        .fixedSize()
                }
                if text.showsBar {
                    ActivityProgressRow(phase: phase, day: state.day, palette: palette, timeColor: palette.secondary)
                }
                if let pill = text.pill, let lesson = text.pillLesson {
                    ActivityNextPill(text: pill, lesson: lesson, palette: palette, background: palette.pill, height: 24)
                }
            }
            .padding(.horizontal, 6)
            // Sotto la forma da sola lo spazio che la rende concentrica: l'isola si allunga.
            .padding(.bottom, alone ? Self.concentricShift.bottom : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// La forma nella regione in basso dell'espansa.
    static let expandedShape: CGFloat = 40

    /// Raggio degli angoli dell'isola espansa: il cerchio che segue la parte centrale della curva
    /// (angoli continui), misurato sul simulatore (iPhone 17, iOS 27.2) con lo stesso profilo per
    /// ogni altezza dell'isola: 147 px, cioè 49 punti.
    static let expandedCornerRadius: CGFloat = 49

    /// Di quanto spostare la forma quando è da sola nella regione in basso, perché abbia lo stesso
    /// centro dell'angolo in basso a sinistra (richiesta dell'utente, 4.1: il cerchio della spunta di
    /// "Lezioni finite" non era concentrico). Senza spostamento la forma stava a 24 punti dal bordo
    /// sinistro (margine di sistema di 18 più 6) e a 18,7 da quello in basso (margine di sistema e
    /// mezzo punto del testo, più alto della forma), misurati; concentrica vuole per entrambi il
    /// raggio dell'angolo meno quello della forma (29 punti).
    static var concentricShift: (leading: CGFloat, bottom: CGFloat) {
        let inset = expandedCornerRadius - expandedShape / 2
        return (inset - 24, inset - 18.7)
    }
}
