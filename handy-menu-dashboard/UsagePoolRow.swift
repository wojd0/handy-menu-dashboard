import SwiftUI

struct UsagePoolRow: View {
    let title: String
    let percent: Double
    let color: AccountColor
    var detail: String?
    var resetsAt: Date?
    var pace: UsagePace?

    @State private var previousRemaining: TimeInterval?
    @State private var isIdle = false

    var body: some View {
        let isOverLimit = UsageMath.isOverLimit(percentUsed: percent)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(.primary)

                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Text(UsageMath.menuBarPercentFragment(percent: percent))
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(isOverLimit ? .red : .primary)
            }

            UsageProgressBar(
                percentage: percent,
                color: color,
                pace: pace
            )

            if let resetsAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Label(
                        UsageMath.resetText(for: resetsAt, now: context.date, roundingUpToHour: isIdle && percent <= 0),
                        systemImage: "arrow.clockwise"
                    )
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                }
            }
        }
        .onChange(of: resetsAt, initial: true) { _, newValue in
            guard let newValue else {
                previousRemaining = nil
                isIdle = false
                return
            }
            let remaining = newValue.timeIntervalSinceNow
            isIdle = UsageMath.isResetIdle(percentUsed: percent, remaining: remaining, previousRemaining: previousRemaining)
            previousRemaining = remaining
        }
    }
}
