import Foundation
import Security

/// Per entrare in Classeviva: nome utente e password, oppure (`identity`) un accesso fatto con SPID o CIE.
struct Credentials: Codable, Equatable {
    var username: String
    var password: String
    /// Profilo scelto (per gli account genitore con più figli).
    var ident: String?
    /// L'accesso con SPID o CIE, che non ha una password (4.2).
    var identity: DigitalIdentity?

    /// Stesso profilo Classeviva (l'ident è unico), anche con nomi utente diversi.
    func isSameProfile(as other: Credentials) -> Bool {
        guard let ident = ident?.uppercased(), !ident.isEmpty else { return false }
        return ident == other.ident?.uppercased()
    }
}

/// Un accesso con SPID o CIE: come l'app ufficiale, BCW tiene ciò che Classeviva dà alla fine dell'accesso
/// sul suo sito e lo usa per rinnovare il token (`auth/spidrf`). SPID, CIE e i loro codici non passano mai
/// da BCW. Dopo circa 30 giorni l'accesso va rifatto.
nonisolated struct DigitalIdentity: Codable, Equatable, Sendable, CustomStringConvertible, CustomReflectable {
    /// Il token della pagina finale dell'accesso: serve anche a ogni rinnovo.
    var pa: String
    /// La credenziale di rinnovo (`Z-Spid-Rauth`), che il server può cambiare a ogni rinnovo.
    var refresh: String?
    /// L'ultimo token dell'API: si salva perché subito dopo l'accesso Classeviva non accetta un rinnovo.
    var token: String?
    var expires: Date?

    /// Mai i token nei messaggi di errore o nel registro.
    var description: String { "DigitalIdentity" }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// Un account Classeviva salvato sul dispositivo.
struct SavedAccount: Codable, Identifiable, Equatable {
    /// Identificativo locale stabile, usato anche per separare le cache.
    let id: String
    var credentials: Credentials
    var name: String
    var school: String?

    init(credentials: Credentials, name: String, school: String? = nil) {
        self.id = UUID().uuidString
        self.credentials = credentials
        self.name = name
        self.school = school
    }

    /// Account con un id già assegnato (gli account abbinati a un account BCW usano quello del server).
    init(id: String, credentials: Credentials, name: String, school: String?) {
        self.id = id
        self.credentials = credentials
        self.name = name
        self.school = school
    }

    /// Stesso profilo Classeviva (l'ident è unico), anche con nomi utente diversi.
    func isSameProfile(as other: SavedAccount) -> Bool {
        credentials.isSameProfile(as: other.credentials)
    }

    /// Si entra con SPID o CIE: senza password l'account resta su questo dispositivo (BCW-api non può
    /// verificarlo e la credenziale di rinnovo vale per un dispositivo solo).
    var usesIdentity: Bool { credentials.identity != nil }

    /// Seconda riga negli elenchi degli account: la scuola (o il nome utente) e, se serve, com'è l'accesso.
    var detail: String {
        let base = school ?? credentials.username
        return usesIdentity ? "\(base) · SPID o CIE (beta)" : base
    }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    /// Stesso utente e stesso profilo (i genitori possono avere un account per figlio).
    func matches(_ other: Credentials) -> Bool {
        credentials.username.caseInsensitiveCompare(other.username) == .orderedSame
            && (credentials.ident ?? "") == (other.ident ?? "")
    }
}

enum Keychain {
    private static let service: String = {
        #if DEBUG
        // Per gli screenshot della schermata di accesso: `-BCWKeychainService nome` usa un
        // Portachiavi vuoto senza toccare gli account salvati.
        if let name = UserDefaults.standard.string(forKey: "BCWKeychainService") { return name }
        #endif
        return "com.bcw.app.credentials"
    }()
    /// Voce usata dalle versioni con un solo account (migrata alla prima apertura).
    private static let legacyAccount = "classeviva"
    private static let accountsKey = "classeviva.accounts"

    // MARK: Più account

    static func loadAccounts() -> [SavedAccount] {
        if let data = read(accountsKey), let accounts = try? JSONDecoder().decode([SavedAccount].self, from: data) {
            return accounts
        }
        // Migrazione dal formato a singolo account.
        guard let data = read(legacyAccount),
              let credentials = try? JSONDecoder().decode(Credentials.self, from: data) else { return [] }
        let accounts = [SavedAccount(credentials: credentials, name: credentials.username)]
        saveAccounts(accounts)
        remove(legacyAccount)
        return accounts
    }

    static func saveAccounts(_ accounts: [SavedAccount]) {
        guard !accounts.isEmpty else {
            remove(accountsKey)
            return
        }
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        write(data, for: accountsKey)
    }

    // MARK: Account BCW

    private static let cloudSessionKey = "bcw.session"
    private static let cloudAccountsKey = "bcw.accounts"

    /// Sessione dell'account BCW (token e utente).
    static func loadCloudSession() -> BCWSession? {
        guard let data = read(cloudSessionKey) else { return nil }
        return try? JSONDecoder().decode(BCWSession.self, from: data)
    }

    static func saveCloudSession(_ session: BCWSession?) {
        guard let session, let data = try? JSONEncoder().encode(session) else {
            remove(cloudSessionKey)
            return
        }
        write(data, for: cloudSessionKey)
    }

    /// Account Classeviva abbinati all'account BCW (con le credenziali ricevute dal server),
    /// per aprire l'app anche senza rete.
    static func loadCloudAccounts() -> [SavedAccount] {
        guard let data = read(cloudAccountsKey) else { return [] }
        return (try? JSONDecoder().decode([SavedAccount].self, from: data)) ?? []
    }

    static func saveCloudAccounts(_ accounts: [SavedAccount]) {
        guard !accounts.isEmpty, let data = try? JSONEncoder().encode(accounts) else {
            remove(cloudAccountsKey)
            return
        }
        write(data, for: cloudAccountsKey)
    }

    // MARK: Funzioni intelligenti

    /// La chiave del servizio scelto dall'utente (Impostazioni › Funzioni intelligenti › Motore): sta solo qui, mai
    /// nelle preferenze, nella sincronizzazione o nella diagnostica.
    private static let cloudModelKey = "smart.cloudKey"

    static func loadCloudModelKey() -> String? { read(cloudModelKey).map { String(decoding: $0, as: UTF8.self) } }

    static func saveCloudModelKey(_ key: String?) {
        if let key, !key.isEmpty { write(Data(key.utf8), for: cloudModelKey) } else { remove(cloudModelKey) }
    }

    // MARK: Primitive

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func write(_ data: Data, for account: String) {
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        // Si aggiorna la voce che c'è già, senza toglierla prima: gli accessi con SPID o CIE si salvano a
        // ogni rinnovo e perderli vorrebbe dire rifarli.
        if SecItemUpdate(query(account) as CFDictionary, values as CFDictionary) == errSecSuccess { return }
        remove(account)
        SecItemAdd(query(account).merging(values) { $1 } as CFDictionary, nil)
    }

    private static func read(_ account: String) -> Data? {
        var search = query(account)
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func remove(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
