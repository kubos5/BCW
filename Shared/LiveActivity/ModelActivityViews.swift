import AppIntents
import SwiftUI
import WidgetKit

/// La forma del modello: la sua icona nel primario, o com'è andata.
private struct ModelActivityShape: View {
    let phase: ModelActivityState.Phase
    let palette: ActivityPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            MaterialShape(.cookie12Sided)
                .fill(palette.primary)
            WidgetIcon(icon, size: size * 0.54)
                .foregroundStyle(palette.onTint)
        }
        .frame(width: size, height: size)
    }

    private var icon: String {
        switch phase {
        case .downloading, .waiting, .checking: "memory"
        case .paused: "pauseFill"
        case .ready: "checkCircleFill"
        case .failed: "alertCircle"
        }
    }
}

/// Barra o anello del download. Scaricando va avanti da sola (`Estimate`); finita la stima resta quasi piena.
private struct ModelActivityProgress<Style: ProgressViewStyle>: View {
    let state: ModelActivityState
    let isStale: Bool
    let color: Color
    let style: Style

    var body: some View {
        Group {
            if state.phase == .downloading, let estimate = state.estimate, !isStale {
                TimerProgress(estimate.interval, countsDown: false)
            } else {
                ProgressView(value: isStale && state.phase == .downloading ? ModelActivityState.Estimate.limit : min(max(state.progress, 0), 1))
            }
        }
        .progressViewStyle(style)
        .tint(color)
    }
}

/// Forma, testi, tempo che manca, barra e pulsanti: nella schermata di blocco e, più in piccolo, nell'isola espansa.
private struct ModelActivityCard: View {
    let state: ModelActivityState
    let isStale: Bool
    let palette: ActivityPalette
    /// Più bassa, senza l'etichetta (che sta accanto alla fotocamera).
    var isIsland = false

    private var isMoving: Bool { state.phase == .downloading && !isStale }

    var body: some View {
        VStack(alignment: .leading, spacing: isIsland ? 8 : 12) {
            HStack(spacing: 12) {
                ModelActivityShape(phase: state.phase, palette: palette, size: isIsland ? 40 : 46)
                VStack(alignment: .leading, spacing: isIsland ? 0 : 1) {
                    // Niente `minimumScaleFactor` nella Dynamic Island: il testo veniva tagliato (vedi `TimetableActivityIsland`).
                    Text(state.title)
                        .font(palette.font(isIsland ? 18 : 20, weight: 600))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                    Text(isStale && state.phase == .downloading ? "Quasi finito" : state.detail)
                        .font(palette.font(isIsland ? 13 : 14))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(state.phase == .failed ? 2 : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isMoving, let estimate = state.estimate {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("ancora circa")
                            .font(palette.font(11, weight: 550))
                            .foregroundStyle(palette.secondary)
                        ActivityTimer(start: estimate.start, end: estimate.end, font: palette.timer(22), color: isIsland ? palette.primary : palette.ink)
                    }
                    .fixedSize()
                }
            }
            if showsBar {
                ModelActivityProgress(state: state, isStale: isStale, color: palette.primary, style: .linear)
                    .accessibilityLabel("Avanzamento del download")
            }
            buttons
        }
    }

    private var showsBar: Bool {
        switch state.phase {
        case .downloading, .waiting, .checking, .paused: true
        case .ready, .failed: false
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch state.phase {
        case .downloading, .waiting:
            HStack(spacing: 8) {
                Button(intent: PauseModelDownloadIntent()) { label("Sospendi") }
                Button(intent: StopModelDownloadIntent()) { label("Ferma") }
            }
            .buttonStyle(.plain)
        case .paused:
            HStack(spacing: 8) {
                Link(destination: DeepLink.model(resumes: true).url) { label("Riprendi", isMain: true) }
                Button(intent: StopModelDownloadIntent()) { label("Ferma") }
                    .buttonStyle(.plain)
            }
        case .failed:
            Link(destination: DeepLink.model(resumes: true).url) { label("Riprova", isMain: true) }
        case .checking, .ready:
            EmptyView()
        }
    }

    private func label(_ title: String, isMain: Bool = false) -> some View {
        Text(title)
            .font(palette.font(14, weight: 650))
            .foregroundStyle(isMain ? palette.onTint : palette.ink)
            .frame(maxWidth: .infinity)
            .frame(height: isIsland ? 32 : 36)
            .background(isMain ? palette.primary : palette.pill, in: .capsule)
            .contentShape(.capsule)
    }
}

/// Schermata di blocco e banner: la stessa scheda di Material dell'attività dell'orario (`TimetableActivityLockView`).
struct ModelActivityLockView: View {
    let state: ModelActivityState
    let isStale: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = ActivityPalette(theme: state.theme, dark: colorScheme == .dark)
        ModelActivityCard(state: state, isStale: isStale, palette: palette)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .activityBackgroundTint(palette.background)
            .activitySystemActionForegroundColor(palette.secondary)
    }
}

/// Le viste della Dynamic Island, con le misure di quella dell'orario (`TimetableActivityIsland`).
struct ModelActivityIsland {
    let state: ModelActivityState
    let isStale: Bool

    private var palette: ActivityPalette { ActivityPalette(theme: state.theme, dark: true) }
    var accent: Color { palette.primary }

    var compactLeading: some View {
        ModelActivityShape(phase: .downloading, palette: palette, size: TimetableActivityIsland.compactShape)
    }

    @ViewBuilder var compactTrailing: some View {
        switch state.phase {
        case .downloading, .waiting, .checking:
            ModelActivityProgress(state: state, isStale: isStale, color: accent, style: .circular)
                .frame(width: TimetableActivityIsland.limitedRing, height: TimetableActivityIsland.limitedRing)
        default: outcome
        }
    }

    @ViewBuilder var minimal: some View {
        switch state.phase {
        case .downloading, .waiting, .checking:
            ModelActivityProgress(state: state, isStale: isStale, color: accent, style: .circular)
        default: outcome
        }
    }

    private var outcome: some View {
        WidgetIcon(state.phase == .paused ? "pauseFill" : state.phase == .failed ? "alertCircle" : "checkCircleFill", size: 18)
            .foregroundStyle(accent)
            .frame(width: TimetableActivityIsland.limitedRing, height: TimetableActivityIsland.limitedRing)
    }

    var expandedLeading: some View {
        Text("MODELLO")
            .font(palette.font(11, weight: 750))
            .tracking(0.7)
            .foregroundStyle(accent)
            .lineLimit(1)
            .padding(.leading, 8)
            .padding(.top, 3)
    }

    var expandedBottom: some View {
        ModelActivityCard(state: state, isStale: isStale, palette: palette, isIsland: true)
            .padding(.horizontal, 6)
            // Senza pulsanti la barra sta in fondo, dove gli angoli della regione ne tagliavano le estremità.
            .padding(.bottom, state.phase == .checking ? 8 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
