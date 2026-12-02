import Foundation
import Observation

@Observable
final class ServiceSet {
    private(set) var accounts: [Account] = []
    let sessionUpdates: SessionUpdateCoordinator

    @ObservationIgnored private var registered: [AccountID: any UsageDisplaying] = [:]
    @ObservationIgnored private var drafts: [AccountID: any UsageDisplaying] = [:]
    @ObservationIgnored private let keychain: any KeychainStoring
    @ObservationIgnored private let dataLoader: UsageDataLoader
    @ObservationIgnored private let autoRefresh: Bool
    @ObservationIgnored private let preferences: any PreferenceStoring
    @ObservationIgnored private let removeWebsiteData: @MainActor (AccountID) async -> Void

    init(
        keychain: any KeychainStoring = KeychainStore(),
        dataLoader: @escaping UsageDataLoader = DefaultDataLoader.live,
        autoRefresh: Bool = true,
        preferences: any PreferenceStoring = UserDefaults.standard,
        browserReader: any BrowserCookieReading = LiveBrowserCookieReader(),
        notifier: (any SessionUpdateNotifying)? = nil,
        removeWebsiteData: @escaping @MainActor (AccountID) async -> Void = { await WebAuthSession.removeWebsiteData(for: $0) }
    ) {
        self.keychain = keychain
        self.dataLoader = dataLoader
        self.autoRefresh = autoRefresh
        self.preferences = preferences
        self.removeWebsiteData = removeWebsiteData

        let owner = WeakServiceSet()
        sessionUpdates = SessionUpdateCoordinator(
            resolve: { owner.value?.service(for: $0) },
            order: { owner.value?.accounts.map(\.id) ?? [] },
            reader: browserReader,
            notifier: notifier ?? UserNotificationsNotifier(),
            preferences: preferences,
            observe: autoRefresh,
            onLogin: { owner.value?.setLoginSource($1, for: $0) }
        )
        owner.value = self

        let loaded = AccountStore.load(from: preferences, keychain: keychain)
        for account in loaded {
            registered[account.id] = makeService(for: account, autoRefresh: autoRefresh)
        }
        accounts = loaded
        sessionUpdates.start()
    }

    subscript(id: AccountID) -> (any UsageDisplaying)? {
        registered[id]
    }

    var services: [any UsageDisplaying] {
        accounts.compactMap { registered[$0.id] }
    }

    func service(for id: AccountID) -> (any UsageDisplaying)? {
        registered[id] ?? drafts[id]
    }

    func loginStatus(for id: AccountID) -> AccountLoginStatus {
        guard let service = registered[id] else { return .notLoggedInYet }
        return service.isAuthenticated ? .loggedIn : .outdated
    }

    func accounts(for provider: Provider) -> [Account] {
        accounts.filter { $0.provider == provider }
    }

    func defaultName(for provider: Provider) -> String {
        AccountName.defaultName(for: provider, existing: accounts.map(\.name))
    }

    func makeDraft(for provider: Provider) -> any UsageDisplaying {
        let account = Account(
            id: .make(for: provider),
            provider: provider,
            name: defaultName(for: provider),
            color: AccountColor.assign(for: provider, used: accounts.map(\.color)),
            isDraft: true
        )
        let service = makeService(for: account, autoRefresh: autoRefresh)
        drafts[account.id] = service
        return service
    }

    @discardableResult
    func register(_ draft: AccountID, name: String) -> Result<Account, AccountNameError> {
        guard let service = drafts[draft] else { return .failure(.unknownAccount) }
        switch AccountName.validated(name, among: accounts.map(\.name)) {
        case .failure(let error):
            return .failure(error)
        case .success(let validName):
            let account = service.account
            account.name = validName
            if accounts.contains(where: { $0.color == account.color }) {
                account.color = AccountColor.assign(for: account.provider, used: accounts.map(\.color))
            }
            account.isDraft = false
            drafts[draft] = nil
            registered[draft] = service
            accounts.append(account)
            save()
            sessionUpdates.refreshPending()
            return .success(account)
        }
    }

    @discardableResult
    func completeLogin(_ id: AccountID, name: String) -> Result<Account, AccountNameError> {
        if drafts[id] != nil {
            return register(id, name: name)
        }
        guard let account = registered[id]?.account else { return .failure(.unknownAccount) }
        return rename(id, to: name).map { _ in account }
    }

    func discard(_ draft: AccountID) async {
        guard let service = drafts.removeValue(forKey: draft) else { return }
        await erase(service)
    }

    func discardDrafts() async {
        for draft in Array(drafts.keys) {
            await discard(draft)
        }
    }

    func remove(_ id: AccountID) async {
        guard let service = registered.removeValue(forKey: id) else { return }
        accounts.removeAll { $0.id == id }
        save()
        await erase(service)
    }

    @discardableResult
    func move(_ moved: AccountID, onto target: AccountID, after: Bool) -> Bool {
        guard moved != target, let account = accounts.first(where: { $0.id == moved }) else { return false }
        var order = accounts
        order.removeAll { $0.id == moved }
        guard let targetIndex = order.firstIndex(where: { $0.id == target }) else { return false }
        order.insert(account, at: after ? targetIndex + 1 : targetIndex)
        accounts = order
        save()
        return true
    }

    @discardableResult
    func rename(_ id: AccountID, to name: String) -> Result<String, AccountNameError> {
        guard let account = service(for: id)?.account else { return .failure(.unknownAccount) }
        let others = accounts.filter { $0.id != id }.map(\.name)
        let validated = AccountName.validated(name, among: others)
        if case .success(let validName) = validated {
            account.name = validName
            if !account.isDraft { save() }
        }
        return validated
    }

    func validateName(_ name: String, for id: AccountID) -> Result<String, AccountNameError> {
        AccountName.validated(name, among: accounts.filter { $0.id != id }.map(\.name))
    }

    func setColor(_ color: AccountColor, for id: AccountID) {
        guard let account = service(for: id)?.account else { return }
        account.color = color
        if !account.isDraft { save() }
    }

    func setLoginSource(_ source: AccountLoginSource, for id: AccountID) {
        guard let account = service(for: id)?.account else { return }
        account.loginSource = source
        if !account.isDraft { save() }
    }

    func refreshAll() async {
        await withTaskGroup(of: Void.self) { group in
            for service in services {
                group.addTask { await service.refresh() }
            }
        }
    }

    private func erase(_ service: any UsageDisplaying) async {
        let account = service.account
        service.isEnabled = false
        sessionUpdates.forget(account.id)
        keychain.delete(key: account.id.keychainKey(for: account.provider))
        ProviderPreferences.removeAll(for: account.id, provider: account.provider, in: preferences)
        await removeWebsiteData(account.id)
        sessionUpdates.refreshPending()
    }

    private func save() {
        AccountStore.save(accounts, to: preferences)
    }

    private func makeService(for account: Account, autoRefresh: Bool) -> any UsageDisplaying {
        switch account.provider {
        case .cursor:
            CursorService(account: account, keychain: keychain, dataLoader: dataLoader, autoRefresh: autoRefresh, preferences: preferences)
        case .copilot:
            CopilotService(account: account, keychain: keychain, dataLoader: dataLoader, autoRefresh: autoRefresh, preferences: preferences)
        case .claude:
            ClaudeService(account: account, keychain: keychain, dataLoader: dataLoader, autoRefresh: autoRefresh, preferences: preferences)
        case .chatgpt:
            ChatGPTService(account: account, keychain: keychain, dataLoader: dataLoader, autoRefresh: autoRefresh, preferences: preferences)
        case .antigravity:
            AntigravityService(
                account: account,
                keychain: keychain,
                dataLoader: dataLoader,
                autoRefresh: autoRefresh,
                preferences: preferences
            )
        }
    }
}

@MainActor
private final class WeakServiceSet {
    weak var value: ServiceSet?
}
