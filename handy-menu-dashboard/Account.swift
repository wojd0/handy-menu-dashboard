import CryptoKit
import Foundation
import Observation

nonisolated struct AccountID: RawRepresentable, Hashable, Codable, Sendable, Identifiable, CustomStringConvertible {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static func legacy(_ provider: Provider) -> AccountID {
        AccountID(rawValue: provider.rawValue)
    }

    static func make(for provider: Provider, uuid: UUID = UUID()) -> AccountID {
        AccountID(rawValue: "\(provider.rawValue)-\(uuid.uuidString.lowercased())")
    }

    var id: String { rawValue }

    var description: String { rawValue }

    var isLegacy: Bool { Provider(rawValue: rawValue) != nil }

    var provider: Provider? {
        Provider(rawValue: rawValue) ?? rawValue.split(separator: "-", maxSplits: 1).first.flatMap {
            Provider(rawValue: String($0))
        }
    }

    var enabledKey: String { "\(rawValue)Enabled" }

    var displayModeKey: String { "\(rawValue)MenuBarShowPercent" }

    var hiddenUsageBarsKey: String { "\(rawValue)HiddenUsageBars" }

    var claudeUsagePoolKey: String { scoped(ProviderPreferences.claudeUsagePoolKey) }

    var antigravityUsagePoolKey: String { scoped(ProviderPreferences.antigravityUsagePoolKey) }

    var antigravityPoolRangeKey: String { scoped(ProviderPreferences.antigravityPoolRangeKey) }

    func preferenceKeys(for provider: Provider) -> [String] {
        let shared = [enabledKey, displayModeKey, hiddenUsageBarsKey]
        switch provider {
        case .claude: return shared + [claudeUsagePoolKey]
        case .antigravity: return shared + [antigravityUsagePoolKey, antigravityPoolRangeKey]
        case .cursor, .copilot, .chatgpt: return shared
        }
    }

    func keychainKey(for provider: Provider) -> KeychainKey {
        isLegacy ? provider.keychainKey : KeychainKey(rawValue: "com.wojd0.dashboard.\(rawValue)Cookies")
    }

    var dataStoreIdentifier: UUID? {
        guard !isLegacy else { return nil }
        if let suffix = rawValue.split(separator: "-", maxSplits: 1).last, let uuid = UUID(uuidString: String(suffix)) {
            return uuid
        }
        let digest = Array(SHA256.hash(data: Data(rawValue.utf8)))
        return UUID(uuid: (
            digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        ))
    }

    private func scoped(_ key: String) -> String {
        isLegacy ? key : "\(key).\(rawValue)"
    }
}

@Observable
final class Account: Identifiable {
    let id: AccountID
    let provider: Provider
    var name: String
    var color: AccountColor
    var isDraft: Bool
    var loginSource: AccountLoginSource?

    init(
        id: AccountID,
        provider: Provider,
        name: String,
        color: AccountColor,
        isDraft: Bool = false,
        loginSource: AccountLoginSource? = nil
    ) {
        self.id = id
        self.provider = provider
        self.name = name
        self.color = color
        self.isDraft = isDraft
        self.loginSource = loginSource
    }

    static func legacy(_ provider: Provider) -> Account {
        Account(id: .legacy(provider), provider: provider, name: provider.displayName, color: .providerDefault(provider))
    }
}

enum AccountLoginStatus: Equatable {
    case loggedIn
    case notLoggedInYet
    case outdated

    func title(source: AccountLoginSource?) -> String {
        switch (self, source) {
        case (.notLoggedInYet, _): "Not logged in yet"
        case (.loggedIn, .browser(let browser)): "Logged in using cookies from \(browser.displayName)"
        case (.loggedIn, .webView): "Logged in using this app"
        case (.loggedIn, nil): "Logged in"
        case (.outdated, .browser(let browser)): "Outdated login from \(browser.displayName)"
        case (.outdated, .webView): "Outdated login from this app"
        case (.outdated, nil): "Outdated login"
        }
    }
}

nonisolated enum AccountLoginSource: Equatable, Sendable {
    case browser(Browser)
    case webView

    private static let browserPrefix = "browser:"
    private static let webViewValue = "webView"

    init?(storageValue: String) {
        if storageValue == Self.webViewValue {
            self = .webView
        } else if storageValue.hasPrefix(Self.browserPrefix),
                  let browser = Browser(rawValue: String(storageValue.dropFirst(Self.browserPrefix.count))) {
            self = .browser(browser)
        } else {
            return nil
        }
    }

    var storageValue: String {
        switch self {
        case .browser(let browser): "\(Self.browserPrefix)\(browser.rawValue)"
        case .webView: Self.webViewValue
        }
    }
}

enum AccountNameError: Error, Equatable {
    case empty
    case duplicate
    case unknownAccount

    var message: String {
        switch self {
        case .empty: "Enter a name."
        case .duplicate: "Another account uses this name."
        case .unknownAccount: "This account does not exist."
        }
    }
}

nonisolated enum AccountName {
    static func defaultName(for provider: Provider, existing: [String]) -> String {
        let base = provider.displayName
        let taken = Set(existing.map(normalized))
        guard taken.contains(normalized(base)) else { return base }
        var index = 2
        while taken.contains(normalized("\(base) \(index)")) {
            index += 1
        }
        return "\(base) \(index)"
    }

    static func validated(_ name: String, among others: [String]) -> Result<String, AccountNameError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        let key = normalized(trimmed)
        guard !others.contains(where: { normalized($0) == key }) else { return .failure(.duplicate) }
        return .success(trimmed)
    }

    private static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
