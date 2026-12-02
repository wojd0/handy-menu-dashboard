import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

private struct DropIndicator: Equatable {
    let account: AccountID
    let after: Bool
}

struct SettingsView: View {
    let services: ServiceSet
    @AppStorage("menuBarInserted") private var menuBarInserted = true
    @State private var launchAtLogin = false
    @State private var draggedAccount: DraggedAccount?
    @State private var dropIndicator: DropIndicator?
    @State private var cardHeights: [AccountID: CGFloat] = [:]
    @State private var disconnectingAccount: AccountID?
    @State private var disconnectCandidate: Account?

    var body: some View {
        @Bindable var coordinator = services.sessionUpdates

        providersScroll
        .animation(.snappy, value: services.accounts.map(\.id))
        .frame(width: 529)
        .frame(minHeight: 400, idealHeight: 780, maxHeight: 900)
        .sheet(item: $coordinator.consentRequest) { request in
            if let account = request.loginAccount {
                AccountLoginView(services: services, account: account) {
                    services.sessionUpdates.consentRequest = nil
                }
            } else {
                SessionUpdateSheet(services: services, accounts: request.accounts)
            }
        }
        .confirmationDialog(
            disconnectTitle,
            isPresented: Binding(
                get: { disconnectCandidate != nil },
                set: { if !$0 { disconnectCandidate = nil } }
            ),
            titleVisibility: .visible,
            presenting: disconnectCandidate
        ) { account in
            Button("Disconnect", role: .destructive) { disconnect(account.id) }
            Button("Cancel", role: .cancel) {}
        } message: { account in
            Text("\(account.name) and its saved session will be removed from Handy Menu Dashboard.")
        }
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            NSApp.setActivationPolicy(.regular)
        }
        .onDisappear {
            NSApp.setActivationPolicy(.accessory)
            ColorPanelBridge.shared.close()
            services.sessionUpdates.consentRequest = nil
            Task { await services.discardDrafts() }
        }
        .onChange(of: draggedAccount) { _, newValue in
            if newValue == nil {
                withAnimation(.easeOut(duration: 0.1)) { dropIndicator = nil }
            }
        }
        .onChange(of: launchAtLogin) { _, newValue in
            let previousValue = !newValue
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                launchAtLogin = previousValue
            }
        }
    }

    private var providersScroll: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    providerCards
                    Spacer(minLength: 0)
                    Divider()
                    generalSection
                }
                .frame(minHeight: proxy.size.height)
            }
        }
    }

    private var providerCards: some View {
        VStack(spacing: 16) {
                ForEach(connectedServices, id: \.accountID) { service in
                    let account = service.accountID
                    section(for: service)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeights[account] = $0 }
                        .overlay(alignment: .top) { insertionLine(for: account, after: false).offset(y: -10) }
                        .overlay(alignment: .bottom) { insertionLine(for: account, after: true).offset(y: 10) }
                        .opacity(draggedAccount?.id == account ? 0.4 : 1)
                        .onDrop(
                            of: [.text],
                            delegate: AccountDropDelegate(
                                account: account,
                                height: cardHeights[account] ?? 0,
                                draggedAccount: $draggedAccount,
                                dropIndicator: $dropIndicator,
                                onReorder: { services.move($0, onto: $1, after: $2) }
                            )
                        )
                }

                ForEach(unconnectedServices, id: \.accountID) { service in
                    section(for: service)
                }

                AddAccountButtons(isDisabled: isAddingDisabled, onAdd: addAccount)

                if !services.sessionUpdates.pending.isEmpty {
                    Button("Sign in all") {
                        services.sessionUpdates.requestConsent(for: services.sessionUpdates.pending)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(disconnectingAccount != nil || services.sessionUpdates.isHarvesting)
                    .help("Sign in all enabled, logged-out accounts using cookies from your browser")
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

        }
        .padding(20)
    }

    private var isAddingDisabled: Bool {
        disconnectingAccount != nil || services.sessionUpdates.isHarvesting || services.sessionUpdates.consentRequest != nil
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "gearshape")
                Text("General")
                    .font(.headline)
            }

            Toggle("Launch at Login", isOn: $launchAtLogin)
                .toggleStyle(.switch)

            browserCookiesRow

            HStack {
                if menuBarInserted {
                    Label("In menu bar", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                } else {
                    Text("Icon removed from menu bar")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Add to Menu Bar") { menuBarInserted = true }
                    .disabled(menuBarInserted)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var browserCookiesRow: some View {
        @Bindable var coordinator = services.sessionUpdates

        return HStack {
            Text("Browser for sessions")
                .font(.callout)
            Spacer()
            BrowserSourcePicker(title: "", source: $coordinator.source)
                .labelsHidden()
                .fixedSize()
                .disabled(coordinator.isHarvesting)
        }
    }

    @ViewBuilder
    private func section(for service: any UsageDisplaying) -> some View {
        if let claude = service as? ClaudeService {
            claudeCard(claude)
        } else if let antigravity = service as? AntigravityService {
            antigravityCard(antigravity)
        } else if let cursor = service as? CursorService {
            card(cursor)
        } else if let copilot = service as? CopilotService {
            card(copilot)
        } else if let chatgpt = service as? ChatGPTService {
            card(chatgpt)
        }
    }

    private func isPending(_ account: AccountID) -> Bool {
        services.sessionUpdates.pending.contains(account)
    }

    private var isLoginDisabled: Bool { services.sessionUpdates.isHarvesting }

    private func logIn(_ account: AccountID) {
        services.sessionUpdates.requestConsent(for: [account])
    }

    private func rename(_ account: AccountID) -> (String) -> Result<String, AccountNameError> {
        { services.rename(account, to: $0) }
    }

    private func setColor(_ account: AccountID) -> (AccountColor) -> Void {
        { services.setColor($0, for: account) }
    }

    private func card<Service: UsageDisplaying>(_ service: Service) -> some View {
        ProviderSettingsCard(
            service: service,
            draggedAccount: $draggedAccount,
            disconnectingAccount: disconnectingAccount,
            isPending: isPending(service.accountID),
            isLoginDisabled: isLoginDisabled,
            onRename: rename(service.accountID),
            onColorChange: setColor(service.accountID),
            onLogIn: { logIn(service.accountID) },
            onDisconnect: { disconnectCandidate = service.account }
        )
    }

    private func claudeCard(_ service: ClaudeService) -> some View {
        @Bindable var claude = service

        let usagePools = claude.availableUsagePools

        return ProviderSettingsCard(
            service: claude,
            draggedAccount: $draggedAccount,
            disconnectingAccount: disconnectingAccount,
            isPending: isPending(claude.accountID),
            isLoginDisabled: isLoginDisabled,
            onRename: rename(claude.accountID),
            onColorChange: setColor(claude.accountID),
            onLogIn: { logIn(claude.accountID) },
            onDisconnect: { disconnectCandidate = claude.account },
            extra: {
                if usagePools.count > 1 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Usage Pool")
                            .font(.callout)
                        FullWidthSegmentedPicker(
                            label: "Usage Pool",
                            selection: Binding(
                                get: { claude.resolvedUsagePool },
                                set: { claude.usagePool = $0 }
                            ),
                            options: usagePools.map { ($0.label, $0) }
                        )
                    }
                }
            }
        )
    }

    private func antigravityCard(_ antigravity: AntigravityService) -> some View {
        let usagePools = antigravity.availableUsagePools
        let poolRanges = antigravity.availablePoolRanges

        return ProviderSettingsCard(
            service: antigravity,
            draggedAccount: $draggedAccount,
            disconnectingAccount: disconnectingAccount,
            isPending: isPending(antigravity.accountID),
            isLoginDisabled: isLoginDisabled,
            onRename: rename(antigravity.accountID),
            onColorChange: setColor(antigravity.accountID),
            onLogIn: { logIn(antigravity.accountID) },
            onDisconnect: { disconnectCandidate = antigravity.account },
            extra: {
                if usagePools.count > 2 || poolRanges.count > 2 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Menu Bar Usage Pool")
                            .font(.callout)
                        if usagePools.count > 2 {
                            FullWidthSegmentedPicker(
                                label: "Usage Pool Type",
                                selection: Binding(
                                    get: { antigravity.resolvedUsagePool },
                                    set: { antigravity.usagePool = $0 }
                                ),
                                options: usagePools.map { ($0.label, $0) },
                                distribution: .fillProportionally
                            )
                        }
                        if poolRanges.count > 2 {
                            FullWidthSegmentedPicker(
                                label: "Usage Pool Time Range",
                                selection: Binding(
                                    get: { antigravity.resolvedPoolRange },
                                    set: { antigravity.poolRange = $0 }
                                ),
                                options: poolRanges.map { ($0.label, $0) }
                            )
                        }
                    }
                }
            }
        )
    }

    private var disconnectTitle: String {
        "Disconnect \(disconnectCandidate?.name ?? "this account")?"
    }

    private func disconnect(_ account: AccountID) {
        guard disconnectingAccount == nil else { return }
        disconnectingAccount = account

        Task {
            await services.remove(account)
            disconnectingAccount = nil
        }
    }

    private func addAccount(_ provider: Provider) {
        let draft = services.makeDraft(for: provider).accountID
        services.sessionUpdates.requestConsent(for: [draft])
        if services.sessionUpdates.consentRequest?.loginAccount != draft {
            Task { await services.discard(draft) }
        }
    }
}

private extension SettingsView {
    var connectedServices: [any UsageDisplaying] {
        services.services.filter(\.isAuthenticated)
    }

    var unconnectedServices: [any UsageDisplaying] {
        services.services.filter { !$0.isAuthenticated }
    }

    @ViewBuilder
    func insertionLine(for account: AccountID, after: Bool) -> some View {
        if dropIndicator == DropIndicator(account: account, after: after) {
            Capsule()
                .fill(Color.accentColor)
                .frame(height: 3)
                .padding(.horizontal, 4)
        }
    }
}

private struct AccountDropDelegate: DropDelegate {
    let account: AccountID
    let height: CGFloat
    @Binding var draggedAccount: DraggedAccount?
    @Binding var dropIndicator: DropIndicator?
    let onReorder: (AccountID, AccountID, Bool) -> Bool

    func validateDrop(info: DropInfo) -> Bool {
        draggedAccount != nil
    }

    func dropEntered(info: DropInfo) {
        updateIndicator(info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        updateIndicator(info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if dropIndicator?.account == account {
            withAnimation(.easeOut(duration: 0.1)) { dropIndicator = nil }
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            draggedAccount = nil
            withAnimation(.easeOut(duration: 0.1)) { dropIndicator = nil }
        }
        guard let moved = draggedAccount?.id else { return false }
        return onReorder(moved, account, isAfter(info))
    }

    private func updateIndicator(_ info: DropInfo) {
        guard let dragged = draggedAccount?.id, dragged != account else { return }
        let indicator = DropIndicator(account: account, after: isAfter(info))
        if dropIndicator != indicator {
            withAnimation(.easeOut(duration: 0.1)) { dropIndicator = indicator }
        }
    }

    private func isAfter(_ info: DropInfo) -> Bool {
        info.location.y > height / 2
    }
}
