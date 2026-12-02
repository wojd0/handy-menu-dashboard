import WebKit

enum WebAuthSession {
    static func dataStore(for account: AccountID) -> WKWebsiteDataStore {
        guard let identifier = account.dataStoreIdentifier else { return .default() }
        return WKWebsiteDataStore(forIdentifier: identifier)
    }

    static func makeConfiguration(for account: AccountID) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore(for: account)
        return configuration
    }

    static func clearAllWebsiteData(for account: AccountID) async {
        await clearAllWebsiteData(in: dataStore(for: account))
    }

    static func removeWebsiteData(for account: AccountID, defaultStore: WKWebsiteDataStore = .default()) async {
        guard let identifier = account.dataStoreIdentifier else {
            guard let provider = account.provider else { return }
            await clearWebsiteData(matching: provider.harvest.websiteDataDomains, in: defaultStore)
            return
        }
        await clearAllWebsiteData(for: account)
        try? await WKWebsiteDataStore.remove(forIdentifier: identifier)
    }

    static func clearAllWebsiteData(in store: WKWebsiteDataStore) async {
        await withCheckedContinuation { continuation in
            store.removeData(
                ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                modifiedSince: .distantPast
            ) {
                continuation.resume()
            }
        }
    }

    static func clearWebsiteData(matching domains: [String], in store: WKWebsiteDataStore) async {
        await withCheckedContinuation { continuation in
            clearWebsiteData(matching: domains, in: store) {
                continuation.resume()
            }
        }
    }

    static func clearWebsiteData(
        matching domains: [String],
        in store: WKWebsiteDataStore,
        completion: @escaping () -> Void
    ) {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.fetchDataRecords(ofTypes: types) { records in
            let matching = records.filter { record in
                domains.contains { domain in
                    record.displayName.localizedCaseInsensitiveContains(domain)
                }
            }
            guard !matching.isEmpty else {
                completion()
                return
            }
            store.removeData(ofTypes: types, for: matching, completionHandler: completion)
        }
    }
}
