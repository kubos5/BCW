#if DEBUG || !APPSTORE
import SwiftUI
import WidgetKit

/// Galleria di prova dei widget (DEBUG con `-BCWWidgetGallery YES`, e menu di debug della build GitHub): gli stessi widget
/// dell'estensione (viste di `Shared/Widgets`) alle loro dimensioni sull'iPhone, con i dati
/// dell'istantanea che l'app scrive per i widget (o con quelli di esempio), in chiaro o scuro e
/// nelle modalità di resa. Argomenti: `-BCWWidgetGalleryScheme light|dark`,
/// `-BCWWidgetGalleryLook fullColor|accented|vibrant`, `-BCWWidgetGalleryKind timetable|now|…`,
/// `-BCWWidgetGallerySource app|sample|signedOut|empty|unavailable` (dati, esempio, stati vuoti o
/// senza App Group in comune con l'app),
/// `-BCWWidgetGalleryBackground system|theme` (lo sfondo di "Modifica widget");
/// `-BCWNowMinute N` sposta l'ora.
struct WidgetGalleryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemScheme

    @State private var scheme: ColorScheme? = WidgetGalleryView.argument("BCWWidgetGalleryScheme")
        .flatMap { $0 == "dark" ? .dark : ($0 == "light" ? .light : nil) }
    @State private var look = WidgetGalleryView.argument("BCWWidgetGalleryLook").flatMap(WidgetLook.init(rawValue:)) ?? .fullColor
    @State private var source = WidgetGalleryView.argument("BCWWidgetGallerySource").flatMap(Source.init(rawValue:))
        ?? (UserDefaults.standard.bool(forKey: "BCWWidgetGallerySample") ? .sample : .app)
    @State private var backgroundStyle = WidgetGalleryView.argument("BCWWidgetGalleryBackground")
        .flatMap(WidgetBackgroundStyle.init(rawValue:)) ?? .system
    private let only: BCWWidgetKind?
    /// `-BCWWidgetGalleryKind live` (o dal menu di debug): solo l'attività in diretta.
    private let liveOnly: Bool

    init(liveOnly: Bool = false) {
        only = liveOnly ? nil : WidgetGalleryView.argument("BCWWidgetGalleryKind").flatMap(BCWWidgetKind.init(rawValue:))
        self.liveOnly = liveOnly || WidgetGalleryView.argument("BCWWidgetGalleryKind") == "live"
    }

    static func argument(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }

    /// Dati mostrati: quelli dell'app, l'esempio della galleria di iOS o gli stati vuoti.
    enum Source: String, CaseIterable {
        case app, sample, signedOut, empty, unavailable

        var title: String {
            switch self {
            case .app: "App"
            case .sample: "Esempio"
            case .signedOut: "Senza account"
            case .empty: "Vuoto"
            case .unavailable: "Senza gruppo"
            }
        }

        /// L'esempio, con le lezioni del lunedì anche se oggi è sabato o domenica: così la lezione in
        /// corso si vede a qualsiasi giorno.
        static func weekdaySample(now: Date) -> WidgetSnapshot {
            var snapshot = WidgetSnapshot.sample(now: now)
            let key = BCWShared.dayKey(now)
            if let index = snapshot.days.firstIndex(where: { $0.key == key }), snapshot.days[index].events.isEmpty {
                snapshot.days[index].events = snapshot.week[0]
            }
            return snapshot
        }

        func snapshot(model: AppModel, now: Date) -> WidgetSnapshot {
            switch self {
            case .app: model.widgets.current ?? .sample(now: now)
            case .sample: Self.weekdaySample(now: now)
            case .signedOut: WidgetSnapshot(generatedAt: now, signedIn: false, theme: model.widgets.current?.theme ?? .init())
            case .empty:
                // Con l'account ma senza orario, compiti, verifiche e voti.
                WidgetSnapshot(generatedAt: now, signedIn: true, accountName: "Prova",
                               theme: model.widgets.current?.theme ?? .init())
            case .unavailable:
                // Come la legge l'estensione senza un App Group in comune con l'app.
                WidgetSnapshot(theme: model.widgets.current?.theme ?? .init(), storageUnavailable: true)
            }
        }
    }

    /// Adesso, o il minuto di `-BCWNowMinute` (o dell'ora simulata del menu di debug) di oggi.
    private var now: Date {
        let date = Date()
        #if !APPSTORE
        let simulated = DebugOverrides.shared.nowMinute != nil
        #else
        let simulated = false
        #endif
        guard simulated || UserDefaults.standard.object(forKey: "BCWNowMinute") != nil else { return date }
        return BCWShared.date(date, minute: TimeOfDay.nowMinutes(of: date))
    }

    var body: some View {
        let now = now
        let snapshot = source.snapshot(model: model, now: now)
        let colorScheme = scheme ?? systemScheme
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                controls
                ForEach(BCWWidgetKind.allCases.filter { !liveOnly && (only == nil || $0 == only) }) { kind in
                    section(kind, snapshot: snapshot, now: now, colorScheme: colorScheme)
                }
                if only == nil && look == .fullColor {
                    LiveActivityGallery(theme: TimetableActivityTheme(snapshot.theme), colorScheme: colorScheme)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(background(colorScheme).ignoresSafeArea())
        .environment(\.colorScheme, colorScheme)
        .overlay(alignment: .topTrailing) {
            IconButton("x", label: "Chiudi") { dismiss() }
                .padding(.trailing, 12)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Widget")
                .font(.m3(34, weight: 500, rounded: true))
                .padding(.top, 8)
            if !WidgetExporter.isSharedStorageAvailable {
                Text("Nessun App Group in comune con i widget: quelli veri non ricevono i dati.")
                    .font(.m3(13))
                    .foregroundStyle(Theme.error)
            }
            SegmentedButtons(selection: Binding(get: { scheme ?? systemScheme }, set: { scheme = $0 }),
                             options: [(ColorScheme.light, "Chiaro", "sun"), (ColorScheme.dark, "Scuro", "contrast")])
            SegmentedButtons(selection: $look, options: [(WidgetLook.fullColor, "Colori", nil),
                                                          (WidgetLook.accented, "Colorate", nil),
                                                          (WidgetLook.vibrant, "Blocco", nil)])
            SegmentedButtons(selection: $source, options: Source.allCases.map { ($0, $0.title, nil) })
            SegmentedButtons(selection: $backgroundStyle, options: [(WidgetBackgroundStyle.system, "Predefinito", nil),
                                                                     (WidgetBackgroundStyle.theme, "Colore del tema", nil)])
        }
    }

    /// Sfondo della pagina come lo schermo dietro i widget: Home chiara o scura, icone colorate
    /// (scure con la tinta del sistema) o schermata di blocco.
    private func background(_ colorScheme: ColorScheme) -> Color {
        switch look {
        case .fullColor: colorScheme == .dark ? Color(rgb: 0x1C2430) : Color(rgb: 0xC9D6E6)
        case .accented: Color(rgb: 0x101A2A)
        case .vibrant: Color(rgb: 0x23304A)
        }
    }

    @ViewBuilder
    private func section(_ kind: BCWWidgetKind, snapshot: WidgetSnapshot, now: Date, colorScheme: ColorScheme) -> some View {
        // Nella schermata di blocco ci sono solo gli accessori, nella Home gli altri.
        let families = kind.families.filter { look == .vibrant ? $0.isAccessory : !$0.isAccessory }
        if !families.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(kind.displayName)
                    .font(.m3(16, weight: 650))
                    .foregroundStyle(look == .fullColor && colorScheme == .light ? Color(rgb: 0x1C2430) : Color(rgb: 0xE8EEF6))
                FlowLayout(spacing: 12) {
                    ForEach(families, id: \.self) { family in
                        WidgetFrame(kind: kind, family: family, snapshot: snapshot, now: now,
                                    palette: WidgetPalette(theme: snapshot.theme, colorScheme: colorScheme,
                                                           look: family.isAccessory ? .vibrant : look, simulated: true,
                                                           background: backgroundStyle))
                    }
                }
            }
        }
    }
}

/// Un widget alle dimensioni dell'iPhone 17 (402 × 874 punti, misurate sulla Home del simulatore),
/// con i margini del contenuto e gli angoli della schermata Home.
private struct WidgetFrame: View {
    let kind: BCWWidgetKind
    let family: WidgetFamily
    let snapshot: WidgetSnapshot
    let now: Date
    let palette: WidgetPalette

    static func size(_ family: WidgetFamily) -> CGSize {
        switch family {
        case .systemSmall: CGSize(width: 164, height: 164)
        case .systemMedium: CGSize(width: 350, height: 164)
        case .systemLarge: CGSize(width: 350, height: 365)
        case .accessoryCircular: CGSize(width: 76, height: 76)
        case .accessoryRectangular: CGSize(width: 172, height: 76)
        case .accessoryInline: CGSize(width: 257, height: 26)
        default: CGSize(width: 164, height: 164)
        }
    }

    var body: some View {
        let size = Self.size(family)
        let content = kind.content(snapshot: snapshot, now: now, family: family, palette: palette)
        if family.isAccessory {
            content
                .foregroundStyle(.white)
                .frame(width: size.width, height: size.height, alignment: family == .accessoryInline ? .leading : .center)
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.15), lineWidth: 1) }
        } else {
            content
                .padding(16)
                .frame(width: size.width, height: size.height)
                .background {
                    if palette.look == .fullColor {
                        kind.background(palette)
                    } else {
                        // Icone colorate o trasparenti: al posto dello sfondo il vetro del sistema.
                        Color.white.opacity(0.08)
                    }
                }
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
        }
    }
}
/// L'attività in diretta nelle sue fasi (con l'ora vera): schermata di blocco nello schema scelto,
/// Dynamic Island compatta ed espansa (approssimate: le regioni le dispone il sistema).
private struct LiveActivityGallery: View {
    let theme: TimetableActivityTheme
    let colorScheme: ColorScheme

    var body: some View {
        let now = Date()
        let minute: TimeInterval = 60
        // Orari finti attorno a adesso per mostrare ogni fase (lezioni da un'ora, intervallo di mezz'ora).
        let cases: [(String, TimetableActivityState?)] = [
            ("Prima dell'inizio", state(start: now.addingTimeInterval(12 * minute), now: now)),
            ("Prima dell'inizio, più di un'ora", state(start: now.addingTimeInterval(95 * minute), now: now)),
            ("Lezione in corso", state(start: now.addingTimeInterval(-20 * minute), now: now)),
            ("Lezione in corso, ora estesa", state(start: now.addingTimeInterval(-20 * minute), now: now, compact: false)),
            ("Lezione in corso, tutta la giornata", state(start: now.addingTimeInterval(-20 * minute), now: now, progress: .day)),
            ("Più di un'ora, ora estesa", state(start: now.addingTimeInterval(95 * minute), now: now, compact: false)),
            ("Intervallo", state(start: now.addingTimeInterval(-70 * minute), now: now)),
            ("Ultima lezione", state(start: now.addingTimeInterval(-170 * minute), now: now)),
            ("Lezioni finite", plan(start: now.addingTimeInterval(-300 * minute))?.finalContent(theme: theme).state),
        ]
        VStack(alignment: .leading, spacing: 16) {
            Text("Attività in diretta")
                .font(.m3(16, weight: 650))
                .foregroundStyle(colorScheme == .light ? Color(rgb: 0x1C2430) : Color(rgb: 0xE8EEF6))
            ForEach(cases.indices, id: \.self) { index in
                if let state = cases[index].1 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(cases[index].0)
                            .font(.m3(13, weight: 600))
                            .foregroundStyle(colorScheme == .light ? Color(rgb: 0x1C2430) : Color(rgb: 0xE8EEF6))
                        let palette = ActivityPalette(theme: theme, dark: colorScheme == .dark)
                        TimetableActivityLockView(state: state, isStale: false)
                            .background(palette.background)
                            .clipShape(.rect(cornerRadius: 24, style: .continuous))
                            .frame(width: 362)
                        island(state)
                    }
                }
            }
            // Il download di Gemma 4 (`GemmaActivity`).
            ForEach(Self.modelCases.indices, id: \.self) { index in
                let state = GemmaActivity.sample(Self.modelCases[index])
                VStack(alignment: .leading, spacing: 8) {
                    Text(state.title)
                        .font(.m3(13, weight: 600))
                        .foregroundStyle(colorScheme == .light ? Color(rgb: 0x1C2430) : Color(rgb: 0xE8EEF6))
                    ModelActivityLockView(state: state, isStale: false)
                        .background(ActivityPalette(theme: theme, dark: colorScheme == .dark).background)
                        .clipShape(.rect(cornerRadius: 24, style: .continuous))
                        .frame(width: 362)
                    modelIsland(ModelActivityIsland(state: state, isStale: false))
                }
            }
        }
    }

    private static let modelCases: [GemmaModel.State] = [
        .downloading(0.42), .waiting(0.42, needsWifi: true), .checking, .paused(0.42), .ready, .failed("Il modello non si scarica. Riprova."),
    ]

    private func modelIsland(_ island: ModelActivityIsland) -> some View {
        let black = Color(rgb: 0x050505)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    island.compactLeading
                    Color.clear.frame(width: 126)
                    island.compactTrailing
                }
                .padding(.horizontal, TimetableActivityIsland.compactMargin)
                .frame(height: TimetableActivityIsland.compactHeight)
                .background(black, in: .capsule)
                island.minimal
                    .frame(width: 37, height: 37)
                    .background(black, in: .circle)
            }
            VStack(alignment: .leading, spacing: 6) {
                island.expandedLeading
                    .frame(height: 30, alignment: .top)
                island.expandedBottom
            }
            .padding(14)
            .frame(width: 370, alignment: .leading)
            .background(black, in: .rect(cornerRadius: 44, style: .continuous))
        }
        .environment(\.colorScheme, .dark)
    }

    private func plan(start: Date) -> TimetableActivityPlan? {
        TimetableActivityPlan(day: start, items: TimetableActivityPlan.sampleItems(start: start, unit: 1800))
    }

    private func state(start: Date, now: Date, compact: Bool = true,
                       progress: LiveActivityProgress = .lesson) -> TimetableActivityState? {
        plan(start: start)?.content(at: now, theme: theme, compactTime: compact, progress: progress)?.state
    }

    /// Compatta (forma e tempo ai lati della fotocamera), minima ed espansa, sul nero dell'isola.
    private func island(_ state: TimetableActivityState) -> some View {
        let island = TimetableActivityIsland(state: state, isStale: false)
        let limited = TimetableActivityIsland(state: state, isStale: false, forcesLimitedWidth: true)
        let black = Color(rgb: 0x050505)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                // Come sull'iPhone: contenuto attaccato alla fotocamera (circa 126 punti).
                HStack(spacing: 0) {
                    island.compactLeading
                    Color.clear.frame(width: 126)
                    island.compactTrailing
                }
                .padding(.leading, TimetableActivityIsland.compactMargin)
                .padding(.trailing, TimetableActivityIsland.compactTextMargin)
                .frame(height: TimetableActivityIsland.compactHeight)
                .background(black, in: .capsule)
                island.minimal
                    .frame(width: 37, height: 37)
                    .background(black, in: .circle)
                // Isola stretta (iPhone in orizzontale): l'anello al posto del tempo.
                VStack(spacing: 4) {
                    limited.compactLeading
                    limited.compactTrailing
                }
                .frame(width: 37)
                .padding(.vertical, 6)
                .background(black, in: .capsule)
            }
            .environment(\.colorScheme, .dark)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 0) {
                    island.expandedLeading
                    Spacer(minLength: 130)
                    island.expandedTrailing
                }
                .frame(height: 30, alignment: .top)
                island.expandedBottom
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(width: 370, alignment: .leading)
            .background(black, in: .rect(cornerRadius: 44, style: .continuous))
            .environment(\.colorScheme, .dark)
        }
    }
}
#endif
