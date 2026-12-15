import AppKit
import Foundation
import Testing
@testable import handy_menu_dashboard

@Suite("Usage pace")
struct UsagePaceTests {
    @Test func windowRejectsNonPositiveRange() {
        let start = Date(timeIntervalSince1970: 1_000)

        #expect(UsageWindow(start: start, end: start) == nil)
        #expect(UsageWindow(start: start, end: start.addingTimeInterval(-1)) == nil)
    }

    @Test func fixedDurationRejectsNonPositiveDuration() throws {
        let end = Date(timeIntervalSince1970: 10_000)

        #expect(UsageWindow.fixedDuration(0, endingAt: end) == nil)
        #expect(UsageWindow.fixedDuration(-3_600, endingAt: end) == nil)

        let window = try #require(UsageWindow.fixedDuration(3_600, endingAt: end))
        #expect(window.start == end.addingTimeInterval(-3_600))
        #expect(window.end == end)
    }

    @Test func calendarMonthEndingAtHandlesMonthBoundaries() throws {
        let augustEnd = try #require(UsageMath.parseISO8601Date("2026-08-01T00:00:00Z"))
        let julyWindow = try #require(UsageWindow.calendarMonth(endingAt: augustEnd))
        #expect(julyWindow.start == UsageMath.parseISO8601Date("2026-07-01T00:00:00Z"))
        #expect(julyWindow.end == augustEnd)

        let marchEnd = try #require(UsageMath.parseISO8601Date("2026-03-01T00:00:00Z"))
        let febWindow = try #require(UsageWindow.calendarMonth(endingAt: marchEnd))
        #expect(febWindow.start == UsageMath.parseISO8601Date("2026-02-01T00:00:00Z"))
        #expect(febWindow.end == marchEnd)

        let monthEnd31 = try #require(UsageMath.parseISO8601Date("2026-03-31T00:00:00Z"))
        let clampedWindow = try #require(UsageWindow.calendarMonth(endingAt: monthEnd31))
        #expect(clampedWindow.start == UsageMath.parseISO8601Date("2026-02-28T00:00:00Z"))
    }

    @Test func calendarMonthContainingCoversFullUTCMonth() throws {
        let febMid = try #require(UsageMath.parseISO8601Date("2026-02-15T12:00:00Z"))
        let febWindow = try #require(UsageWindow.calendarMonth(containing: febMid))
        #expect(febWindow.start == UsageMath.parseISO8601Date("2026-02-01T00:00:00Z"))
        #expect(febWindow.end == UsageMath.parseISO8601Date("2026-03-01T00:00:00Z"))

        let julMid = try #require(UsageMath.parseISO8601Date("2026-07-16T00:00:00Z"))
        let julWindow = try #require(UsageWindow.calendarMonth(containing: julMid))
        #expect(julWindow.start == UsageMath.parseISO8601Date("2026-07-01T00:00:00Z"))
        #expect(julWindow.end == UsageMath.parseISO8601Date("2026-08-01T00:00:00Z"))
    }

    @Test func elapsedFractionIsNilOutsideWindowAndLinearInside() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let end = Date(timeIntervalSince1970: 5_000)
        let window = try #require(UsageWindow(start: start, end: end))

        #expect(window.elapsedFraction(at: start.addingTimeInterval(-1)) == nil)
        #expect(window.elapsedFraction(at: start) == nil)
        #expect(window.elapsedFraction(at: end) == nil)
        #expect(window.elapsedFraction(at: end.addingTimeInterval(1)) == nil)

        let quarter = try #require(window.elapsedFraction(at: start.addingTimeInterval(1_000)))
        #expect(abs(quarter - 0.25) < 0.0001)
    }

    @Test func paceClassifiesAheadBehindAndOverLimit() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let end = Date(timeIntervalSince1970: 5_000)
        let window = try #require(UsageWindow(start: start, end: end))
        let quarterNow = start.addingTimeInterval(1_000)

        let ahead = try #require(UsagePace.calculate(percentUsed: 50, window: window, now: quarterNow))
        #expect(ahead.status == .ahead)
        #expect(ahead.helpText == "Pace marker: 25% expected (ahead of pace)")
        #expect(abs(ahead.expectedPercent - 25) < 0.0001)

        let behind = try #require(UsagePace.calculate(percentUsed: 20, window: window, now: quarterNow))
        #expect(behind.status == .behind)
        #expect(behind.helpText == "Pace marker: 25% expected (behind pace)")

        let equal = try #require(UsagePace.calculate(percentUsed: 25, window: window, now: quarterNow))
        #expect(equal.status == .behind)

        let overLimit = try #require(UsagePace.calculate(percentUsed: 125, window: window, now: quarterNow))
        #expect(overLimit.status == .ahead)

        #expect(UsagePace.calculate(percentUsed: 50, window: nil, now: quarterNow) == nil)
    }

    @Test func progressBarKeepsOneToOneMinimumWidthAtZeroPercent() {
        let barHeight = UsageProgressBar.barHeight

        #expect(UsageProgressBar.fillWidth(percentage: 0, totalWidth: 200) == barHeight)
        #expect(UsageProgressBar.fillWidth(percentage: -10, totalWidth: 200) == barHeight)
        #expect(UsageProgressBar.fillWidth(percentage: 1, totalWidth: 200) == barHeight)
        #expect(UsageProgressBar.fillWidth(percentage: 50, totalWidth: 200) == 100)
        #expect(UsageProgressBar.fillWidth(percentage: 120, totalWidth: 200) == 200)
        #expect(UsageProgressBar.fillWidth(percentage: 0, totalWidth: 4) == 4)
        #expect(UsageProgressBar.fillWidth(percentage: 0, totalWidth: 0) == 0)
    }

    @Test func paceMarkerContrastsWithTheColorUnderIt() {
        let yellow = SRGB(red: 1, green: 0.8, blue: 0.4).luminance
        let navy = SRGB(red: 0.1, green: 0.15, blue: 0.4).luminance

        #expect(UsageProgressBar.markerTone(markerCenter: 50, fillWidth: 100, fillLuminance: yellow, isDarkMode: true) == .dark)
        #expect(UsageProgressBar.markerTone(markerCenter: 50, fillWidth: 100, fillLuminance: navy, isDarkMode: false) == .light)
        #expect(UsageProgressBar.markerTone(markerCenter: 150, fillWidth: 100, fillLuminance: yellow, isDarkMode: true) == .light)
        #expect(UsageProgressBar.markerTone(markerCenter: 150, fillWidth: 100, fillLuminance: navy, isDarkMode: false) == .dark)
        #expect(UsageProgressBar.markerTone(markerCenter: 100, fillWidth: 100, fillLuminance: yellow, isDarkMode: true) == .dark)
    }

    @Test func claudeExposesSessionWeeklyAndCreditWindows() async throws {
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .claudeCookies, value: "sessionKey=sk-test; lastActiveOrg=org-1")
        let initialPayload: [String: Any] = [
            "five_hour": ["utilization": 20.0, "resets_at": "2026-10-11T05:00:00Z"],
            "seven_day": ["utilization": 40.0, "resets_at": "2026-10-18T00:00:00Z"],
            "cinder_cove": [
                "limit_dollars": 100.0,
                "used_dollars": 25.0,
                "resets_at": "2026-11-01T00:00:00Z"
            ]
        ]
        var nextPayload: [String: Any] = initialPayload
        let service = ClaudeService(
            keychain: keychain,
            dataLoader: { try httpResponse(for: $0, json: nextPayload) },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )

        await service.refresh()

        let sessionWindow = try #require(service.sessionWindow)
        #expect(sessionWindow.start == UsageMath.parseISO8601Date("2026-10-11T00:00:00Z"))
        #expect(sessionWindow.end == UsageMath.parseISO8601Date("2026-10-11T05:00:00Z"))

        let weeklyWindow = try #require(service.weeklyWindow)
        #expect(weeklyWindow.start == UsageMath.parseISO8601Date("2026-10-11T00:00:00Z"))
        #expect(weeklyWindow.end == UsageMath.parseISO8601Date("2026-10-18T00:00:00Z"))

        let creditWindow = try #require(service.creditWindow)
        #expect(creditWindow.start == UsageMath.parseISO8601Date("2026-10-01T00:00:00Z"))
        #expect(creditWindow.end == UsageMath.parseISO8601Date("2026-11-01T00:00:00Z"))

        service.creditLimitDollars = 0
        #expect(service.creditWindow == nil)

        nextPayload = ["five_hour": ["utilization": 10.0]]
        await service.refresh()
        #expect(service.creditResetsAt == nil)
        #expect(service.creditWindow == nil)

        await service.refresh()
        service.creditResetsAt = UsageMath.parseISO8601Date("2026-11-01T00:00:00Z")
        await service.clearCredentials()
        #expect(service.creditResetsAt == nil)
    }

    @Test func antigravityBuildsWindowFromSupportedPeriods() throws {
        let now = Date(timeIntervalSince1970: 1_795_348_289)
        let json = """
        [[[null,[[[["gemini-weekly","Weekly","weekly",0.75798696,null,["1795862809"]],\
        ["gemini-5h","5h","5h",0.9975905,null,["1795356189"]],\
        ["gemini-daily","Daily","daily",0.5,null,["1795391489"]],\
        ["gemini-monthly","Monthly","monthly",0.5,null,["1796212800"]],\
        ["gemini-custom","Custom","quarter",0.5,null,["1796212800"]],\
        ["gemini-no-reset","5h","5h",0.5,null,null]],\
        "Gemini Models"],\
        [[["3p-5h","5h","5h",1,null,["1795366290"]]],"Claude and GPT"]]]]]
        """
        let response = try JSONDecoder().decode(AntigravityQuotaResponse.self, from: Data(json.utf8))
        let windows = response.groups[0].windows

        let weeklyWindow = try #require(windows[0].usageWindow)
        #expect(weeklyWindow.end.timeIntervalSince(weeklyWindow.start) == 7 * 86_400)
        let weeklyPace = try #require(UsagePace.calculate(
            percentUsed: windows[0].percentUsed,
            window: weeklyWindow,
            now: now
        ))
        #expect(weeklyPace.status == .ahead)

        let fiveHourWindow = try #require(windows[1].usageWindow)
        #expect(fiveHourWindow.end.timeIntervalSince(fiveHourWindow.start) == 5 * 3_600)
        let fiveHourPace = try #require(UsagePace.calculate(
            percentUsed: windows[1].percentUsed,
            window: fiveHourWindow,
            now: now
        ))
        #expect(fiveHourPace.status == .behind)

        let dailyWindow = try #require(windows[2].usageWindow)
        #expect(dailyWindow.end.timeIntervalSince(dailyWindow.start) == 24 * 3_600)

        let monthlyWindow = try #require(windows[3].usageWindow)
        #expect(monthlyWindow == UsageWindow.calendarMonth(endingAt: try #require(windows[3].resetsAt)))

        #expect(windows[4].usageWindow == nil)
        #expect(windows[5].usageWindow == nil)

        let unusedRolling = response.groups[1].windows[0]
        #expect(UsagePace.calculate(percentUsed: unusedRolling.percentUsed, window: unusedRolling.usageWindow, now: now) == nil)
    }

    @Test func cursorDecodesBillingCycleAndClearsOnSignOut() async throws {
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .cursorCookies, value: "WorkosCursorSessionToken=test")
        var payload: [String: Any] = [
            "billingCycleStart": "2026-07-01T00:00:00.000Z",
            "billingCycleEnd": "2026-08-01T00:00:00.000Z",
            "isUnlimited": false,
            "individualUsage": [
                "overall": ["enabled": true, "used": 5_000, "limit": 160_000, "remaining": 155_000]
            ]
        ]
        let service = CursorService(
            keychain: keychain,
            dataLoader: { request in
                if request.url?.path == "/api/auth/me" {
                    return try httpResponse(for: request, json: ["name": "Ada"])
                }
                return try httpResponse(for: request, json: payload)
            },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )

        await service.refresh()

        let window = try #require(service.usageWindow())
        #expect(window.start == UsageMath.parseISO8601Date("2026-07-01T00:00:00.000Z"))
        #expect(window.end == UsageMath.parseISO8601Date("2026-08-01T00:00:00.000Z"))

        service.isUnlimited = true
        #expect(service.usageWindow() == nil)
        service.isUnlimited = false

        service.monthlyLimitDollars = 0
        #expect(service.usageWindow() == nil)
        service.monthlyLimitDollars = 1_600

        payload.removeValue(forKey: "billingCycleStart")
        payload.removeValue(forKey: "billingCycleEnd")
        await service.refresh()
        #expect(service.usageWindow() == nil)

        service.billingCycleStart = UsageMath.parseISO8601Date("2026-07-01T00:00:00.000Z")
        service.billingCycleEnd = UsageMath.parseISO8601Date("2026-08-01T00:00:00.000Z")
        await service.clearCredentials()
        #expect(service.billingCycleStart == nil)
        #expect(service.billingCycleEnd == nil)
        #expect(service.usageWindow() == nil)
    }

    @Test func copilotDecodesResetDateUtcAndFallsBackToResetDate() async throws {
        let keychain = InMemoryKeychainStore()
        keychain.saveString(key: .copilotCookies, value: "user_session=test")
        var quotasPayload: [String: Any] = [
            "resetDate": "2026-10-01",
            "resetDateUtc": "2026-10-01T06:00:00.000Z",
            "premiumInteractionsQuota": [
                "total": 1_000,
                "used": 400,
                "hasQuota": true,
                "unlimited": false
            ]
        ]
        let service = CopilotService(
            keychain: keychain,
            dataLoader: { try httpResponse(for: $0, json: ["quotas": quotasPayload]) },
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )

        await service.refresh()

        let utcWindow = try #require(service.usageWindow())
        #expect(utcWindow.start == UsageMath.parseISO8601Date("2026-09-01T06:00:00.000Z"))
        #expect(utcWindow.end == UsageMath.parseISO8601Date("2026-10-01T06:00:00.000Z"))

        quotasPayload.removeValue(forKey: "resetDateUtc")
        await service.refresh()

        let dateOnlyWindow = try #require(service.usageWindow())
        #expect(dateOnlyWindow.start == UsageMath.parseISO8601Date("2026-09-01T00:00:00Z"))
        #expect(dateOnlyWindow.end == UsageMath.parseISO8601Date("2026-10-01T00:00:00Z"))

        service.isUnlimited = true
        #expect(service.usageWindow() == nil)
        service.isUnlimited = false

        service.creditsTotal = 0
        #expect(service.usageWindow() == nil)
        service.creditsTotal = 1_000

        quotasPayload.removeValue(forKey: "resetDate")
        await service.refresh()
        #expect(service.usageWindow() == nil)

        service.resetsAt = UsageMath.parseISO8601Date("2026-10-01T00:00:00Z")
        await service.clearCredentials()
        #expect(service.resetsAt == nil)
        #expect(service.usageWindow() == nil)
    }

    @Test func chatGPTUsesUTCMonthWindowWhenLimitIsPositive() throws {
        let service = ChatGPTService(
            keychain: InMemoryKeychainStore(),
            autoRefresh: false,
            preferences: InMemoryPreferenceStore()
        )
        let now = try #require(UsageMath.parseISO8601Date("2026-11-22T14:00:00Z"))

        #expect(service.usageWindow(at: now) == nil)

        service.monthlyLimitCredits = 40_000
        let window = try #require(service.usageWindow(at: now))
        #expect(window.start == UsageMath.parseISO8601Date("2026-11-01T00:00:00Z"))
        #expect(window.end == UsageMath.parseISO8601Date("2026-12-01T00:00:00Z"))
    }
}
