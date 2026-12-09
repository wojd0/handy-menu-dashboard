import SwiftUI

@main
struct HandyMenuDashboardApp: App {
    @State private var services: ServiceSet
    @AppStorage("menuBarInserted") private var menuBarInserted = true

    init() {
        let services = AppRuntime.makeServices()
        _services = State(initialValue: services)
        MenuBarDisplayMode.migrateLegacyPreferences()
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $menuBarInserted) {
            DashboardView(services: services)
        } label: {
            MenuBarLabel(services: services)
        }
        .menuBarExtraStyle(.window)

        WindowGroup("Settings", id: SettingsWindow.id) {
            SettingsView(services: services)
                .windowMinimizeBehavior(.disabled)
                .windowFullScreenBehavior(.disabled)
                .background(CloseOnlyWindowButtons())
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

struct MenuBarLabel: View {
    let services: ServiceSet
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        content
            .onAppear {
                let coordinator = services.sessionUpdates
                coordinator.onNotificationOpened = { [openWindow] in
                    SettingsWindow.open(with: openWindow)
                    coordinator.requestConsent()
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let lines = services.services
            .map { MenuBarLine(color: $0.account.color.color, text: $0.menuBarText) }
            .filter { !$0.text.isEmpty }
        let showsWarning = !services.sessionUpdates.pending.isEmpty

        if let image = renderImage(lines: lines, showsWarning: showsWarning) {
            Image(nsImage: image)
                .renderingMode(.original)
        } else {
            Text("Usage")
                .font(.caption2)
        }
    }

    private func renderImage(lines: [MenuBarLine], showsWarning: Bool) -> NSImage? {
        guard !lines.isEmpty || showsWarning else { return nil }

        let columns = MenuBarLayout.columns(from: lines)
        let maximumRowCount = columns.map(\.count).max() ?? 1
        let fontSize: CGFloat = maximumRowCount == 1 ? 11 : 9
        let borderWidth: CGFloat = 1
        let cornerRadius: CGFloat = maximumRowCount == 1 ? 3 : 2.5
        let horizontalPadding: CGFloat = maximumRowCount == 1 ? 3.5 : 2.5
        let verticalPadding: CGFloat = maximumRowCount == 1 ? 1 : 0
        let rowSpacing: CGFloat = 1
        let renderer = ImageRenderer(content:
            HStack(alignment: .center, spacing: 4) {
                ForEach(columns.indices, id: \.self) { columnIndex in
                    VStack(alignment: .leading, spacing: rowSpacing) {
                        ForEach(columns[columnIndex].indices, id: \.self) { rowIndex in
                            let line = columns[columnIndex][rowIndex]
                            Text(line.text)
                                .padding(.horizontal, horizontalPadding)
                                .padding(.vertical, verticalPadding)
                                .overlay {
                                    RoundedRectangle(cornerRadius: cornerRadius)
                                        .strokeBorder(line.color, lineWidth: borderWidth)
                                }
                        }
                    }
                }

                if showsWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: fontSize))
                        .foregroundStyle(.yellow)
                }
            }
            .font(.system(size: fontSize))
            .monospacedDigit()
            .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
        )
        renderer.scale = displayScale

        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = false
        return image
    }
}

private struct MenuBarLine {
    let color: Color
    let text: String
}

enum MenuBarLayout {
    static func columns<Element>(from items: [Element]) -> [[Element]] {
        guard !items.isEmpty else { return [] }
        guard items.count > 2 else { return [items] }

        var columns: [[Element]] = []
        var nextIndex = 0

        if !items.count.isMultiple(of: 2) {
            columns.append([items[0]])
            nextIndex = 1
        }

        while nextIndex < items.count {
            columns.append(Array(items[nextIndex..<min(nextIndex + 2, items.count)]))
            nextIndex += 2
        }

        return columns
    }
}
