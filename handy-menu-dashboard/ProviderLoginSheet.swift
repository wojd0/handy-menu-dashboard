import SwiftUI

struct ProviderLoginSheet: View {
    let service: any UsageDisplaying
    var onAuthenticated: () -> Void = {}

    var body: some View {
        if let cursor = service as? CursorService {
            CursorLoginView(cursorService: cursor, onAuthenticated: onAuthenticated)
        } else if let copilot = service as? CopilotService {
            ValidatingLoginView(provider: .copilot, account: copilot.accountID, onAuthenticated: onAuthenticated) {
                await copilot.authenticate(with: $0)
            }
        } else if let claude = service as? ClaudeService {
            ClaudeLoginView(claudeService: claude, onAuthenticated: onAuthenticated)
        } else if let chatgpt = service as? ChatGPTService {
            ValidatingLoginView(provider: .chatgpt, account: chatgpt.accountID, onAuthenticated: onAuthenticated) {
                await chatgpt.authenticate(with: $0)
            }
        } else if let antigravity = service as? AntigravityService {
            ValidatingLoginView(provider: .antigravity, account: antigravity.accountID, onAuthenticated: onAuthenticated) {
                await antigravity.authenticate(with: $0)
            }
        }
    }
}
