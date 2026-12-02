import SwiftUI

struct SessionUpdateSheet: View {
    let services: ServiceSet
    let accounts: [AccountID]?
    @State private var loginAccount: AccountID?

    var body: some View {
        SessionUpdateDialog(
            services: services,
            accounts: accounts,
            width: 420,
            onWebViewFallback: { loginAccount = $0 },
            onClose: { services.sessionUpdates.consentRequest = nil }
        )
        .sheet(item: $loginAccount) { account in
            if let service = services.service(for: account) {
                ProviderLoginSheet(service: service) {
                    services.setLoginSource(.webView, for: account)
                }
            }
        }
    }
}
