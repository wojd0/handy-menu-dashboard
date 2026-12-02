import Foundation
@testable import handy_menu_dashboard

struct NetworkFailure: Error {}

func httpResponse(
    for request: URLRequest,
    status: Int = 200,
    data: Data
) throws -> (Data, URLResponse) {
    let response = HTTPURLResponse(
        url: request.url!,
        statusCode: status,
        httpVersion: "HTTP/2",
        headerFields: ["Content-Type": "application/json"]
    )!
    return (data, response)
}

func httpResponse(
    for request: URLRequest,
    status: Int = 200,
    json: Any
) throws -> (Data, URLResponse) {
    try httpResponse(for: request, status: status, data: JSONSerialization.data(withJSONObject: json))
}

final class InMemoryPreferenceStore: PreferenceStoring {
    private var storage: [String: Any] = [:]

    init(_ initial: [String: Any] = [:]) {
        storage = initial
    }

    func object(forKey defaultName: String) -> Any? {
        storage[defaultName]
    }

    func set(_ value: Any?, forKey defaultName: String) {
        storage[defaultName] = value
    }
}

extension AccountID {
    static let cursor = AccountID.legacy(.cursor)
    static let copilot = AccountID.legacy(.copilot)
    static let claude = AccountID.legacy(.claude)
    static let chatgpt = AccountID.legacy(.chatgpt)
    static let antigravity = AccountID.legacy(.antigravity)
}

extension ServiceSet {
    var cursor: CursorService { legacyService(.cursor) }
    var copilot: CopilotService { legacyService(.copilot) }
    var claude: ClaudeService { legacyService(.claude) }
    var chatgpt: ChatGPTService { legacyService(.chatgpt) }
    var antigravity: AntigravityService { legacyService(.antigravity) }

    private func legacyService<Service: UsageDisplaying>(_ provider: Provider) -> Service {
        guard let service = self[.legacy(provider)] as? Service else {
            fatalError("No legacy \(provider.rawValue) account in the test services")
        }
        return service
    }
}

func storedAccounts(_ providers: [Provider]) -> [[String: String]] {
    providers.map { provider in
        [
            "id": provider.rawValue,
            "provider": provider.rawValue,
            "name": provider.displayName,
            "color": AccountColor.providerDefault(provider).storageValue
        ]
    }
}
