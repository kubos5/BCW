import ActivityKit
import SwiftUI
import WidgetKit

/// Attività in diretta del download di Gemma 4 (avviata e aggiornata dall'app, `GemmaActivity`). Le viste sono in
/// `Shared/LiveActivity`. Il tocco apre la pagina Modello.
struct ModelLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ModelActivityAttributes.self) { context in
            ModelActivityLockView(state: context.state, isStale: context.isStale)
                .widgetURL(DeepLink.model(resumes: false).url)
        } dynamicIsland: { context in
            let island = ModelActivityIsland(state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { island.expandedLeading }
                DynamicIslandExpandedRegion(.bottom) { island.expandedBottom }
            } compactLeading: {
                island.compactLeading
            } compactTrailing: {
                island.compactTrailing
            } minimal: {
                island.minimal
            }
            // La forma e l'anello sono concentrici con l'isola, come nell'attività dell'orario.
            .contentMargins(.leading, TimetableActivityIsland.compactMargin, for: .compactLeading)
            .contentMargins(.trailing, TimetableActivityIsland.compactMargin, for: .compactTrailing)
            .keylineTint(island.accent)
            .widgetURL(DeepLink.model(resumes: false).url)
        }
    }
}
