import Foundation
import Testing
@testable import handy_menu_dashboard

@Suite("Claude usage pool selection")
struct ClaudeUsagePoolTests {
    @Test(arguments: ClaudeUsagePool.allCases, [ClaudeUsagePool.usageLimit, .credit, .session, .weekly])
    func menuBarUsesTheOnlyAvailablePool(savedPool: ClaudeUsagePool, availablePool: ClaudeUsagePool) async {
        let preferences = InMemoryPreferenceStore([
            "claudeMenuBarBaseline": savedPool.rawValue,
            "claudeMenuBarShowPercent": "percentUsed"
        ])
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=test; lastActiveOrg=test-org")
        let service = ClaudeService(
            keychain: keychain,
            dataLoader: { request in
                try httpResponse(for: request, json: self.payload(for: availablePool))
            },
            autoRefresh: false,
            preferences: preferences
        )

        await service.refresh()

        #expect(service.error == nil)
        #expect(service.availableUsagePools == [availablePool])
        #expect(service.resolvedUsagePool == availablePool)
        #expect(service.menuBarText == "17%")
        #expect(abs(service.reading.percentUsed - 16.84) < 0.001)
        #expect(service.usagePool == savedPool)
        #expect(ProviderPreferences.claudeUsagePool(for: .claude, in: preferences) == savedPool)

        service.menuBarDisplayMode = .percentRemaining
        #expect(service.menuBarText == "83%")
    }

    @Test(arguments: [
        (ClaudeUsagePool.usageLimit, "Dollars" as String?),
        (.credit, "Dollars"),
        (.session, nil),
        (.weekly, nil)
    ])
    func monetaryOptionNeedsADollarPool(availablePool: ClaudeUsagePool, label: String?) async {
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=test; lastActiveOrg=test-org")
        let service = ClaudeService(
            keychain: keychain,
            dataLoader: { request in
                try httpResponse(for: request, json: self.payload(for: availablePool))
            },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )

        await service.refresh()

        #expect(service.monetaryLabel == label)
    }

    @Test func menuBarReturnsToChosenPoolWhenItBecomesAvailableAgain() async {
        var payload = payload(for: .usageLimit)
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=test; lastActiveOrg=test-org")
        let service = ClaudeService(
            keychain: keychain,
            dataLoader: { request in try httpResponse(for: request, json: payload) },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore(["claudeMenuBarBaseline": "credit"])
        )
        service.menuBarDisplayMode = .percentUsed

        await service.refresh()
        #expect(service.resolvedUsagePool == .usageLimit)
        #expect(service.menuBarText == "17%")

        payload["cinder_cove"] = ["used_dollars": 40, "limit_dollars": 100]
        await service.refresh()

        #expect(service.resolvedUsagePool == .credit)
        #expect(service.menuBarText == "40%")
    }

    @Test func fallbackKeepsWindowPriorityBeforeDollarPools() {
        let service = ClaudeService(
            keychain: InMemoryKeychainStore(),
            autoRefresh: false,
            preferences: InMemoryPreferenceStore(["claudeMenuBarBaseline": "combined"])
        )
        service.hasSession = true
        service.hasWeekly = true
        service.hasCredit = true

        #expect(service.resolvedUsagePool == .session)

        service.hasSession = false
        #expect(service.resolvedUsagePool == .weekly)

        service.hasWeekly = false
        #expect(service.resolvedUsagePool == .credit)

        service.hasCredit = false
        #expect(service.resolvedUsagePool == .combined)
    }

    @Test func mostUsedReportsTheHighestPercentUsedPool() {
        let service = ClaudeService(
            keychain: InMemoryKeychainStore(),
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )
        service.isAuthenticated = true
        service.isEnabled = true
        service.usagePool = .mostUsed
        service.hasSession = true
        service.sessionPercent = 25
        service.hasWeekly = true
        service.weeklyPercent = 60

        #expect(service.availableUsagePools == [.mostUsed, .session, .weekly])
        #expect(service.resolvedUsagePool == .mostUsed)
        #expect(service.menuBarText == "60%")
        #expect(service.monetaryLabel == nil)

        service.hasCredit = true
        service.creditUsedDollars = 80
        service.creditLimitDollars = 100
        #expect(service.menuBarText == "$80/100")
        #expect(service.monetaryLabel == "Dollars")

        service.menuBarDisplayMode = .percentUsed
        #expect(service.menuBarText == "80%")

        service.menuBarDisplayMode = .percentRemaining
        #expect(service.menuBarText == "20%")

        service.hasSpend = true
        service.spendUsedDollars = 150
        service.spendLimitDollars = 100
        #expect(service.percentUsed(for: .mostUsed) == 150)
        #expect(service.percentRemaining(for: .mostUsed) == -50)
        #expect(service.menuBarText == "-50%")
    }

    @Test func mostUsedBreaksTiesByPoolPriority() {
        let service = ClaudeService(
            keychain: InMemoryKeychainStore(),
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )
        service.usagePool = .mostUsed
        service.hasSession = true
        service.sessionPercent = 40
        service.hasCredit = true
        service.creditUsedDollars = 40
        service.creditLimitDollars = 100

        #expect(service.reading.amountStyle == .percent)
        #expect(service.monetaryLabel == nil)
    }

    @Test func mostUsedReturnsWhenASecondPoolBecomesAvailable() async {
        var payload = payload(for: .session)
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=test; lastActiveOrg=test-org")
        let service = ClaudeService(
            keychain: keychain,
            dataLoader: { request in try httpResponse(for: request, json: payload) },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore(["claudeMenuBarBaseline": "mostUsed"])
        )
        service.menuBarDisplayMode = .percentUsed

        await service.refresh()
        #expect(service.availableUsagePools == [.session])
        #expect(service.resolvedUsagePool == .session)
        #expect(service.menuBarText == "17%")

        payload["seven_day"] = ["utilization": 55]
        await service.refresh()

        #expect(service.availableUsagePools == [.mostUsed, .session, .weekly])
        #expect(service.resolvedUsagePool == .mostUsed)
        #expect(service.menuBarText == "55%")
    }

    private func payload(for pool: ClaudeUsagePool) -> [String: Any] {
        switch pool {
        case .mostUsed, .usageLimit, .combined:
            ["spend": [
                "used": ["amount_minor": 8420, "exponent": 2],
                "limit": ["amount_minor": 50000, "exponent": 2],
                "enabled": true
            ]]
        case .credit:
            ["cinder_cove": ["used_dollars": 84.2, "limit_dollars": 500]]
        case .session:
            ["five_hour": ["utilization": 16.84]]
        case .weekly:
            ["seven_day": ["utilization": 16.84]]
        }
    }
}
