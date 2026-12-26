import Foundation

// Ciò che i file dell'app collegati qui usano da file che non lo sono.

nonisolated enum AppGroup {
    static var container: URL? { nil }
    static var identifier: String { "" }
}

nonisolated enum LiveActivityChoice: String, Codable, Hashable, Sendable, CaseIterable { case show, hide }

final class DebugOverrides {
    static let shared = DebugOverrides()
    var nowMinute: Int?
    var menuVisible = false
}
