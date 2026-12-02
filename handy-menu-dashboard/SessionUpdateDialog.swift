import SwiftUI

struct SessionUpdateDialog: View {
    let services: ServiceSet
    var accounts: [AccountID]?
    var width: CGFloat = 360
    var onWebViewFallback: (AccountID) -> Void = { _ in }
    var onClose: () -> Void = {}

    @State private var isWorking = false
    @State private var selectedProfile: URL?

    private var coordinator: SessionUpdateCoordinator { services.sessionUpdates }

    private var targets: [AccountID] { accounts ?? coordinator.pending }

    private var targetProviders: [Provider] { targets.compactMap { services.service(for: $0)?.provider } }

    private func name(of account: AccountID) -> String {
        services.service(for: account)?.account.name ?? account.provider?.displayName ?? account.rawValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            switch coordinator.phase {
            case .idle, .harvesting:
                requestBody
            case .finished(let results):
                resultsBody(results)
            }
        }
        .padding(18)
        .frame(width: width)
        .onChange(of: coordinator.phase) { _, phase in
            guard case .finished(let results) = phase,
                  !results.isEmpty,
                  results.values.allSatisfy({ $0 == .updated }) else { return }
            coordinator.skip()
            onClose()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(targets.count == 1
                ? "1 account needs updating"
                : "\(targets.count) accounts need updating")
                .font(.headline)
        }
    }

    private var requestBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(targets) { account in
                Text(name(of: account))
                    .font(.callout)
            }

            Divider()

            BrowserSessionForm(
                coordinator: coordinator,
                providers: targetProviders,
                selectedProfile: $selectedProfile,
                isWorking: isWorking
            )

            HStack {
                Button("Cancel") {
                    coordinator.skip()
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Approve") {
                    approve(targets)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isWorking || coordinator.isHarvesting || targets.isEmpty || coordinator.needsProfile(selectedProfile))
            }
        }
    }

    private func resultsBody(_ results: [AccountID: SessionUpdateCoordinator.HarvestResult]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HarvestResultsView(
                services: services,
                targets: targets,
                results: results,
                selectedProfile: selectedProfile,
                onWebViewFallback: onWebViewFallback
            )

            HStack {
                Button("Try Again") { coordinator.skip() }
                Spacer()
                Button("Close") {
                    coordinator.skip()
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func approve(_ accounts: [AccountID]) {
        isWorking = true
        Task {
            await coordinator.approve(accounts, selectedProfile: selectedProfile)
            isWorking = false
        }
    }
}
