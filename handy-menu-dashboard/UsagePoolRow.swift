import SwiftUI

struct UsagePoolRow: View {
    let title: String
    let percent: Double
    var detail: String?
    var resetsAt: Date?
    var pace: UsagePace?

    var body: some View {
        let isOverLimit = UsageMath.isOverLimit(percentUsed: percent)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .center, spacing: 5) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)

                    if let pace {
                        UsagePaceIcon(pace: pace)
                    }
                }

                Spacer()

                Text(UsageMath.menuBarPercentFragment(percent: percent))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isOverLimit ? .red : .primary)
            }

            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }

            if let resetsAt {
                Text(UsageMath.resetText(for: resetsAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            UsageProgressBar(
                percentage: percent,
                isOverLimit: isOverLimit,
                pacePercent: pace?.expectedPercent
            )
        }
    }
}
