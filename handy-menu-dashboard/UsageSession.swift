import Foundation
import Observation

@Observable
final class UsageSession {
    let account: Account
    var provider: Provider { account.provider }
    var accountID: AccountID { account.id }

    var isLoading = false
    var isAuthenticated = false
    var errorMessage: String?

    @ObservationIgnored private(set) var cookieHeader: String?
    @ObservationIgnored private let keychain: any KeychainStoring
    @ObservationIgnored private let preferences: any PreferenceStoring

    private var storedEnabled: Bool
    private var storedDisplayMode: MenuBarDisplayMode
    private var storedHiddenUsageBars: Set<String>

    init(
        account: Account,
        keychain: any KeychainStoring,
        preferences: any PreferenceStoring = UserDefaults.standard
    ) {
        self.account = account
        self.keychain = keychain
        self.preferences = preferences
        storedEnabled = ProviderPreferences.isEnabled(account.id, in: preferences)
        storedDisplayMode = ProviderPreferences.displayMode(for: account.id, in: preferences)
        storedHiddenUsageBars = ProviderPreferences.hiddenUsageBars(for: account.id, in: preferences)
    }

    convenience init(
        provider: Provider,
        keychain: any KeychainStoring,
        preferences: any PreferenceStoring = UserDefaults.standard
    ) {
        self.init(account: .legacy(provider), keychain: keychain, preferences: preferences)
    }

    var keychainKey: KeychainKey { account.id.keychainKey(for: provider) }

    var isEnabled: Bool {
        get { storedEnabled }
        set {
            storedEnabled = newValue
            ProviderPreferences.setEnabled(newValue, for: account.id, in: preferences)
        }
    }

    var menuBarDisplayMode: MenuBarDisplayMode {
        get { storedDisplayMode }
        set {
            storedDisplayMode = newValue
            ProviderPreferences.setDisplayMode(newValue, for: account.id, in: preferences)
        }
    }

    var hiddenUsageBars: Set<String> {
        get { storedHiddenUsageBars }
        set {
            storedHiddenUsageBars = newValue
            ProviderPreferences.setHiddenUsageBars(newValue, for: account.id, in: preferences)
        }
    }

    var isActive: Bool { isAuthenticated && isEnabled }

    var refreshesOnTick: Bool { !account.isDraft && isEnabled && !(cookieHeader ?? "").isEmpty }

    func loadStoredCredential() {
        guard let header = keychain.loadString(key: keychainKey), !header.isEmpty else { return }
        if !ProviderPreferences.hasEnabledChoice(account.id, in: preferences) {
            isEnabled = true
        }
        adopt(header)
    }

    func adopt(_ header: String) {
        cookieHeader = header
        isAuthenticated = true
    }

    func persist(_ header: String) {
        keychain.saveString(key: keychainKey, value: header)
        isEnabled = true
        adopt(header)
    }

    func discardCredential() {
        keychain.delete(key: keychainKey)
        cookieHeader = nil
        isAuthenticated = false
    }

    func isCurrent(_ header: String) -> Bool {
        cookieHeader == header
    }

    func absorb(_ kind: UsageFailure.Kind) {
        let outcome = SessionTransition.apply(
            UsageFailure(kind: kind, provider: provider),
            to: SessionState(isAuthenticated: isAuthenticated, errorMessage: errorMessage)
        )
        isAuthenticated = outcome.state.isAuthenticated
        errorMessage = outcome.state.errorMessage
        if outcome.discardsCredential {
            discardCredential()
        }
    }

    func run<T>(
        load: (String) async throws -> T,
        apply: (T) -> Void,
        unexpected: String
    ) async {
        guard let cookieHeader, !cookieHeader.isEmpty else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let payload = try await load(cookieHeader)
            guard isCurrent(cookieHeader) else { return }
            isAuthenticated = true
            apply(payload)
        } catch let kind as UsageFailure.Kind {
            guard isCurrent(cookieHeader) else { return }
            absorb(kind)
        } catch {
            guard isCurrent(cookieHeader) else { return }
            errorMessage = unexpected
        }
    }
}
