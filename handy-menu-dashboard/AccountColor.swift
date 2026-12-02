import AppKit
import SwiftUI

nonisolated enum AccountColor: Codable, Hashable, Sendable {
    case providerDefault(Provider)
    case palette(Int)
    case custom(String)

    static let palette: [String] = [
        "#E53935", "#2E7D32", "#FDD835", "#F06292", "#00897B",
        "#3949AB", "#8D6E63", "#C0CA33", "#7B1FA2", "#004D40",
        "#0D1B5E", "#880E4F", "#827717", "#B8860B", "#FFAB91",
        "#69F0AE", "#B39DDB", "#9E9E9E", "#5D4037", "#AED581"
    ]

    static let minimumRandomDistance = 0.15

    init?(storageValue: String) {
        if storageValue.hasPrefix("#"), Self.components(of: storageValue) != nil {
            self = .custom(storageValue.uppercased())
        } else if storageValue.hasPrefix("palette:"), let index = Int(storageValue.dropFirst("palette:".count)),
                  Self.palette.indices.contains(index) {
            self = .palette(index)
        } else if storageValue.hasPrefix("default:"), let provider = Provider(rawValue: String(storageValue.dropFirst("default:".count))) {
            self = .providerDefault(provider)
        } else {
            return nil
        }
    }

    var storageValue: String {
        switch self {
        case .providerDefault(let provider): "default:\(provider.rawValue)"
        case .palette(let index): "palette:\(index)"
        case .custom(let hex): hex
        }
    }

    var nsColor: NSColor {
        switch self {
        case .providerDefault(let provider): provider.accentNSColor
        case .palette(let index): Self.nsColor(hex: Self.palette.indices.contains(index) ? Self.palette[index] : "#9E9E9E")
        case .custom(let hex): Self.nsColor(hex: hex)
        }
    }

    var color: Color {
        switch self {
        case .providerDefault(let provider): provider.accentColor
        case .palette, .custom: Color(nsColor: nsColor)
        }
    }

    var sRGB: SRGB {
        let resolved = nsColor.usingColorSpace(.sRGB) ?? nsColor
        return SRGB(red: Double(resolved.redComponent), green: Double(resolved.greenComponent), blue: Double(resolved.blueComponent))
    }

    var needsOutline: Bool {
        sRGB.luminance > 0.85
    }

    func distance(to other: AccountColor) -> Double {
        sRGB.distance(to: other.sRGB)
    }

    static func hex(from color: NSColor) -> String {
        let resolved = color.usingColorSpace(.sRGB) ?? color
        return hex(red: Double(resolved.redComponent), green: Double(resolved.greenComponent), blue: Double(resolved.blueComponent))
    }

    static func assign(
        for provider: Provider,
        used: [AccountColor],
        random: () -> Double = { Double.random(in: 0...1) }
    ) -> AccountColor {
        let usedHexes = Set(used.map { hex(from: $0.nsColor) })
        let isFree: (AccountColor) -> Bool = { candidate in
            !used.contains(candidate) && !usedHexes.contains(hex(from: candidate.nsColor))
        }
        let preferred = AccountColor.providerDefault(provider)
        if isFree(preferred) { return preferred }
        if let index = palette.indices.first(where: { isFree(.palette($0)) }) {
            return .palette(index)
        }
        let taken = used.map(\.sRGB)
        var fallback: AccountColor?
        for _ in 0..<1_000 {
            let candidate = AccountColor.custom(hex(red: random(), green: random(), blue: random()))
            guard isFree(candidate) else { continue }
            if taken.allSatisfy({ $0.distance(to: candidate.sRGB) >= minimumRandomDistance }) {
                return candidate
            }
            fallback = fallback ?? candidate
        }
        return fallback ?? .custom(hex(red: random(), green: random(), blue: random()))
    }

    private static func hex(red: Double, green: Double, blue: Double) -> String {
        let channels = [red, green, blue].map { Int(($0 * 255).rounded()).clamped(to: 0...255) }
        return String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])
    }

    private static func components(of hex: String) -> SRGB? {
        let digits = hex.dropFirst()
        guard digits.count == 6, let value = Int(digits, radix: 16) else { return nil }
        return SRGB(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    private static func nsColor(hex: String) -> NSColor {
        let rgb = components(of: hex) ?? SRGB(red: 0.62, green: 0.62, blue: 0.62)
        return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}

nonisolated struct SRGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    func distance(to other: SRGB) -> Double {
        let red = self.red - other.red
        let green = self.green - other.green
        let blue = self.blue - other.blue
        return (red * red + green * green + blue * blue).squareRoot()
    }
}

private extension Comparable {
    nonisolated func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
