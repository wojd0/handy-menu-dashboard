import Foundation

protocol PreferenceStoring {
    func object(forKey defaultName: String) -> Any?
    func set(_ value: Any?, forKey defaultName: String)
}

extension UserDefaults: PreferenceStoring {}

final class EphemeralPreferenceStore: PreferenceStoring {
    private var storage: [String: Any] = [:]

    func object(forKey defaultName: String) -> Any? {
        storage[defaultName]
    }

    func set(_ value: Any?, forKey defaultName: String) {
        storage[defaultName] = value
    }
}

enum ProviderPreferences {
    nonisolated static let claudeUsagePoolKey = "claudeMenuBarBaseline"
    nonisolated static let antigravityUsagePoolKey = "antigravityMenuBarUsagePool"
    nonisolated static let antigravityPoolRangeKey = "antigravityMenuBarPoolRange"

    static func isEnabled(_ account: AccountID, in store: any PreferenceStoring) -> Bool {
        (store.object(forKey: account.enabledKey) as? Bool) ?? false
    }

    static func hasEnabledChoice(_ account: AccountID, in store: any PreferenceStoring) -> Bool {
        store.object(forKey: account.enabledKey) is Bool
    }

    static func setEnabled(_ value: Bool, for account: AccountID, in store: any PreferenceStoring) {
        store.set(value, forKey: account.enabledKey)
    }

    static func displayMode(for account: AccountID, in store: any PreferenceStoring) -> MenuBarDisplayMode {
        let stored = store.object(forKey: account.displayModeKey)
        if let rawValue = stored as? String, let mode = MenuBarDisplayMode(rawValue: rawValue) {
            return mode
        }
        if let showedPercent = stored as? Bool {
            return showedPercent ? .percentUsed : .monetary
        }
        return .monetary
    }

    static func setDisplayMode(
        _ value: MenuBarDisplayMode,
        for account: AccountID,
        in store: any PreferenceStoring
    ) {
        store.set(value.rawValue, forKey: account.displayModeKey)
    }

    static func hiddenUsageBars(for account: AccountID, in store: any PreferenceStoring) -> Set<String> {
        Set((store.object(forKey: account.hiddenUsageBarsKey) as? [String]) ?? [])
    }

    static func setHiddenUsageBars(_ value: Set<String>, for account: AccountID, in store: any PreferenceStoring) {
        store.set(value.isEmpty ? nil : value.sorted(), forKey: account.hiddenUsageBarsKey)
    }

    static func claudeUsagePool(for account: AccountID, in store: any PreferenceStoring) -> ClaudeUsagePool {
        guard let rawValue = store.object(forKey: account.claudeUsagePoolKey) as? String,
              let usagePool = ClaudeUsagePool(rawValue: rawValue) else {
            return .usageLimit
        }
        return usagePool
    }

    static func setClaudeUsagePool(_ value: ClaudeUsagePool, for account: AccountID, in store: any PreferenceStoring) {
        store.set(value.rawValue, forKey: account.claudeUsagePoolKey)
    }

    static func antigravityUsagePool(for account: AccountID, in store: any PreferenceStoring) -> AntigravityUsagePool {
        guard let stored = store.object(forKey: account.antigravityUsagePoolKey) as? [String: Any],
              let name = stored["name"] as? String,
              let windowIDs = stored["windowIDs"] as? [String] else {
            return .mostUsed
        }
        return .group(name: name, windowIDs: windowIDs)
    }

    static func setAntigravityUsagePool(_ value: AntigravityUsagePool, for account: AccountID, in store: any PreferenceStoring) {
        switch value {
        case .mostUsed:
            store.set(nil, forKey: account.antigravityUsagePoolKey)
        case .group(let name, let windowIDs):
            store.set(["name": name, "windowIDs": windowIDs], forKey: account.antigravityUsagePoolKey)
        }
    }

    static func antigravityPoolRange(for account: AccountID, in store: any PreferenceStoring) -> AntigravityPoolRange {
        guard let period = store.object(forKey: account.antigravityPoolRangeKey) as? String else { return .mostUsed }
        return .period(period)
    }

    static func setAntigravityPoolRange(_ value: AntigravityPoolRange, for account: AccountID, in store: any PreferenceStoring) {
        switch value {
        case .mostUsed:
            store.set(nil, forKey: account.antigravityPoolRangeKey)
        case .period(let period):
            store.set(period, forKey: account.antigravityPoolRangeKey)
        }
    }

    static func removeAll(for account: AccountID, provider: Provider, in store: any PreferenceStoring) {
        for key in account.preferenceKeys(for: provider) {
            store.set(nil, forKey: key)
        }
    }
}
