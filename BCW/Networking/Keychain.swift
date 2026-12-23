import Foundation
import Security

struct Credentials: Codable, Equatable {
    var username: String
    var password: String
    /// Profilo scelto (per gli account genitore con più figli).
    var ident: String?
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
        guard let ident = credentials.ident?.uppercased(), !ident.isEmpty else { return false }
        return ident == other.credentials.ident?.uppercased()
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
        remove(account)
        var item = query(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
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
