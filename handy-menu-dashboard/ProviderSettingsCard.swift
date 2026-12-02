import SwiftUI

struct ProviderSettingsCard<Service: UsageDisplaying, Extra: View>: View {
    @Bindable var service: Service
    @Binding var draggedAccount: DraggedAccount?
    let disconnectingAccount: AccountID?
    var isPending: Bool = false
    var isLoginDisabled: Bool = false
    let onRename: (String) -> Result<String, AccountNameError>
    let onColorChange: (AccountColor) -> Void
    let onLogIn: () -> Void
    let onDisconnect: () -> Void
    @ViewBuilder let extra: Extra
    @State private var colorAnchor = ColorPanelAnchor.Reference()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if service.isAuthenticated {
                    dragHandle
                }
                AccountNameField(account: service.account, onRename: onRename)
                if isPending {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .help("Session needs updating")
                }
                Spacer(minLength: 8)
                colorButton
            }

            if service.isAuthenticated {
                usageBarsMenu

                HStack {
                    Text("Show in menu bar widget")
                        .font(.callout)
                    Spacer()
                    Toggle("", isOn: $service.isEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                extra

                VStack(alignment: .leading, spacing: 6) {
                    Text("Menu Bar Widget Unit")
                        .font(.callout)
                    FullWidthSegmentedPicker(
                        label: "Menu Bar Widget Unit",
                        selection: displayModeSelection,
                        options: displayModeOptions
                    )
                }
            }

            HStack {
                Spacer()
                Button("Disconnect", action: onDisconnect)
                    .buttonStyle(.bordered)
                    .disabled(isBusy)
                logInButton
                    .disabled(isBusy || isLoginDisabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var logInButton: some View {
        if isPending {
            Button(logInTitle, action: onLogIn)
                .buttonStyle(.borderedProminent)
        } else {
            Button(logInTitle, action: onLogIn)
                .buttonStyle(.bordered)
        }
    }

    private var logInTitle: String { service.isAuthenticated ? "Login Details" : "Log In" }

    private var colorButton: some View {
        Button {
            let account = service.account
            ColorPanelBridge.shared.open(for: account.id, color: account.color.nsColor, near: colorAnchor.screenFrame) { color in
                onColorChange(.custom(AccountColor.hex(from: color)))
            }
        } label: {
            HStack(spacing: 6) {
                Text("Color:")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                AccountColorDot(color: service.account.color, size: 14)
                    .background(ColorPanelAnchor(reference: colorAnchor))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change color")
        .accessibilityLabel("Change color")
    }

    private var provider: Provider { service.provider }

    private var displayModeOptions: [(title: String, value: MenuBarDisplayMode)] {
        let percentOptions: [(title: String, value: MenuBarDisplayMode)] = [
            ("% Used", .percentUsed),
            ("% Remaining", .percentRemaining)
        ]
        guard let monetaryLabel = provider.monetaryLabel else { return percentOptions }
        return [(monetaryLabel, .monetary)] + percentOptions
    }

    private var displayModeSelection: Binding<MenuBarDisplayMode> {
        Binding(
            get: {
                let mode = service.menuBarDisplayMode
                return mode == .monetary && provider.monetaryLabel == nil ? .percentUsed : mode
            },
            set: { service.menuBarDisplayMode = $0 }
        )
    }

    @ViewBuilder
    private var usageBarsMenu: some View {
        let bars = service.usageBars
        if !bars.isEmpty {
            HStack {
                Text("Usage bars in menu bar popup")
                    .font(.callout)
                Spacer()
                Menu(usageBarsSummary(bars)) {
                    ForEach(Array(usageBarSections(bars).enumerated()), id: \.offset) { _, section in
                        if let title = section.title {
                            Section(title) {
                                usageBarToggles(section.bars)
                            }
                        } else {
                            usageBarToggles(section.bars)
                        }
                    }
                }
                .menuIndicator(.visible)
                .fixedSize()
            }
        }
    }

    private func usageBarToggles(_ bars: [UsageBar]) -> some View {
        ForEach(bars) { bar in
            Toggle(bar.title, isOn: Binding(
                get: { service.showsUsageBar(bar.id) },
                set: { service.setUsageBar(bar.id, shown: $0) }
            ))
        }
    }

    private func usageBarSections(_ bars: [UsageBar]) -> [(title: String?, bars: [UsageBar])] {
        bars.reduce(into: []) { sections, bar in
            if let last = sections.indices.last, sections[last].title == bar.section {
                sections[last].bars.append(bar)
            } else {
                sections.append((bar.section, [bar]))
            }
        }
    }

    private func usageBarsSummary(_ bars: [UsageBar]) -> String {
        let shown = bars.filter { service.showsUsageBar($0.id) }.count
        switch shown {
        case bars.count: return "All"
        case 0: return "None"
        default: return "\(shown) of \(bars.count)"
        }
    }

    private var isBusy: Bool { disconnectingAccount != nil }

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.title3)
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
            .help("Drag to reorder")
            .onDrag {
                let dragged = DraggedAccount(id: service.accountID)
                draggedAccount = dragged
                let binding = $draggedAccount
                return DragSessionItemProvider(text: dragged.id.rawValue) {
                    Task { @MainActor in
                        if binding.wrappedValue == dragged {
                            binding.wrappedValue = nil
                        }
                    }
                }
            } preview: {
                Text(service.account.name)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
            .onHover { hovering in
                if hovering {
                    NSCursor.openHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
    }
}

extension ProviderSettingsCard where Extra == EmptyView {
    init(
        service: Service,
        draggedAccount: Binding<DraggedAccount?>,
        disconnectingAccount: AccountID?,
        isPending: Bool = false,
        isLoginDisabled: Bool = false,
        onRename: @escaping (String) -> Result<String, AccountNameError>,
        onColorChange: @escaping (AccountColor) -> Void,
        onLogIn: @escaping () -> Void,
        onDisconnect: @escaping () -> Void
    ) {
        self.init(
            service: service,
            draggedAccount: draggedAccount,
            disconnectingAccount: disconnectingAccount,
            isPending: isPending,
            isLoginDisabled: isLoginDisabled,
            onRename: onRename,
            onColorChange: onColorChange,
            onLogIn: onLogIn,
            onDisconnect: onDisconnect,
            extra: { EmptyView() }
        )
    }
}

private struct AccountNameField: View {
    let account: Account
    let onRename: (String) -> Result<String, AccountNameError>
    @State private var text = ""
    @State private var error: AccountNameError?
    @State private var isEditing = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isEditing {
                TextField("Account name", text: $text)
                    .textFieldStyle(.plain)
                    .font(.headline)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .focused($isFocused)
                    .onSubmit { isFocused = false }
                    .onExitCommand {
                        text = account.name
                        isFocused = false
                    }
                    .onAppear { isFocused = true }
                    .onOutsideClick { isFocused = false }
            } else {
                Text(account.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        text = account.name
                        isEditing = true
                    }
                    .help("Rename account")
            }

            if let error {
                Text(error.message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { text = account.name }
        .onChange(of: account.name) { _, name in
            if !isFocused { text = name }
        }
        .onChange(of: isFocused) { _, focused in
            guard !focused else { return }
            commit()
            isEditing = false
        }
        .task(id: error) {
            guard error != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            error = nil
        }
    }

    private func commit() {
        guard text != account.name else { return }
        switch onRename(text) {
        case .success(let name):
            text = name
            error = nil
        case .failure(let failure):
            error = failure
            text = account.name
        }
    }
}

private struct OutsideClickMonitor: ViewModifier {
    let action: () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
                    if let editor = event.window?.firstResponder as? NSTextView, editor.isFieldEditor {
                        let field = (editor.delegate as? NSView) ?? editor
                        let point = field.convert(event.locationInWindow, from: nil)
                        if !field.bounds.contains(point) {
                            event.window?.makeFirstResponder(nil)
                            action()
                        }
                    }
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

private extension View {
    func onOutsideClick(_ action: @escaping () -> Void) -> some View {
        modifier(OutsideClickMonitor(action: action))
    }
}
