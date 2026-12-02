import SwiftUI

struct ProviderTitle: View {
    let name: String
    let color: AccountColor

    init(name: String, color: AccountColor) {
        self.name = name
        self.color = color
    }

    init(account: Account) {
        self.init(name: account.name, color: account.color)
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.headline)

            AccountColorDot(color: color, size: 8)
                .accessibilityHidden(true)
        }
    }
}

struct AccountColorDot: View {
    let color: AccountColor
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color.color)
            .frame(width: size, height: size)
            .overlay {
                if color.needsOutline {
                    Circle()
                        .strokeBorder(.primary.opacity(0.35), lineWidth: 1)
                }
            }
    }
}
