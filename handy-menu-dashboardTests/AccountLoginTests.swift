import AppKit
import Foundation
import Testing
@testable import handy_menu_dashboard

@MainActor
@Suite("Account login source")
struct AccountLoginSourceTests {
    @Test func loginSourcesRoundTripThroughTheAccountStore() {
        let store = InMemoryPreferenceStore()
        let browser = Account(id: .make(for: .cursor), provider: .cursor, name: "Work", color: .palette(1), loginSource: .browser(.zen))
        let webView = Account(id: .make(for: .claude), provider: .claude, name: "Home", color: .palette(2), loginSource: .webView)
        AccountStore.save([browser, webView, .legacy(.copilot)], to: store)

        let loaded = AccountStore.load(from: store, keychain: InMemoryKeychainStore())

        #expect(loaded.map(\.loginSource) == [.browser(.zen), .webView, nil])
        let entries = store.object(forKey: AccountStore.accountsKey) as? [[String: String]]
        #expect(entries?.map { $0[AccountStore.loginSourceKey] } == ["browser:zen", "webView", nil])
    }

    @Test func anAccountSavedWithoutALoginSourceLoadsWithAnUnknownSource() {
        var entries = storedAccounts([.claude, .cursor])
        entries[1][AccountStore.loginSourceKey] = "browser:netscape"
        let store = InMemoryPreferenceStore([AccountStore.accountsKey: entries])

        let loaded = AccountStore.load(from: store, keychain: InMemoryKeychainStore())

        #expect(loaded.map(\.id) == [.claude, .cursor])
        #expect(loaded.map(\.loginSource) == [nil, nil])
    }

    @Test func theLoginStatusNamesWhereTheLoginCameFrom() {
        #expect(AccountLoginStatus.loggedIn.title(source: .browser(.firefox)) == "Logged in using cookies from Firefox")
        #expect(AccountLoginStatus.loggedIn.title(source: .webView) == "Logged in using this app")
        #expect(AccountLoginStatus.loggedIn.title(source: nil) == "Logged in")
        #expect(AccountLoginStatus.outdated.title(source: .browser(.firefox)) == "Outdated login from Firefox")
        #expect(AccountLoginStatus.outdated.title(source: .webView) == "Outdated login from this app")
        #expect(AccountLoginStatus.outdated.title(source: nil) == "Outdated login")
        #expect(AccountLoginStatus.notLoggedInYet.title(source: .browser(.chrome)) == "Not logged in yet")
        #expect(AccountLoginStatus.notLoggedInYet.title(source: nil) == "Not logged in yet")
    }

    @Test func theColorPanelOpensBelowRightOfTheCircleInsideTheScreen() {
        let size = NSSize(width: 200, height: 300)
        let visible = NSRect(x: 0, y: 25, width: 1000, height: 800)

        let next = ColorPanelBridge.frame(size: size, near: NSRect(x: 100, y: 600, width: 14, height: 14), in: visible)
        #expect(next == NSRect(x: 118, y: 296, width: 200, height: 300))

        let corner = ColorPanelBridge.frame(size: size, near: NSRect(x: 950, y: 100, width: 14, height: 14), in: visible)
        #expect(corner == NSRect(x: 800, y: 25, width: 200, height: 300))
    }
}

@Suite("Account login window")
struct AccountLoginStepTests {
    private let account = AccountID.make(for: .claude)

    @Test func theFirstStepShowsTheChoiceForEveryPhase() {
        #expect(AccountLoginStep.choose.content(for: .idle, account: account) == .choose)
        #expect(AccountLoginStep.choose.content(for: .finished([account: .updated]), account: account) == .choose)
    }

    @Test func theBrowserStepShowsTheConsentUntilAResultArrives() {
        #expect(AccountLoginStep.browser.content(for: .idle, account: account) == .consent)
        #expect(AccountLoginStep.browser.content(for: .harvesting, account: account) == .consent)
    }

    @Test func theBrowserStepIsDoneOnlyWhenThisAccountIsUpdated() {
        let updated: [AccountID: SessionUpdateCoordinator.HarvestResult] = [account: .updated]
        let blocked: [AccountID: SessionUpdateCoordinator.HarvestResult] = [account: .accessDenied]
        let other: [AccountID: SessionUpdateCoordinator.HarvestResult] = [.claude: .updated]

        #expect(AccountLoginStep.browser.content(for: .finished(updated), account: account) == .done)
        #expect(AccountLoginStep.browser.content(for: .finished(blocked), account: account) == .results(blocked))
        #expect(AccountLoginStep.browser.content(for: .finished(other), account: account) == .results(other))
    }
}
