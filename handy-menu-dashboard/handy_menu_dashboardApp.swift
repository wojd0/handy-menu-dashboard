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
    @AppStorage(Provider.orderStorageKey) private var providerOrderRaw = Provider.defaultOrderRaw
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
        let lines = Provider.ordered(from: providerOrderRaw)
            .map { MenuBarLine(provider: $0, text: services[$0].menuBarText) }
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
        let fontSize = min(11, 21 / CGFloat(maximumRowCount))
        let pixelLength = 1 / displayScale
        let underlineHeight = pixelLength
        let underlineSpacing = pixelLength
        let underlineDecorationHeight = underlineHeight + underlineSpacing
        let columnHeight = (fontSize * 1.2 + underlineDecorationHeight) * CGFloat(maximumRowCount)
        let renderer = ImageRenderer(content:
            HStack(alignment: .top, spacing: 4) {
                ForEach(columns.indices, id: \.self) { columnIndex in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(columns[columnIndex].indices, id: \.self) { rowIndex in
                            let line = columns[columnIndex][rowIndex]
                            Text(line.text)
                                .padding(.bottom, underlineDecorationHeight)
                                .overlay(alignment: .bottom) {
                                    Rectangle()
                                        .fill(line.provider.accentColor)
                                        .frame(height: underlineHeight)
                                }
                        }
                    }
                    .frame(height: columnHeight, alignment: .center)
                }

                if showsWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: fontSize))
                        .foregroundStyle(.yellow)
                        .frame(height: columnHeight, alignment: .center)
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
    let provider: Provider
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
