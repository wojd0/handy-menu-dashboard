import SwiftUI

struct UsageCardView: View {
    let account: Account
    let percentUsed: Double
    let detailText: String
    let subtitle: String?
    let isOverLimit: Bool
    var isUnlimited = false
    let error: String?
    var pace: UsagePace?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                ProviderTitle(account: account)

                if error == nil, !isUnlimited, let pace {
                    UsagePaceIcon(pace: pace)
                }
            }

            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(UsageMath.menuBarPercentFragment(percent: percentUsed, isUnlimited: isUnlimited))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isOverLimit ? .red : .primary)
                }

                Text(detailText)
                    .font(.callout)
                    .foregroundStyle(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                if !isUnlimited {
                    UsageProgressBar(
                        percentage: percentUsed,
                        isOverLimit: isOverLimit,
                        pacePercent: pace?.expectedPercent
                    )
                }
            }
        }
    }
}
