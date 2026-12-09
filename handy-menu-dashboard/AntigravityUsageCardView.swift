import SwiftUI

struct AntigravityUsageCardView: View {
    let service: AntigravityService

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProviderTitle(account: service.account)

            if let error = service.error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.red)
            } else {
                let now = Date()

                ForEach(service.groups, id: \.name) { group in
                    let windows = group.windows.filter { service.showsUsageBar($0.id) }
                    if !windows.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(windows, id: \.id) { window in
                                UsagePoolRow(
                                    title: window.title,
                                    percent: window.percentUsed,
                                    color: service.account.color,
                                    resetsAt: window.resetsAt,
                                    pace: UsagePace.calculate(
                                        percentUsed: window.percentUsed,
                                        window: window.usageWindow,
                                        now: now
                                    )
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
