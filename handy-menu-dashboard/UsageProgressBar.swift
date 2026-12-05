import SwiftUI

struct UsageProgressBar: View {
    let percentage: Double
    let isOverLimit: Bool
    var pacePercent: Double?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                    .frame(height: 8)

                Capsule()
                    .fill(barGradient)
                    .frame(
                        width: max(0, min(percentage / 100, 1.0)) * geometry.size.width,
                        height: 8
                    )

                if let pacePercent {
                    let markerWidth: CGFloat = 2
                    let fraction = max(0, min(pacePercent / 100, 1.0))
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
        }
        .frame(height: pacePercent == nil ? 8 : 12)
    }

    private var barGradient: some ShapeStyle {
        if isOverLimit {
            return AnyShapeStyle(Color.red)
        }
        if percentage > 90 {
            return AnyShapeStyle(LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing))
        }
        if percentage > 75 {
            return AnyShapeStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
        }
        if percentage > 50 {
            return AnyShapeStyle(LinearGradient(colors: [.green, .yellow], startPoint: .leading, endPoint: .trailing))
        }
        return AnyShapeStyle(LinearGradient(colors: [.green, .green], startPoint: .leading, endPoint: .trailing))
    }
}
