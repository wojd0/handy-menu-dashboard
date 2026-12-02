import AppKit
import Foundation
import Testing
@testable import handy_menu_dashboard

@MainActor
@Suite("Accounts")
struct AccountTests {
    @Test func legacyAccountKeysMatchTheKeysShippedBeforeAccounts() {
        let ids = Provider.allCases.map(AccountID.legacy)

        #expect(ids.map(\.rawValue) == ["cursor", "copilot", "claude", "chatgpt", "antigravity"])
        #expect(ids.map(\.enabledKey) == Provider.allCases.map(\.enabledKey))
        #expect(ids.map(\.displayModeKey) == Provider.allCases.map(\.displayModeKey))
        #expect(ids.map(\.hiddenUsageBarsKey) == [
            "cursorHiddenUsageBars",
            "copilotHiddenUsageBars",
            "claudeHiddenUsageBars",
            "chatgptHiddenUsageBars",
            "antigravityHiddenUsageBars"
        ])
        #expect(AccountID.claude.claudeUsagePoolKey == "claudeMenuBarBaseline")
        #expect(AccountID.antigravity.antigravityUsagePoolKey == "antigravityMenuBarUsagePool")
        #expect(AccountID.antigravity.antigravityPoolRangeKey == "antigravityMenuBarPoolRange")
    }

    @Test func legacyKeychainKeysAreUnchanged() {
        let keys = Provider.allCases.map { AccountID.legacy($0).keychainKey(for: $0).rawValue }

        #expect(keys == [
            "com.wojd0.dashboard.cursorCookies",
            "com.wojd0.dashboard.copilotCookies",
            "com.wojd0.dashboard.claudeCookies",
            "com.wojd0.dashboard.chatGPTCookies",
            "com.wojd0.dashboard.antigravityCookies"
        ])
    }

    @Test func legacyAutoRenewValuesAndProfileKeysAreUnchanged() {
        let store = InMemoryPreferenceStore()

        AutomaticSessionPreferences.setAccounts([.claude, .cursor], in: store)

        #expect(store.object(forKey: "automaticSessionUpdateProviders") as? [String] == ["cursor", "claude"])
        #expect(AutomaticSessionPreferences.profileKey(.firefox, .cursor) == "automaticSessionProfile.firefox.cursor")
        #expect(AutomaticSessionPreferences.bookmarkKey(.chrome, nil) == "automaticSessionProfileBookmark.chrome.selected")
    }

    @Test func newAccountKeysUseTheAccountID() throws {
        let uuid = try #require(UUID(uuidString: "11111111-2222-3333-4444-555555555555"))
        let id = AccountID.make(for: .claude, uuid: uuid)

        #expect(id.rawValue == "claude-11111111-2222-3333-4444-555555555555")
        #expect(!id.isLegacy)
        #expect(id.provider == .claude)
        #expect(id.enabledKey == "claude-11111111-2222-3333-4444-555555555555Enabled")
        #expect(id.displayModeKey == "claude-11111111-2222-3333-4444-555555555555MenuBarShowPercent")
        #expect(id.hiddenUsageBarsKey == "claude-11111111-2222-3333-4444-555555555555HiddenUsageBars")
        #expect(id.claudeUsagePoolKey == "claudeMenuBarBaseline.claude-11111111-2222-3333-4444-555555555555")
        #expect(id.antigravityUsagePoolKey == "antigravityMenuBarUsagePool.claude-11111111-2222-3333-4444-555555555555")
        #expect(id.antigravityPoolRangeKey == "antigravityMenuBarPoolRange.claude-11111111-2222-3333-4444-555555555555")
        #expect(id.keychainKey(for: .claude).rawValue == "com.wojd0.dashboard.claude-11111111-2222-3333-4444-555555555555Cookies")
        #expect(id.dataStoreIdentifier == uuid)
        #expect(AccountID.claude.dataStoreIdentifier == nil)
    }

    @Test func aNewAccountDoesNotShareSettingsWithTheLegacyAccount() {
        let store = InMemoryPreferenceStore(["claudeEnabled": true, "claudeMenuBarBaseline": "credit"])
        let account = Account(id: .make(for: .claude), provider: .claude, name: "Claude 2", color: .palette(0))

        let service = ClaudeService(account: account, keychain: InMemoryKeychainStore(), autoRefresh: false, preferences: store)

        #expect(!service.isEnabled)
        #expect(service.usagePool == .usageLimit)
    }

    @Test func migrationCreatesALegacyAccountForEachStoredSession() {
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=1")
        let store = InMemoryPreferenceStore([
            "cursorEnabled": true,
            "copilotEnabled": false,
            "providerOrder": "claude,chatgpt,cursor,copilot,antigravity"
        ])

        let accounts = AccountStore.load(from: store, keychain: keychain)

        #expect(accounts.map(\.id) == [.claude, .cursor])
        #expect(accounts.map(\.name) == ["Claude", "Cursor"])
        #expect(accounts.map(\.color) == [.providerDefault(.claude), .providerDefault(.cursor)])
        #expect(store.object(forKey: "providerOrder") as? String == "claude,cursor")
        #expect((store.object(forKey: AccountStore.accountsKey) as? [[String: String]])?.count == 2)
    }

    @Test func migrationRunsOnlyOnce() {
        let keychain = InMemoryKeychainStore()
        let store = InMemoryPreferenceStore([AccountStore.accountsKey: [[String: String]]()])
        keychain.saveString(key: .cursorCookies, value: "token=1")

        #expect(AccountStore.load(from: store, keychain: keychain).isEmpty)
    }

    @Test func storedAccountsRoundTripInSavedOrder() {
        let store = InMemoryPreferenceStore()
        let custom = Account(id: .make(for: .cursor), provider: .cursor, name: "Work", color: .custom("#123456"))
        AccountStore.save([custom, .legacy(.claude)], to: store)

        let loaded = AccountStore.load(from: store, keychain: InMemoryKeychainStore())

        #expect(loaded.map(\.id) == [custom.id, .claude])
        #expect(loaded.first?.name == "Work")
        #expect(loaded.first?.color == .custom("#123456"))
        #expect(store.object(forKey: "providerOrder") as? String == "\(custom.id.rawValue),claude")
    }

    @Test func defaultNamesTakeTheFirstFreeIndex() {
        #expect(AccountName.defaultName(for: .claude, existing: []) == "Claude")
        #expect(AccountName.defaultName(for: .claude, existing: ["Cursor"]) == "Claude")
        #expect(AccountName.defaultName(for: .claude, existing: ["claude"]) == "Claude 2")
        #expect(AccountName.defaultName(for: .claude, existing: ["Claude", "Claude 2", "Claude 4"]) == "Claude 3")
    }

    @Test func namesAreTrimmedNonEmptyAndUniqueIgnoringCase() {
        #expect(AccountName.validated("  Work  ", among: ["Claude"]) == .success("Work"))
        #expect(AccountName.validated("   ", among: []) == .failure(.empty))
        #expect(AccountName.validated("CLAUDE ", among: ["Claude"]) == .failure(.duplicate))
    }

    @Test func colorAssignmentUsesTheProviderDefaultFirst() {
        #expect(AccountColor.assign(for: .claude, used: [.providerDefault(.cursor)]) == .providerDefault(.claude))
    }

    @Test func colorAssignmentThenUsesTheFirstFreePaletteEntry() {
        let used: [AccountColor] = [.providerDefault(.claude), .palette(0), .custom(AccountColor.palette[1])]

        #expect(AccountColor.assign(for: .claude, used: used) == .palette(2))
    }

    @Test func colorAssignmentFallsBackToADistinctRandomColor() {
        let used: [AccountColor] = [.providerDefault(.claude)] + AccountColor.palette.indices.map(AccountColor.palette)
        var values = [0.0, 0.0, 0.0, 0.5, 0.5, 0.5]

        let assigned = AccountColor.assign(for: .claude, used: used) { values.isEmpty ? 0.3 : values.removeFirst() }

        guard case .custom = assigned else {
            Issue.record("expected a custom color")
            return
        }
        #expect(!used.contains(assigned))
        #expect(used.allSatisfy { $0.distance(to: assigned) >= AccountColor.minimumRandomDistance })
    }

    @Test func colorAssignmentNeverRepeatsAColorInUse() {
        var used: [AccountColor] = []
        for _ in 0..<40 {
            used.append(AccountColor.assign(for: .cursor, used: used))
        }

        #expect(Set(used).count == used.count)
        #expect(Set(used.map { AccountColor.hex(from: $0.nsColor) }).count == used.count)
    }

    @Test func thePaletteHasTwentyDistinctColorsFarFromTheProviderDefaults() {
        let palette = AccountColor.palette.indices.map(AccountColor.palette)
        let defaults = Provider.allCases.map(AccountColor.providerDefault)
        let minimumDistance = 0.2

        #expect(palette.count == 20)
        #expect(Set(AccountColor.palette).count == 20)
        for (index, color) in palette.enumerated() {
            for other in palette[(index + 1)...] {
                #expect(color.distance(to: other) >= minimumDistance, "\(color.storageValue) and \(other.storageValue)")
            }
            for providerColor in defaults {
                #expect(color.distance(to: providerColor) >= minimumDistance, "\(color.storageValue) and \(providerColor.storageValue)")
            }
        }
    }

    @Test func onlyBrightColorsNeedAnOutline() {
        #expect(AccountColor.providerDefault(.chatgpt).needsOutline)
        #expect(!AccountColor.providerDefault(.cursor).needsOutline)
        #expect(!AccountColor.palette(0).needsOutline)
    }

    @Test func colorsRoundTripThroughStorage() {
        let colors: [AccountColor] = [.providerDefault(.copilot), .palette(7), .custom("#A1B2C3")]

        #expect(colors.map { AccountColor(storageValue: $0.storageValue) } == colors)
        #expect(AccountColor(storageValue: "palette:20") == nil)
    }
}

@MainActor
@Suite("Account registry")
struct AccountRegistryTests {
    struct Harness {
        let services: ServiceSet
        let keychain: InMemoryKeychainStore
        let preferences: InMemoryPreferenceStore
        let removedWebsiteData: RemovedWebsiteData
        let notifier: RecordingNotifier
    }

    final class RemovedWebsiteData {
        var accounts: [AccountID] = []
    }

    @Test func aDraftIsNotListedUntilItIsRegistered() {
        let harness = makeHarness(accounts: [.claude])

        let draft = harness.services.makeDraft(for: .claude)

        #expect(draft.account.name == "Claude 2")
        #expect(draft.account.isDraft)
        #expect(draft.account.color == .palette(0))
        #expect(harness.services.accounts.map(\.id) == [.claude])
        #expect(harness.services[draft.accountID] == nil)
        #expect(harness.services.service(for: draft.accountID) != nil)
    }

    @Test func aDraftIsNeverPendingOrNotified() async {
        let harness = makeHarness(accounts: [])
        let draft = harness.services.makeDraft(for: .cursor)
        draft.isEnabled = true
        harness.services.sessionUpdates.refreshPending()
        for _ in 0..<4 { await Task.yield() }

        #expect(harness.services.sessionUpdates.pending.isEmpty)
        #expect(harness.notifier.notifications.isEmpty)
        #expect(harness.services.accounts.isEmpty)
    }

    @Test func approvalForADraftAdoptsItsSessionWithoutRegisteringIt() async {
        let harness = makeHarness(
            accounts: [],
            cookies: [BrowserCookie(domain: ".cursor.com", name: "WorkosCursorSessionToken", value: "tok")],
            dataLoader: { request in
                try httpResponse(for: request, json: [
                    "isUnlimited": false,
                    "individualUsage": ["overall": ["enabled": true, "used": 5_000, "limit": 160_000]]
                ])
            }
        )
        let draft = harness.services.makeDraft(for: .cursor)
        let coordinator = harness.services.sessionUpdates

        await coordinator.approve([draft.accountID])

        #expect(coordinator.phase == .finished([draft.accountID: .updated]))
        #expect(draft.isAuthenticated)
        #expect(harness.services.accounts.isEmpty)
        #expect(coordinator.pending.isEmpty)
        #expect(coordinator.autoRenewAccounts == [draft.accountID])
    }

    @Test func approvalRecordsTheBrowserAndRegistrationKeepsIt() async {
        let harness = makeHarness(
            accounts: [],
            cookies: [BrowserCookie(domain: ".cursor.com", name: "WorkosCursorSessionToken", value: "tok")],
            dataLoader: { request in
                try httpResponse(for: request, json: [
                    "isUnlimited": false,
                    "individualUsage": ["overall": ["enabled": true, "used": 5_000, "limit": 160_000]]
                ])
            }
        )
        let draft = harness.services.makeDraft(for: .cursor)

        await harness.services.sessionUpdates.approve([draft.accountID])

        #expect(draft.account.loginSource == .browser(.firefox))
        #expect((harness.preferences.object(forKey: AccountStore.accountsKey) as? [[String: String]])?.isEmpty == true)
        harness.services.register(draft.accountID, name: "Work")
        let reloaded = AccountStore.load(from: harness.preferences, keychain: harness.keychain)
        #expect(reloaded.map(\.loginSource) == [.browser(.firefox)])
    }

    @Test func aFailedApprovalKeepsTheLoginSource() async {
        let harness = makeHarness(accounts: [.cursor])
        harness.services.setLoginSource(.webView, for: .cursor)

        await harness.services.sessionUpdates.approve([.cursor])

        #expect(harness.services.cursor.account.loginSource == .webView)
    }

    @Test func aManualImportRecordsTheBrowser() async throws {
        let harness = makeHarness(
            accounts: [.cursor],
            dataLoader: { request in
                try httpResponse(for: request, json: [
                    "isUnlimited": false,
                    "individualUsage": ["overall": ["enabled": true, "used": 5_000, "limit": 160_000]]
                ])
            }
        )
        let cookie = try #require(HTTPCookie(properties: [
            .domain: ".cursor.com", .path: "/", .name: "WorkosCursorSessionToken", .value: "tok"
        ]))

        await harness.services.sessionUpdates.adopt([cookie], for: [.cursor], from: .safari)

        let reloaded = AccountStore.load(from: harness.preferences, keychain: harness.keychain)
        #expect(reloaded.first?.loginSource == .browser(.safari))
    }

    @Test func aWebViewLoginOnARegisteredAccountIsSaved() {
        let harness = makeHarness(accounts: [.claude])

        harness.services.setLoginSource(.webView, for: .claude)

        let reloaded = AccountStore.load(from: harness.preferences, keychain: harness.keychain)
        #expect(reloaded.first?.loginSource == .webView)
    }

    @Test func registeringADraftAppendsItWithAValidatedName() {
        let harness = makeHarness(accounts: [.claude])
        let draft = harness.services.makeDraft(for: .claude)

        #expect(harness.services.register(draft.accountID, name: " claude ").map(\.id) == .failure(.duplicate))
        let result = harness.services.register(draft.accountID, name: " Work ")

        #expect((try? result.get())?.name == "Work")
        #expect(!draft.account.isDraft)
        #expect(harness.services.accounts.map(\.id) == [.claude, draft.accountID])
        #expect(harness.preferences.object(forKey: "providerOrder") as? String == "claude,\(draft.accountID.rawValue)")
    }

    @Test func theLoginStatusFollowsRegistrationAndAuthentication() {
        let harness = makeHarness(accounts: [.claude])
        let draft = harness.services.makeDraft(for: .cursor)
        draft.isAuthenticated = true

        #expect(harness.services.loginStatus(for: draft.accountID) == .notLoggedInYet)
        #expect(harness.services.loginStatus(for: .claude) == .outdated)
        harness.services.claude.isAuthenticated = true
        #expect(harness.services.loginStatus(for: .claude) == .loggedIn)
    }

    @Test func discardingADraftErasesWhatItWrote() async {
        let harness = makeHarness(accounts: [])
        let draft = harness.services.makeDraft(for: .cursor)
        let key = draft.accountID.keychainKey(for: .cursor)
        harness.keychain.saveString(key: key, value: "token=1")
        draft.isEnabled = true

        await harness.services.discard(draft.accountID)

        #expect(harness.keychain.loadString(key: key) == nil)
        #expect(harness.preferences.object(forKey: draft.accountID.enabledKey) == nil)
        #expect(harness.removedWebsiteData.accounts == [draft.accountID])
        #expect(harness.services.service(for: draft.accountID) == nil)
    }

    @Test func removingAnAccountClearsEverythingItOwns() async {
        let harness = makeHarness(accounts: [.claude, .cursor])
        harness.keychain.saveString(key: .claudeCookies, value: "sessionKey=1")
        harness.keychain.saveString(key: .cursorCookies, value: "token=1")
        let claude = harness.services.claude
        claude.menuBarDisplayMode = .percentUsed
        claude.usagePool = .credit
        claude.hiddenUsageBars = ["weekly"]
        harness.services.sessionUpdates.enableAutoRenew([.claude, .cursor], profile: URL(fileURLWithPath: "/test/Profiles/work"))

        await harness.services.remove(.claude)

        #expect(harness.services.accounts.map(\.id) == [.cursor])
        #expect(harness.services[.claude] == nil)
        #expect(harness.keychain.loadString(key: .claudeCookies) == nil)
        #expect(harness.keychain.loadString(key: .cursorCookies) == "token=1")
        for key in AccountID.claude.preferenceKeys(for: .claude) {
            #expect(harness.preferences.object(forKey: key) == nil, "\(key)")
        }
        #expect(harness.services.sessionUpdates.autoRenewAccounts == [.cursor])
        #expect(harness.services.sessionUpdates.savedProfile(for: .firefox, account: .claude) == nil)
        #expect(harness.preferences.object(forKey: "providerOrder") as? String == "cursor")
        #expect(harness.removedWebsiteData.accounts == [.claude])
        #expect(!harness.services.sessionUpdates.pending.contains(.claude))
    }

    @Test func renamingValidatesAgainstTheOtherAccounts() {
        let harness = makeHarness(accounts: [.claude, .cursor])

        #expect(harness.services.rename(.claude, to: "cursor") == .failure(.duplicate))
        #expect(harness.services.rename(.claude, to: "") == .failure(.empty))
        #expect(harness.services.rename(.claude, to: " Claude ") == .success("Claude"))
        #expect(harness.services.rename(.claude, to: "Personal") == .success("Personal"))
        #expect(harness.services.claude.account.name == "Personal")

        let reloaded = AccountStore.load(from: harness.preferences, keychain: harness.keychain)
        #expect(reloaded.first?.name == "Personal")
    }

    @Test func settingAColorPersistsIt() {
        let harness = makeHarness(accounts: [.claude])

        harness.services.setColor(.custom("#102030"), for: .claude)

        let reloaded = AccountStore.load(from: harness.preferences, keychain: harness.keychain)
        #expect(reloaded.first?.color == .custom("#102030"))
    }

    @Test func movingReordersAccountsAndPersistsTheOrder() {
        let harness = makeHarness(accounts: [.cursor, .copilot, .claude])

        #expect(harness.services.move(.claude, onto: .cursor, after: false))

        #expect(harness.services.accounts.map(\.id) == [.claude, .cursor, .copilot])
        #expect(harness.preferences.object(forKey: "providerOrder") as? String == "claude,cursor,copilot")
    }

    @Test func accountsForAProviderListOnlyThatProvider() {
        let harness = makeHarness(accounts: [.cursor, .claude])
        let draft = harness.services.makeDraft(for: .claude)
        harness.services.register(draft.accountID, name: "Work")

        #expect(harness.services.accounts(for: .claude).map(\.name) == ["Claude", "Work"])
        #expect(harness.services.accounts(for: .copilot).isEmpty)
    }

    @Test func completingALoginRegistersADraftWithTheChosenName() {
        let harness = makeHarness(accounts: [.claude])
        let draft = harness.services.makeDraft(for: .claude)

        #expect(harness.services.completeLogin(draft.accountID, name: "claude").map(\.id) == .failure(.duplicate))
        #expect(harness.services.completeLogin(draft.accountID, name: " Work ").map(\.id) == .success(draft.accountID))

        #expect(harness.services.accounts.map(\.name) == ["Claude", "Work"])
        #expect(!draft.account.isDraft)
    }

    @Test func completingALoginRenamesARegisteredAccount() {
        let harness = makeHarness(accounts: [.claude, .cursor])

        #expect(harness.services.completeLogin(.claude, name: "Cursor").map(\.id) == .failure(.duplicate))
        #expect(harness.services.completeLogin(.claude, name: "Personal").map(\.id) == .success(.claude))

        #expect(harness.services.accounts.map(\.name) == ["Personal", "Cursor"])
        #expect(harness.services.completeLogin(.make(for: .claude), name: "Other").map(\.id) == .failure(.unknownAccount))
    }

    @Test func discardingDraftsKeepsRegisteredAccounts() async {
        let harness = makeHarness(accounts: [.claude])
        let first = harness.services.makeDraft(for: .claude).accountID
        let second = harness.services.makeDraft(for: .cursor).accountID

        await harness.services.discardDrafts()

        #expect(harness.services.service(for: first) == nil)
        #expect(harness.services.service(for: second) == nil)
        #expect(harness.services.accounts.map(\.id) == [.claude])
        #expect(Set(harness.removedWebsiteData.accounts) == [first, second])
    }

    @Test func nameErrorsHaveAMessage() {
        #expect(AccountNameError.empty.message == "Enter a name.")
        #expect(AccountNameError.duplicate.message == "Another account uses this name.")
    }

    private func makeHarness(
        accounts: [Provider],
        cookies: [BrowserCookie] = [],
        dataLoader: @escaping UsageDataLoader = { _ in throw NetworkFailure() }
    ) -> Harness {
        let keychain = InMemoryKeychainStore()
        let preferences = InMemoryPreferenceStore([
            AccountStore.accountsKey: storedAccounts(accounts),
            BrowserCookieSource.storageKey: Browser.firefox.rawValue
        ])
        let removed = RemovedWebsiteData()
        let notifier = RecordingNotifier()
        let services = ServiceSet(
            keychain: keychain,
            dataLoader: dataLoader,
            autoRefresh: false,
            preferences: preferences,
            browserReader: FakeBrowserCookieReader(cookies: cookies),
            notifier: notifier,
            removeWebsiteData: { removed.accounts.append($0) }
        )
        return Harness(
            services: services,
            keychain: keychain,
            preferences: preferences,
            removedWebsiteData: removed,
            notifier: notifier
        )
    }
}
