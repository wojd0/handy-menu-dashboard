import SwiftUI

struct ClaudeUsageCardView: View {
    @Bindable var claudeService: ClaudeService

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProviderTitle(account: claudeService.account)

            if let error = claudeService.error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.red)
            } else {
                let now = Date()

                if claudeService.hasSession && claudeService.showsUsageBar(ClaudeUsagePool.session.rawValue) {
                    UsagePoolRow(
                        title: "Session (5h)",
                        percent: claudeService.sessionPercent,
                        color: claudeService.account.color,
                        resetsAt: claudeService.sessionResetsAt,
                        pace: UsagePace.calculate(
                            percentUsed: claudeService.sessionPercent,
                            window: claudeService.sessionWindow,
                            now: now
                        )
                    )
                }

                if claudeService.hasWeekly && claudeService.showsUsageBar(ClaudeUsagePool.weekly.rawValue) {
                    UsagePoolRow(
                        title: "Weekly",
                        percent: claudeService.weeklyPercent,
                        color: claudeService.account.color,
                        resetsAt: claudeService.weeklyResetsAt,
                        pace: UsagePace.calculate(
                            percentUsed: claudeService.weeklyPercent,
                            window: claudeService.weeklyWindow,
                            now: now
                        )
                    )
                }

                if claudeService.hasSpend && claudeService.showsUsageBar(ClaudeUsagePool.usageLimit.rawValue) {
                    UsagePoolRow(
                        title: "General",
                        percent: UsageMath.percentUsed(
                            used: claudeService.spendUsedDollars,
                            limit: claudeService.spendLimitDollars
                        ),
                        color: claudeService.account.color,
                        detail: claudeService.detailText(for: .usageLimit)
                    )
                }

                if claudeService.hasCredit && claudeService.showsUsageBar(ClaudeUsagePool.credit.rawValue) {
                    let creditPercent = UsageMath.percentUsed(
                        used: claudeService.creditUsedDollars,
                        limit: claudeService.creditLimitDollars
                    )
                    UsagePoolRow(
                        title: "Credit",
                        percent: creditPercent,
                        color: claudeService.account.color,
                        detail: claudeService.detailText(for: .credit),
                        pace: UsagePace.calculate(
                            percentUsed: creditPercent,
                            window: claudeService.creditWindow,
                            now: now
                        )
                    )
                }
            }
        }
    }
}
