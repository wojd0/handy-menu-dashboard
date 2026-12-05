import SwiftUI

struct DashboardView: View {
    let services: ServiceSet
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let activeServices = services.services.filter(isActive)

        VStack(alignment: .leading, spacing: 16) {
            if activeServices.isEmpty {
                VStack(spacing: 8) {
                    Text("No usage to display")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("Open Settings to connect your accounts")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else {
                ForEach(Array(activeServices.enumerated()), id: \.element.accountID) { index, service in
                    if index > 0 {
                        Divider()
                    }
                    card(for: service)
                }
            }

            Divider()

            HStack {
                Button(action: openSettings) {
                    Image(systemName: "gearshape")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Button {
                    Task { await services.refreshAll() }
                } label: {
                    if isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.title2)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .disabled(isRefreshing)
                .help("Refresh all services")
                .accessibilityLabel("Refresh all services")

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.body)
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
            }
        }
        .padding(20)
        .frame(width: 280)
        .task {
            await services.refreshAll()
        }
    }

    private func isActive(_ service: any UsageDisplaying) -> Bool {
        service.isActive && service.showsAnyUsageBar
    }

    private var isRefreshing: Bool {
        services.services.contains { $0.isLoading }
    }

    @ViewBuilder
    private func card(for service: any UsageDisplaying) -> some View {
        if let claude = service as? ClaudeService {
            ClaudeUsageCardView(claudeService: claude)
        } else if let antigravity = service as? AntigravityService {
            AntigravityUsageCardView(service: antigravity)
        } else {
            usageCard(service)
        }
    }

    private func usageCard(_ service: any UsageDisplaying) -> some View {
        let reading = service.reading
        let now = Date()
        let pace = reading.isUnlimited
            ? nil
            : UsagePace.calculate(
                percentUsed: reading.percentUsed,
                window: service.usageWindow(at: now),
                now: now
            )

        return UsageCardView(
            account: service.account,
            percentUsed: reading.percentUsed,
            detailText: reading.detailText,
            subtitle: service.subtitle,
            isOverLimit: reading.isOverLimit,
            isUnlimited: reading.isUnlimited,
            error: service.error,
            pace: pace
        )
    }

    private func openSettings() {
        SettingsWindow.open(with: openWindow)
    }
}
