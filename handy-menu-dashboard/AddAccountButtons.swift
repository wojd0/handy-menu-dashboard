import SwiftUI

struct AddAccountButtons: View {
    var isDisabled = false
    let onAdd: (Provider) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add Account")
                .font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                buttons
            }
            .disabled(isDisabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        ForEach(Provider.allCases) { provider in
            Button {
                onAdd(provider)
            } label: {
                HStack(spacing: 4) {
                    Text(provider.displayName)
                    Image(systemName: "plus")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .help("Add a \(provider.displayName) account")
        }
    }
}
