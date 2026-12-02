import AppKit
import SwiftUI

struct BrowserSessionForm: View {
    let coordinator: SessionUpdateCoordinator
    let providers: [Provider]
    @Binding var selectedProfile: URL?
    var isWorking = false
    var home: URL = BrowserHome.current

    var body: some View {
        @Bindable var coordinator = coordinator

        VStack(alignment: .leading, spacing: 14) {
            BrowserSourcePicker(title: "Browser", source: $coordinator.source)
                .disabled(isWorking)

            if let browser = coordinator.resolvedBrowser, let root = browser.engine(home: home).profileRoot {
                BrowserProfilePicker(browser: browser, root: root, selection: $selectedProfile)
                    .id(browser)
                    .disabled(isWorking)
            }

            CookieAccessDetails(providers: providers, browser: coordinator.resolvedBrowser, home: home)
        }
    }
}

extension SessionUpdateCoordinator {
    func supportsProfiles(home: URL = BrowserHome.current) -> Bool {
        resolvedBrowser?.engine(home: home).profileRoot != nil
    }

    func needsProfile(_ selectedProfile: URL?, home: URL = BrowserHome.current) -> Bool {
        supportsProfiles(home: home) && selectedProfile == nil
    }

    func approve(_ accounts: [AccountID], selectedProfile: URL?, home: URL = BrowserHome.current) async {
        await approve(accounts, profile: supportsProfiles(home: home) ? selectedProfile : nil)
    }
}

struct HarvestResultsView: View {
    let services: ServiceSet
    let targets: [AccountID]
    let results: [AccountID: SessionUpdateCoordinator.HarvestResult]
    let selectedProfile: URL?
    var onWebViewFallback: (AccountID) -> Void = { _ in }
    var home: URL = BrowserHome.current

    @State private var manualError: String?
    @State private var browserError: String?

    private var coordinator: SessionUpdateCoordinator { services.sessionUpdates }

    private var targetProviders: [Provider] { targets.compactMap { services.service(for: $0)?.provider } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(orderedKeys) { account in
                resultRow(account, result: results[account])
            }

            if needsManual {
                manualSection
            }

            if results.values.contains(where: { $0 != .updated }) {
                Text("After signing in using \(browserName), return here and choose Try Again to import fresh cookies. "
                    + "Use the same browser profile selected for import.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let browserError {
                Text(browserError).foregroundStyle(.red)
            }
        }
    }

    private var orderedKeys: [AccountID] {
        let ordered = targets.filter { results[$0] != nil }
        return ordered + results.keys.filter { !ordered.contains($0) }.sorted { $0.rawValue < $1.rawValue }
    }

    private var needsManual: Bool {
        results.values.contains { $0 == .accessDenied || $0 == .keyDenied }
    }

    private var browserName: String {
        coordinator.resolvedBrowser.map { "your \($0.displayName)" } ?? "your browser"
    }

    private func name(of account: AccountID) -> String {
        services.service(for: account)?.account.name ?? account.provider?.displayName ?? account.rawValue
    }

    @ViewBuilder
    private func resultRow(_ account: AccountID, result: SessionUpdateCoordinator.HarvestResult?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(name(of: account))
                Spacer()
                switch result {
                case .updated:
                    Text("Updated").foregroundStyle(.secondary)
                case .notSignedInBrowser:
                    Text("Not signed in").foregroundStyle(.orange)
                case .rejected(let message), .failed(let message):
                    Text(message).foregroundStyle(.red)
                case .accessDenied, .keyDenied:
                    Text("Access blocked").foregroundStyle(.orange)
                case .none:
                    EmptyView()
                }
            }

            if let result, result != .updated {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        signInOptions(account)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        signInOptions(account)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func signInOptions(_ account: AccountID) -> some View {
        Button("Log in here") { onWebViewFallback(account) }
        Button("Sign in using \(browserName)") { signInUsingBrowser(account) }
    }

    private func signInUsingBrowser(_ account: AccountID) {
        browserError = nil
        guard let provider = services.service(for: account)?.provider,
              let browser = coordinator.resolvedBrowser,
              let applicationURL = DefaultBrowser.applicationURL(for: browser) else {
            browserError = "Could not open the selected browser. Choose Try Again to select another browser."
            return
        }
        Task {
            do {
                _ = try await NSWorkspace.shared.open(
                    [provider.harvest.startURL],
                    withApplicationAt: applicationURL,
                    configuration: NSWorkspace.OpenConfiguration()
                )
            } catch {
                browserError = "Could not open \(browser.displayName). Open it manually to sign in, then choose Try Again."
            }
        }
    }

    @ViewBuilder
    private var manualSection: some View {
        if let browser = coordinator.resolvedBrowser {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("\(browser.displayName) blocked direct access. Run this in Terminal, then import:")
                    .foregroundStyle(.secondary)

                let command = ManualCookieImport.command(
                    for: browser,
                    filters: targetProviders.map { $0.harvest.domainMatch },
                    home: home,
                    profile: selectedProfile
                )
                Text(command)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

                HStack {
                    Button("Copy Command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                    Button("Import from Clipboard") { importFromClipboard(browser) }
                    if browser == .safari {
                        Button("Grant Full Disk Access") { openFullDiskAccess() }
                    }
                }

                if let manualError {
                    Text(manualError).foregroundStyle(.red)
                }
            }
        }
    }

    private func importFromClipboard(_ browser: Browser) {
        manualError = nil
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            manualError = "Clipboard is empty. Run the command first."
            return
        }
        NSPasteboard.general.clearContents()
        let cookies: [BrowserCookie]
        do {
            cookies = try ManualCookieImport.parse(text, browser: browser, home: home)
        } catch {
            manualError = "Could not read the pasted cookies."
            return
        }
        Task {
            await coordinator.adopt(cookies.httpCookies, for: targets, from: browser)
        }
    }

    private func openFullDiskAccess() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
