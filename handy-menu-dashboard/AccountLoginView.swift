import SwiftUI

enum AccountLoginStep: Equatable {
    case choose
    case browser

    enum Content: Equatable {
        case choose
        case consent
        case results([AccountID: SessionUpdateCoordinator.HarvestResult])
        case done
    }

    func content(for phase: SessionUpdateCoordinator.Phase, account: AccountID) -> Content {
        guard self == .browser else { return .choose }
        switch phase {
        case .idle, .harvesting:
            return .consent
        case .finished(let results):
            return results[account] == .updated ? .done : .results(results)
        }
    }
}

struct AccountLoginView: View {
    let services: ServiceSet
    let account: AccountID
    var onClose: () -> Void = {}

    @State private var name: String
    @State private var step: AccountLoginStep = .choose
    @State private var selectedProfile: URL?
    @State private var isWorking = false
    @State private var showsWebLogin = false
    @State private var webLoginSucceeded = false
    @State private var isCompleted = false
    private let isNewAccount: Bool
    private let wasAuthenticated: Bool

    init(services: ServiceSet, account: AccountID, onClose: @escaping () -> Void = {}) {
        self.services = services
        self.account = account
        self.onClose = onClose
        let service = services.service(for: account)
        _name = State(initialValue: service?.account.name ?? "")
        isNewAccount = service?.account.isDraft ?? false
        wasAuthenticated = service?.isAuthenticated ?? false
    }

    private var coordinator: SessionUpdateCoordinator { services.sessionUpdates }

    private var service: (any UsageDisplaying)? { services.service(for: account) }

    private var nameValidation: Result<String, AccountNameError> { services.validateName(name, for: account) }

    private var isNameValid: Bool {
        if case .success = nameValidation { return true }
        return false
    }

    private var content: AccountLoginStep.Content { step.content(for: coordinator.phase, account: account) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            switch isCompleted ? .done : content {
            case .choose:
                chooseBody
            case .consent:
                consentBody
            case .results(let results):
                resultsBody(results)
            case .done:
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onChange(of: content) { _, content in
            if content == .done { complete() }
        }
        .sheet(isPresented: $showsWebLogin, onDismiss: webLoginDidClose) {
            if let service {
                ProviderLoginSheet(service: service, onAuthenticated: webLoginDidSucceed)
            }
        }
        .onDisappear(perform: discardDraft)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isNewAccount {
                HStack(spacing: 6) {
                    Text("Logging into")
                        .font(.headline)
                    TextField("Account name", text: $name)
                        .textFieldStyle(.plain)
                        .font(.headline)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
                        .disabled(isWorking || coordinator.isHarvesting)
                }

                if case .failure(let error) = nameValidation {
                    Text(error.message)
                        .foregroundStyle(.red)
                }
            } else {
                Text(wasAuthenticated ? "\(name) login details" : "Logging into \(name)")
                    .font(.headline)

                statusNote
            }
        }
    }

    private var statusNote: some View {
        Text(services.loginStatus(for: account).title(source: service?.account.loginSource))
            .foregroundStyle(.secondary)
    }

    private var chooseBody: some View {
        HStack {
            Button("Cancel", action: close)
                .keyboardShortcut(.cancelAction)

            Spacer()

            Button("Log in here", action: openWebLogin)
                .disabled(!isNameValid)

            Button("Use session from browser") {
                coordinator.skip()
                step = .browser
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!isNameValid)
        }
    }

    private var consentBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrowserSessionForm(
                coordinator: coordinator,
                providers: service.map { [$0.provider] } ?? [],
                selectedProfile: $selectedProfile,
                isWorking: isWorking
            )

            HStack {
                Button("Back") { step = .choose }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isWorking || coordinator.isHarvesting)

                Spacer()

                Button("Approve", action: approve)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isWorking || coordinator.isHarvesting || !isNameValid || coordinator.needsProfile(selectedProfile))
            }
        }
    }

    private func resultsBody(_ results: [AccountID: SessionUpdateCoordinator.HarvestResult]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HarvestResultsView(
                services: services,
                targets: [account],
                results: results,
                selectedProfile: selectedProfile,
                onWebViewFallback: { _ in openWebLogin() }
            )

            HStack {
                Button("Cancel", action: close)
                    .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Try Again") { coordinator.skip() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(coordinator.isHarvesting)
            }
        }
    }

    private func openWebLogin() {
        webLoginSucceeded = false
        showsWebLogin = true
    }

    private func webLoginDidSucceed() {
        services.setLoginSource(.webView, for: account)
        webLoginSucceeded = true
    }

    private func webLoginDidClose() {
        if webLoginSucceeded { complete() }
    }

    private func approve() {
        isWorking = true
        Task {
            await coordinator.approve([account], selectedProfile: selectedProfile)
            isWorking = false
        }
    }

    private func complete() {
        guard !isCompleted else { return }
        isCompleted = true
        if case .failure = services.completeLogin(account, name: name), let service, service.account.isDraft {
            services.completeLogin(account, name: services.defaultName(for: service.provider))
        }
        coordinator.skip()
        onClose()
    }

    private func close() {
        coordinator.skip()
        onClose()
    }

    private func discardDraft() {
        guard service?.account.isDraft == true else { return }
        let services = services
        let account = account
        Task { await services.discard(account) }
    }
}
