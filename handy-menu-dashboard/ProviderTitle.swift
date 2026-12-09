import SwiftUI

struct ProviderTitle: View {
    let name: String

    init(name: String) {
        self.name = name
    }

    init(account: Account) {
        self.init(name: account.name)
    }

    var body: some View {
        Text(name)
            .font(.headline)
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
