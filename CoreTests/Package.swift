// swift-tools-version: 6.2
import PackageDescription

// Prove delle regole senza interfaccia (agenda, circolari, ricerca, studio, previsione, orario), da lanciare con
// `swift test` in questa cartella anche dove non c'è Xcode. I sorgenti sono collegamenti ai file dell'app: un file
// nuovo da provare va collegato in `Sources/BCWCore`. Non fa parte del progetto di Xcode.
let settings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .swiftLanguageMode(.v5),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(name: "BCWCore", platforms: [.macOS(.v14)], targets: [
    .target(name: "BCWCore", swiftSettings: settings),
    .testTarget(name: "BCWCoreTests", dependencies: ["BCWCore"], swiftSettings: settings),
])
