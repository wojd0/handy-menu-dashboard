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
        Self.renderImage(
            lines: lines,
            showsWarning: showsWarning,
            colorScheme: colorScheme,
            displayScale: displayScale
        )
    }

    static func renderImage(
        lines: [MenuBarLine],
        showsWarning: Bool,
        colorScheme: ColorScheme,
        displayScale: CGFloat
    ) -> NSImage? {
        guard !lines.isEmpty || showsWarning else { return nil }

        let columns = MenuBarLayout.columns(from: lines)
        let maximumRowCount = columns.map(\.count).max() ?? 1
        let fontSize: CGFloat = maximumRowCount == 1 ? 12.5 : 10
        let borderWidth: CGFloat = 1.5
        let cornerRadius: CGFloat = maximumRowCount == 1 ? 3.5 : 3
        let horizontalPadding: CGFloat = maximumRowCount == 1 ? 4.5 : 3.5
        let boxHeight: CGFloat = maximumRowCount == 1 ? 18 : 12
        let renderer = ImageRenderer(content:
            HStack(alignment: .center, spacing: 4) {
                ForEach(columns.indices, id: \.self) { columnIndex in
                    let column = columns[columnIndex]
                    let extraBorderHeight = maximumRowCount > 1 && column.count == 1 ? borderWidth / 2 : 0
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(column.indices, id: \.self) { rowIndex in
                            let line = column[rowIndex]
                            let position = MenuBarBoxPosition.position(rowIndex: rowIndex, rowCount: column.count)
                            Text(line.text)
                                .padding(.horizontal, horizontalPadding)
                                .padding(.top, position.hasTopBorder ? borderWidth : borderWidth / 2)
                                .padding(.bottom, position.hasBottomBorder ? borderWidth : borderWidth / 2)
                                .frame(maxWidth: .infinity)
                                .frame(height: boxHeight + extraBorderHeight)
                                .overlay {
                                    MenuBarBoxBorder(
                                        position: position,
                                        cornerRadius: cornerRadius,
                                        lineWidth: borderWidth
                                    )
                                    .stroke(
                                        line.color,
                                        style: StrokeStyle(lineWidth: borderWidth, lineCap: .butt, lineJoin: .round)
                                    )
                                    .clipped()
                                }
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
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

struct MenuBarLine {
    let color: Color
    let text: String
}

enum MenuBarBoxPosition: Equatable {
    case standalone
    case top
    case middle
    case bottom

    static func position(rowIndex: Int, rowCount: Int) -> Self {
        guard rowCount > 1 else { return .standalone }
        if rowIndex == 0 { return .top }
        if rowIndex == rowCount - 1 { return .bottom }
        return .middle
    }

    var hasTopBorder: Bool {
        self == .standalone || self == .top
    }

    var hasBottomBorder: Bool {
        self == .standalone || self == .bottom
    }
}

struct MenuBarBoxBorder: Shape {
    let position: MenuBarBoxPosition
    let cornerRadius: CGFloat
    let lineWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let half = lineWidth / 2
        let minX = rect.minX + half
        let maxX = rect.maxX - half
        let minY = rect.minY + half
        let maxY = rect.maxY - half
        let radius = min(cornerRadius, (maxX - minX) / 2, (rect.height - half) / 2)

        switch position {
        case .standalone:
            let insetRect = rect.insetBy(dx: half, dy: half)
            return Path(roundedRect: insetRect, cornerRadius: min(cornerRadius, insetRect.width / 2, insetRect.height / 2))

        case .top:
            var path = Path()
            path.move(to: CGPoint(x: minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: minX, y: minY + radius))
            path.addArc(
                center: CGPoint(x: minX + radius, y: minY + radius),
                radius: radius,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: maxX - radius, y: minY))
            path.addArc(
                center: CGPoint(x: maxX - radius, y: minY + radius),
                radius: radius,
                startAngle: .degrees(270),
                endAngle: .degrees(0),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: maxX, y: rect.maxY))
            path.closeSubpath()
            return path

        case .middle:
            return Path(CGRect(x: minX, y: rect.minY, width: maxX - minX, height: rect.height))

        case .bottom:
            var path = Path()
            path.move(to: CGPoint(x: minX, y: rect.minY))
            path.addLine(to: CGPoint(x: minX, y: maxY - radius))
            path.addArc(
                center: CGPoint(x: minX + radius, y: maxY - radius),
                radius: radius,
                startAngle: .degrees(180),
                endAngle: .degrees(90),
                clockwise: true
            )
            path.addLine(to: CGPoint(x: maxX - radius, y: maxY))
            path.addArc(
                center: CGPoint(x: maxX - radius, y: maxY - radius),
                radius: radius,
                startAngle: .degrees(90),
                endAngle: .degrees(0),
                clockwise: true
            )
            path.addLine(to: CGPoint(x: maxX, y: rect.minY))
            path.closeSubpath()
            return path
        }
    }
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
