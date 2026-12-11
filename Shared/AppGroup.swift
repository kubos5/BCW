import Foundation
import os

/// L'App Group con cui l'app passa ai widget l'istantanea dei dati (`WidgetSnapshot`).
///
/// L'identificatore non è più fisso nel codice (4.1, utenti con i widget che chiedevano l'accesso anche
/// dopo averlo fatto): chi installa BCW da un IPA o la compila con il proprio team ha quasi sempre un
/// gruppo diverso da `group.com.bcw-classeviva.app`, e con un gruppo sbagliato `containerURL` risponde
/// `nil`, l'app non scrive nulla e il widget, senza istantanea, credeva di essere senza account.
///
/// Candidati, nell'ordine (uguale nell'app e nell'estensione, così trovano lo stesso gruppo):
/// 1. la chiave `BCWAppGroup` degli Info.plist, che viene dall'impostazione di build `BCW_APP_GROUP`
///    (la stessa degli entitlements: chi compila con il proprio team cambia un valore solo);
/// 2. `ALTAppGroups` degli Info.plist: AltStore e SideStore rinominano i gruppi in
///    `<gruppo>.<team>` e scrivono qui quelli veri (anche Impactor e Sideloader per SideStore);
/// 3. i gruppi del profilo incluso (`embedded.mobileprovision`, che c'è in tutte le installazioni
///    tranne quelle dall'App Store): sono quelli che la firma permette davvero;
/// 4. `<gruppo>.<team>` con il team del profilo e `group.<identificativo dell'app>` (Sideloader).
///
/// Vale un gruppo per cui iOS dà il contenitore (lo dà solo se è negli entitlements della firma).
/// L'app scrive l'istantanea in tutti quelli che trova (di solito uno), l'estensione legge la più
/// recente: anche con gruppi diversi tra app ed estensione basta che ne abbiano uno in comune.
nonisolated enum AppGroup {
    /// Il gruppo delle build ufficiali (anche il valore di serie di `BCW_APP_GROUP`).
    static let defaultIdentifier = "group.com.bcw-classeviva.app"
    /// Chiave dell'Info.plist con il valore di `BCW_APP_GROUP`.
    static let infoKey = "BCWAppGroup"

    /// Un gruppo utilizzabile e il suo contenitore.
    struct Container: Sendable {
        let identifier: String
        let url: URL
    }

    /// Candidati e gruppi utilizzabili, calcolati una volta per processo.
    struct Resolution: Sendable {
        let candidates: [String]
        let containers: [Container]
    }

    /// Calcolati una volta per processo, ma un risultato senza contenitori si rifà dopo un minuto: prima del
    /// primo sblocco (estensione avviata dopo un riavvio) la cartella `Widgets` può non crearsi, e un
    /// processo dei widget che resta in vita direbbe "non disponibili" anche dopo lo sblocco.
    static var resolution: Resolution {
        cache.withLock { cached in
            if let cached, !cached.value.containers.isEmpty || Date().timeIntervalSince(cached.date) < 60 {
                return cached.value
            }
            let value = resolve()
            cached = (value, Date())
            return value
        }
    }

    private static let cache = OSAllocatedUnfairLock<(value: Resolution, date: Date)?>(initialState: nil)

    /// I contenitori condivisi utilizzabili (vuoto: i widget non possono leggere i dati).
    static var containers: [Container] {
        #if DEBUG
        // `-BCWAppGroupOverride none`: l'app fa come se non ci fosse nessun gruppo (solo nell'app:
        // l'estensione non riceve gli argomenti).
        if UserDefaults.standard.string(forKey: "BCWAppGroupOverride") == "none" { return [] }
        #endif
        return resolution.containers
    }

    /// C'è almeno un contenitore condiviso con i widget.
    static var isAvailable: Bool { !containers.isEmpty }

    /// Per quanto l'app può saperlo, i widget leggono ciò che scrive: ha un contenitore e, se l'estensione
    /// ha un profilo incluso, il profilo le dà almeno uno dei gruppi dell'app (un installatore che firma
    /// l'estensione senza gruppi lascia l'app con il suo contenitore e i widget senza dati). Senza
    /// profilo (App Store, simulatore) si guarda solo l'app.
    static var sharesWithWidgets: Bool {
        let groups = Set(containers.map(\.identifier))
        guard !groups.isEmpty else { return false }
        return extensionProfileGroups.allSatisfy { !groups.isDisjoint(with: $0) }
    }

    /// I gruppi dei profili inclusi nelle estensioni (solo quelle che ne hanno uno).
    private static let extensionProfileGroups: [[String]] = relatedBundles().dropFirst().compactMap { bundle in
        guard FileManager.default.fileExists(atPath: bundle.url.appendingPathComponent("embedded.mobileprovision").path)
        else { return nil }
        return profile(in: bundle.url).groups
    }

    /// Il gruppo usato (il primo utilizzabile; senza, quello delle impostazioni di build).
    static var identifier: String {
        containers.first?.identifier ?? resolution.candidates.first ?? defaultIdentifier
    }

    // MARK: Ricerca

    private static func resolve() -> Resolution {
        let bundles = relatedBundles()
        var candidates: [String] = []
        func add(_ values: [String]) {
            for value in values {
                let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
                // Un valore non espanso ("$(BCW_APP_GROUP)") o vuoto non è un gruppo.
                guard value.hasPrefix("group."), !value.contains("$("), !candidates.contains(value) else { continue }
                candidates.append(value)
            }
        }
        let configured = bundles.compactMap { $0.info[infoKey] as? String }
        add(configured)
        add(bundles.flatMap { $0.info["ALTAppGroups"] as? [String] ?? [] })
        let profiles = bundles.map { profile(in: $0.url) }
        add(profiles.flatMap(\.groups))
        let bases = configured.isEmpty ? [defaultIdentifier] : configured
        for team in Set(profiles.compactMap(\.team)).sorted() {
            add(bases.map { "\($0).\(team)" })
        }
        if let appID = bundles.first?.info["CFBundleIdentifier"] as? String { add(["group.\(appID)"]) }
        add([defaultIdentifier])

        let manager = FileManager.default
        let containers = candidates.compactMap { identifier -> Container? in
            guard let url = manager.containerURL(forSecurityApplicationGroupIdentifier: identifier) else { return nil }
            // iOS dà il contenitore solo per i gruppi della firma; per prudenza si controlla che si possa usare.
            let folder = url.appendingPathComponent("Widgets", isDirectory: true)
            if !manager.fileExists(atPath: folder.path) {
                guard (try? manager.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return nil }
            }
            return Container(identifier: identifier, url: url)
        }
        #if DEBUG
        print("BCW-APPGROUP candidati=\(candidates) utilizzabili=\(containers.map(\.identifier))")
        #endif
        return Resolution(candidates: candidates, containers: containers)
    }

    /// Info.plist e cartella dell'app e delle sue estensioni, sempre nello stesso ordine (prima l'app,
    /// poi le estensioni per nome), così app ed estensione provano i candidati nello stesso ordine.
    private static func relatedBundles() -> [(url: URL, info: [String: Any])] {
        var appURL = Bundle.main.bundleURL
        if appURL.pathExtension == "appex" {
            // BCW.app/PlugIns/BCWWidgets.appex
            appURL = appURL.deletingLastPathComponent().deletingLastPathComponent()
        }
        var urls = [appURL]
        let plugIns = appURL.appendingPathComponent("PlugIns", isDirectory: true)
        let extensions = (try? FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil)) ?? []
        urls += extensions.filter { $0.pathExtension == "appex" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        return urls.map { url in
            let info = Bundle(url: url)?.infoDictionary
                ?? (NSDictionary(contentsOf: url.appendingPathComponent("Info.plist")) as? [String: Any])
                ?? [:]
            return (url, info)
        }
    }

    /// Gruppi e team del profilo incluso in un bundle (`embedded.mobileprovision`: un plist firmato).
    static func profile(in bundle: URL) -> (groups: [String], team: String?) {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound],
                                                                     format: nil) as? [String: Any]
        else { return ([], nil) }
        let entitlements = plist["Entitlements"] as? [String: Any] ?? [:]
        let groups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
        let team = (plist["TeamIdentifier"] as? [String])?.first
            ?? entitlements["com.apple.developer.team-identifier"] as? String
        return (groups, team)
    }
}
