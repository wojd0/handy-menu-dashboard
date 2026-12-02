import Testing
@testable import handy_menu_dashboard

@Suite("Account ordering")
struct ProviderTests {
    @Test func appendsAccountsMissingFromThePreviouslyStoredOrder() {
        let accounts = Provider.allCases.map { Account.legacy($0) }

        let ordered = AccountStore.ordered(accounts, by: "cursor,copilot,claude")

        #expect(ordered.map(\.id) == [.cursor, .copilot, .claude, .chatgpt, .antigravity])
    }

    @Test func appendsAntigravityToPreviouslyStoredOrder() {
        let accounts = Provider.allCases.map { Account.legacy($0) }

        let ordered = AccountStore.ordered(accounts, by: "chatgpt,claude,cursor,copilot")

        #expect(ordered.last?.id == .antigravity)
    }

    @Test func preservesTheStoredProviderOrderString() {
        let raw = "chatgpt,antigravity,claude,cursor,copilot"
        let accounts = Provider.allCases.map { Account.legacy($0) }

        #expect(AccountStore.orderRaw(AccountStore.ordered(accounts, by: raw).map(\.id)) == raw)
    }

    @Test func ignoresStoredIDsThatHaveNoAccount() {
        let accounts = [Account.legacy(.claude)]

        let ordered = AccountStore.ordered(accounts, by: "cursor,claude,copilot")

        #expect(ordered.map(\.id) == [.claude])
    }
}
