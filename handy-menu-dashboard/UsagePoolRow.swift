import SwiftUI

struct UsagePoolRow: View {
    let title: String
    let percent: Double
    let color: AccountColor
    var detail: String?
    var resetsAt: Date?
    var pace: UsagePace?

    var body: some View {
        let isOverLimit = UsageMath.isOverLimit(percentUsed: percent)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)

                Spacer()

                Text(UsageMath.menuBarPercentFragment(percent: percent))
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(isOverLimit ? .red : .primary)
            }

            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let resetsAt {
                Text(UsageMath.resetText(for: resetsAt))
                    .font(.body)
                    .foregroundStyle(.primary)
            }

            UsageProgressBar(
                percentage: percent,
                color: color,
                pace: pace
            )
        }
    }
}
