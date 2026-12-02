import Foundation
import Observation

@MainActor
@Observable
final class SessionUpdateCoordinator {
    enum HarvestResult: Equatable {
        case updated
        case notSignedInBrowser
        case rejected(String)
        case accessDenied
        case keyDenied
        case failed(String)
    }

    enum Phase: Equatable {
        case idle
        case harvesting
        case finished([AccountID: HarvestResult])
    }

    struct ConsentRequest: Identifiable {
        let id = UUID()
        let accounts: [AccountID]?
        let loginAccount: AccountID?
    }

    private(set) var pending: [AccountID] = []
    private(set) var phase: Phase = .idle
    private(set) var isAutomaticallyUpdating = false
    private(set) var autoRenewAccounts: Set<AccountID>
    var consentRequest: ConsentRequest?
    var source: BrowserCookieSource {
        didSet { source.save(to: preferences) }
    }

    @ObservationIgnored private let resolve: @MainActor (AccountID) -> (any UsageDisplaying)?
    @ObservationIgnored private let order: @MainActor () -> [AccountID]
    @ObservationIgnored private let reader: any BrowserCookieReading
    @ObservationIgnored private let notifier: any SessionUpdateNotifying
    @ObservationIgnored private let preferences: any PreferenceStoring
    @ObservationIgnored private let defaultBrowser: @MainActor () -> Browser?
    @ObservationIgnored private let automaticallyRefresh: Bool
    @ObservationIgnored private let onLogin: @MainActor (AccountID, AccountLoginSource) -> Void
    @ObservationIgnored private let refreshLoop = RefreshLoop()
    @ObservationIgnored private var notified: Set<AccountID> = []
    @ObservationIgnored private var isStarted = false

    init(
        resolve: @escaping @MainActor (AccountID) -> (any UsageDisplaying)?,
        order: @escaping @MainActor () -> [AccountID],
        reader: any BrowserCookieReading,
        notifier: any SessionUpdateNotifying,
        preferences: any PreferenceStoring,
        defaultBrowser: @escaping @MainActor () -> Browser? = DefaultBrowser.current,
        observe: Bool = true,
        onLogin: @escaping @MainActor (AccountID, AccountLoginSource) -> Void = { _, _ in }
    ) {
        self.resolve = resolve
        self.order = order
        self.reader = reader
        self.notifier = notifier
        self.preferences = preferences
        self.defaultBrowser = defaultBrowser
        automaticallyRefresh = observe
        self.onLogin = onLogin
        autoRenewAccounts = AutomaticSessionPreferences.accounts(in: preferences)
        source = BrowserCookieSource.load(from: preferences)
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        pending = computePending()
        notified = Set(pending.filter { !canAutomaticallyRenew($0) })
        if automaticallyRefresh {
            observePending()
            refreshLoop.start { [weak self] in
                await self?.renewAutomatically()
            }
        }
    }

    var isHarvesting: Bool { phase == .harvesting || isAutomaticallyUpdating }

    var hasAutoRenewApprovals: Bool { !autoRenewAccounts.isEmpty }

    func enableAutoRenew(_ accounts: [AccountID], profile: URL? = nil) {
        guard !accounts.isEmpty else { return }
        autoRenewAccounts.formUnion(accounts)
        AutomaticSessionPreferences.setAccounts(autoRenewAccounts, in: preferences)
        if let browser = resolvedBrowser {
            AutomaticSessionPreferences.setProfile(profile, for: browser, in: preferences)
            for account in accounts {
                AutomaticSessionPreferences.setProfile(profile, for: browser, account: account, in: preferences)
            }
        }
    }

    func forget(_ account: AccountID) {
        autoRenewAccounts.remove(account)
        AutomaticSessionPreferences.setAccounts(autoRenewAccounts, in: preferences)
        AutomaticSessionPreferences.removeProfiles(for: account, in: preferences)
        notified.remove(account)
        refreshPending()
    }

    func savedProfile(for browser: Browser, account: AccountID? = nil) -> URL? {
        AutomaticSessionPreferences.profile(for: browser, account: account, in: preferences)
    }

    func requestConsent(for accounts: [AccountID]? = nil) {
        let targets = accounts ?? pending
        guard !isHarvesting, !targets.isEmpty else { return }
        skip()
        consentRequest = ConsentRequest(accounts: accounts, loginAccount: targets.count == 1 ? targets.first : nil)
    }

    var resolvedBrowser: Browser? {
        source.resolved(defaultBrowser: defaultBrowser)
    }

    var onNotificationOpened: (() -> Void)? {
        get { notifier.onOpen }
        set { notifier.onOpen = newValue }
    }

    func refreshPending() {
        reconcile(with: computePending())
    }

    func approve(_ accounts: [AccountID], profile: URL? = nil) async {
        guard !isHarvesting else { return }
        let targets = accounts.isEmpty ? pending : accounts
        guard !targets.isEmpty else {
            phase = .finished([:])
            return
        }

        phase = .harvesting

        guard let browser = resolvedBrowser else {
            phase = .finished(targets.reduce(into: [:]) { $0[$1] = .failed("No browser selected") })
            return
        }

        let filters = targets.compactMap { resolve($0)?.provider.harvest.domainMatch }
        let cookies: [BrowserCookie]
        do {
            cookies = try await reader.cookies(from: browser, profile: profile, matching: filters)
        } catch {
            phase = .finished(targets.reduce(into: [:]) { $0[$1] = Self.result(for: error) })
            return
        }

        let results = await adoptEach(cookies.httpCookies, for: targets, source: .browser(browser))
        enableAutoRenew(targets.filter { results[$0] == .updated }, profile: profile)
    }

    func adopt(_ cookies: [HTTPCookie], for accounts: [AccountID], from browser: Browser) async {
        guard !isHarvesting else { return }
        phase = .harvesting
        await adoptEach(cookies, for: accounts, source: .browser(browser))
    }

    func skip() {
        guard phase != .harvesting else { return }
        phase = .idle
    }

    func renewAutomatically() async {
        guard !isHarvesting else { return }
        let targets = computePending().filter { canAutomaticallyRenew($0) }
        guard !targets.isEmpty else { return }

        isAutomaticallyUpdating = true
        defer { isAutomaticallyUpdating = false }
        let selectedSource = source
        guard let browser = resolvedBrowser else {
            notifyIfNeeded(computePending())
            return
        }
        let groups = Dictionary(grouping: targets) { savedProfile(for: browser, account: $0) }
        for (profile, accounts) in groups {
            guard !Task.isCancelled, source == selectedSource else { break }
            await renew(accounts, from: browser, profile: profile, selectedSource: selectedSource)
        }
        refreshPending()
        notifyIfNeeded(pending)
    }

    private func renew(_ accounts: [AccountID], from browser: Browser, profile: URL?, selectedSource: BrowserCookieSource) async {
        let targets = accounts.filter { canAutomaticallyRenew($0) && computePending().contains($0) }
        guard !targets.isEmpty else { return }
        let scoped = profile?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { profile?.stopAccessingSecurityScopedResource() } }

        do {
            let cookies = try await reader.cookies(
                from: browser,
                profile: profile,
                matching: targets.compactMap { resolve($0)?.provider.harvest.domainMatch },
                allowUserInteraction: false
            )
            for account in targets {
                guard !Task.isCancelled, source == selectedSource,
                      canAutomaticallyRenew(account), computePending().contains(account),
                      let service = resolve(account) else { continue }
                let harvest = service.provider.harvest
                guard let sessionCookies = harvest.sessionCookies(from: cookies.httpCookies), !sessionCookies.isEmpty else { continue }
                let outcome = await service.adoptBrowserCookies(sessionCookies, ifAllowed: {
                    !Task.isCancelled && self.source == selectedSource && self.resolvedBrowser == browser
                        && self.canAutomaticallyRenew(account) && self.computePending().contains(account)
                })
                if outcome == .authenticated { onLogin(account, .browser(browser)) }
            }
        } catch {
            // Keep the session pending so the user can use the existing import or sign-in flow.
        }
    }

    private func canAutomaticallyRenew(_ account: AccountID) -> Bool {
        autoRenewAccounts.contains(account) && order().contains(account) && resolve(account)?.isEnabled == true
    }

    @discardableResult
    private func adoptEach(
        _ cookies: [HTTPCookie],
        for accounts: [AccountID],
        source: AccountLoginSource
    ) async -> [AccountID: HarvestResult] {
        var results: [AccountID: HarvestResult] = [:]
        for account in accounts {
            guard let service = resolve(account) else {
                results[account] = .failed("Account not found")
                continue
            }
            let harvest = service.provider.harvest
            guard let sessionCookies = harvest.sessionCookies(from: cookies), !sessionCookies.isEmpty else {
                results[account] = .notSignedInBrowser
                continue
            }
            let result = Self.result(for: await service.adoptBrowserCookies(sessionCookies))
            results[account] = result
            if result == .updated { onLogin(account, source) }
        }
        phase = .finished(results)
        refreshPending()
        return results
    }

    private func computePending() -> [AccountID] {
        order().filter { account in
            guard let service = resolve(account) else { return false }
            return service.isEnabled && !service.isAuthenticated
        }
    }

    private func observePending() {
        let snapshot = withObservationTracking {
            computePending()
        } onChange: { [weak self] in
            guard let self else { return }
            Task { @MainActor [self] in self.pendingDidChange() }
        }
        reconcile(with: snapshot)
    }

    private func pendingDidChange() {
        observePending()
    }

    private func reconcile(with next: [AccountID]) {
        let previous = Set(pending)
        let current = Set(next)
        pending = next

        notified.formIntersection(current)

        if current.isEmpty {
            Task { await notifier.clear() }
            return
        }

        let newlyPending = current.subtracting(notified).subtracting(previous)
        if !newlyPending.isEmpty {
            let manual = next.filter { !canAutomaticallyRenew($0) }
            notifyIfNeeded(manual)
            if automaticallyRefresh && !isHarvesting && next.contains(where: canAutomaticallyRenew) {
                Task { [weak self] in await self?.renewAutomatically() }
            }
        }
    }

    private func notifyIfNeeded(_ accounts: [AccountID]) {
        guard accounts.contains(where: { !notified.contains($0) }) else { return }
        notified.formUnion(accounts)
        let named = accounts.compactMap { resolve($0)?.account }
        Task { await notifier.notify(pending: named) }
    }

    private static func result(for outcome: LoginOutcome) -> HarvestResult {
        switch outcome {
        case .authenticated: .updated
        case .staleSession: .rejected("Session expired")
        case .failure(let message): .rejected(message)
        }
    }

    private static func result(for error: BrowserCookieError) -> HarvestResult {
        switch error {
        case .accessDenied: .accessDenied
        case .keyDenied: .keyDenied
        case .notInstalled: .failed("Browser not found")
        case .noProfile: .failed("No browser profile found")
        case .keyUnavailable: .failed("Could not read the browser encryption key")
        case .unreadable: .failed("Could not read the browser cookie store")
        }
    }
}
