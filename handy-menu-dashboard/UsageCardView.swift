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
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .center, spacing: 6) {
                    ProviderTitle(account: account)

                    if error == nil, !isUnlimited, let pace {
                        UsagePaceIcon(pace: pace)
                    }
                }

                if error == nil {
                    Spacer()

                    Text(UsageMath.menuBarPercentFragment(percent: percentUsed, isUnlimited: isUnlimited))
                        .font(.body)
                        .monospacedDigit()
                        .foregroundStyle(isOverLimit ? .red : .primary)
                }
            }

            if let error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.red)
            } else {
                Text(detailText)
                    .font(.body)
                    .foregroundStyle(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
