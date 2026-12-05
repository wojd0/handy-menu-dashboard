import SwiftUI

struct UsagePaceIcon: View {
    let pace: UsagePace

    var body: some View {
        Image(pace.iconAssetName)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 15, height: 15)
            .foregroundStyle(.secondary)
            .help(pace.helpText)
            .accessibilityLabel(pace.helpText)
    }
}
