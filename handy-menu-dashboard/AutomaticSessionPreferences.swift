import Foundation

enum AutomaticSessionPreferences {
    static let accountsKey = "automaticSessionUpdateProviders"

    static func accounts(in store: any PreferenceStoring) -> Set<AccountID> {
        let rawValues = store.object(forKey: accountsKey) as? [String] ?? []
        return Set(rawValues.map(AccountID.init(rawValue:)))
    }

    static func setAccounts(_ accounts: Set<AccountID>, in store: any PreferenceStoring) {
        let legacy = Provider.allCases.map(AccountID.legacy).filter { accounts.contains($0) }
        let others = accounts.filter { !$0.isLegacy }.map(\.rawValue).sorted()
        store.set(legacy.map(\.rawValue) + others, forKey: accountsKey)
    }

    static func profile(for browser: Browser, account: AccountID? = nil, in store: any PreferenceStoring) -> URL? {
        if let bookmark = store.object(forKey: bookmarkKey(browser, account)) as? Data {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope, .withoutUI],
                bookmarkDataIsStale: &isStale
            ) {
                return url
            }
        }
        guard let path = store.object(forKey: profileKey(browser, account)) as? String else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func setProfile(_ profile: URL?, for browser: Browser, account: AccountID? = nil, in store: any PreferenceStoring) {
        store.set(profile?.path, forKey: profileKey(browser, account))
        let bookmark = try? profile?.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
        store.set(bookmark, forKey: bookmarkKey(browser, account))
    }

    static func removeProfiles(for account: AccountID, in store: any PreferenceStoring) {
        for browser in Browser.allCases {
            store.set(nil, forKey: profileKey(browser, account))
            store.set(nil, forKey: bookmarkKey(browser, account))
        }
    }

    static func profileKey(_ browser: Browser, _ account: AccountID?) -> String {
        "automaticSessionProfile.\(browser.rawValue).\(account?.rawValue ?? "selected")"
    }

    static func bookmarkKey(_ browser: Browser, _ account: AccountID?) -> String {
        "automaticSessionProfileBookmark.\(browser.rawValue).\(account?.rawValue ?? "selected")"
    }
}
