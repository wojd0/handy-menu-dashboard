import SwiftUI

struct UsageProgressBar: View {
    static let barHeight: CGFloat = 8
    static let markerHeight: CGFloat = 12
    static let darkBackgroundLuminance = 0.5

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
                    let haloWidth: CGFloat = 1
                    let totalWidth = geometry.size.width
                    let fraction = max(0, min(pace.expectedPercent / 100, 1.0))
                    let maxOffset = max(0, totalWidth - markerWidth)
                    let markerOffset = min(max(fraction * totalWidth - markerWidth / 2, 0), maxOffset)
                    let tone = Self.markerTone(
                        markerCenter: markerOffset + markerWidth / 2,
                        fillWidth: Self.fillWidth(percentage: percentage, totalWidth: totalWidth),
                        fillLuminance: color.sRGB.luminance,
                        isDarkMode: colorScheme == .dark
                    )

                    ZStack {
                        Capsule()
                            .fill(tone.halo)
                            .frame(width: markerWidth + haloWidth * 2, height: Self.markerHeight + haloWidth * 2)
                        Capsule()
                            .fill(tone.marker)
                            .frame(width: markerWidth, height: Self.markerHeight)
                    }
                    .frame(width: markerWidth)
                    .offset(x: markerOffset)
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .frame(height: pace == nil ? Self.barHeight : Self.markerHeight)
        .optionalHelp(pace?.helpText)
    }

    static func markerTone(
        markerCenter: CGFloat,
        fillWidth: CGFloat,
        fillLuminance: Double,
        isDarkMode: Bool
    ) -> PaceMarkerTone {
        let backgroundIsDark = markerCenter <= fillWidth
            ? fillLuminance < darkBackgroundLuminance
            : isDarkMode
        return backgroundIsDark ? .light : .dark
    }

    static func fillWidth(percentage: Double, totalWidth: CGFloat) -> CGFloat {
        guard totalWidth > 0 else { return 0 }
        let fraction = max(0, min(percentage / 100, 1.0))
        return min(totalWidth, max(barHeight, fraction * totalWidth))
    }
}

enum PaceMarkerTone: Equatable {
    case light
    case dark

    var marker: Color {
        switch self {
        case .light: .white
        case .dark: .black
        }
    }

    var halo: Color {
        switch self {
        case .light: .black.opacity(0.55)
        case .dark: .white.opacity(0.75)
        }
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
