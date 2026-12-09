import SwiftUI

struct UsageProgressBar: View {
    static let barHeight: CGFloat = 8

    let percentage: Double
    let color: AccountColor
    var pace: UsagePace?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                    .frame(height: Self.barHeight)

                Capsule()
                    .fill(color.color)
                    .overlay {
                        if color.needsOutline {
                            Capsule()
                                .strokeBorder(.primary.opacity(0.35), lineWidth: 1)
                        }
                    }
                    .frame(
                        width: Self.fillWidth(percentage: percentage, totalWidth: geometry.size.width),
                        height: Self.barHeight
                    )

                if let pace {
                    let markerWidth: CGFloat = 2
                    let fraction = max(0, min(pace.expectedPercent / 100, 1.0))
                    let maxOffset = max(0, geometry.size.width - markerWidth)
                    let markerOffset = min(max(fraction * geometry.size.width - markerWidth / 2, 0), maxOffset)

                    Capsule()
                        .fill(.primary)
                        .frame(width: markerWidth, height: 12)
                        .shadow(color: (colorScheme == .dark ? Color.black : Color.white).opacity(0.6), radius: 1)
                        .offset(x: markerOffset)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .frame(height: pace == nil ? Self.barHeight : 12)
        .optionalHelp(pace?.helpText)
    }

    static func fillWidth(percentage: Double, totalWidth: CGFloat) -> CGFloat {
        guard totalWidth > 0 else { return 0 }
        let fraction = max(0, min(percentage / 100, 1.0))
        return min(totalWidth, max(barHeight, fraction * totalWidth))
    }
}

private extension View {
    @ViewBuilder
    func optionalHelp(_ text: String?) -> some View {
        if let text {
            help(text)
        } else {
            self
        }
    }
}
