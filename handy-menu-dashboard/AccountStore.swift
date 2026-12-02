import Foundation

enum AccountStore {
    static let accountsKey = "accounts"
    static let orderKey = Provider.orderStorageKey
    static let loginSourceKey = "loginSource"

    static func load(from store: any PreferenceStoring, keychain: any KeychainStoring) -> [Account] {
        guard let stored = store.object(forKey: accountsKey) as? [[String: String]] else {
            let migrated = migrate(from: store, keychain: keychain)
            save(migrated, to: store)
            return migrated
        }
        var seen = Set<AccountID>()
        let accounts = stored.compactMap { entry -> Account? in
            guard let rawID = entry["id"], let rawProvider = entry["provider"],
                  let provider = Provider(rawValue: rawProvider) else { return nil }
            let id = AccountID(rawValue: rawID)
            guard seen.insert(id).inserted else { return nil }
            let color = entry["color"].flatMap(AccountColor.init(storageValue:)) ?? .providerDefault(provider)
            return Account(
                id: id,
                provider: provider,
                name: entry["name"] ?? provider.displayName,
                color: color,
                loginSource: entry[loginSourceKey].flatMap(AccountLoginSource.init(storageValue:))
            )
        }
        return ordered(accounts, by: store.object(forKey: orderKey) as? String ?? "")
    }

    static func save(_ accounts: [Account], to store: any PreferenceStoring) {
        let entries = accounts.map { account in
            var entry = [
                "id": account.id.rawValue,
                "provider": account.provider.rawValue,
                "name": account.name,
                "color": account.color.storageValue
            ]
            entry[loginSourceKey] = account.loginSource?.storageValue
            return entry
        }
        store.set(entries, forKey: accountsKey)
        store.set(orderRaw(accounts.map(\.id)), forKey: orderKey)
    }

    static func migrate(from store: any PreferenceStoring, keychain: any KeychainStoring) -> [Account] {
        let accounts = Provider.allCases.filter { provider in
            let id = AccountID.legacy(provider)
            let hasCredential = !(keychain.loadString(key: id.keychainKey(for: provider)) ?? "").isEmpty
            return hasCredential || ProviderPreferences.isEnabled(id, in: store)
        }
        .map { Account.legacy($0) }
        return ordered(accounts, by: store.object(forKey: orderKey) as? String ?? "")
    }

    static func ordered(_ accounts: [Account], by raw: String) -> [Account] {
        let stored = raw.split(separator: ",").map { AccountID(rawValue: String($0)) }
        let byID = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var placed = Set<AccountID>()
        let leading = stored.compactMap { id -> Account? in
            guard let account = byID[id], placed.insert(id).inserted else { return nil }
            return account
        }
        return leading + accounts.filter { !placed.contains($0.id) }
    }

    static func orderRaw(_ ids: [AccountID]) -> String {
        ids.map(\.rawValue).joined(separator: ",")
    }
}
