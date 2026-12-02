import Foundation

struct KeychainKey: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    static let cursorCookies = KeychainKey(rawValue: "com.wojd0.dashboard.cursorCookies")
    static let copilotCookies = KeychainKey(rawValue: "com.wojd0.dashboard.copilotCookies")
    static let claudeCookies = KeychainKey(rawValue: "com.wojd0.dashboard.claudeCookies")
    static let chatGPTCookies = KeychainKey(rawValue: "com.wojd0.dashboard.chatGPTCookies")
    static let antigravityCookies = KeychainKey(rawValue: "com.wojd0.dashboard.antigravityCookies")
}

protocol KeychainStoring {
    func save(key: KeychainKey, data: Data)
    func load(key: KeychainKey) -> Data?
    func delete(key: KeychainKey)
}

struct DisabledKeychainStore: KeychainStoring {
    func save(key: KeychainKey, data: Data) {}

    func load(key: KeychainKey) -> Data? { nil }

    func delete(key: KeychainKey) {}
}

extension KeychainStoring {
    func saveString(key: KeychainKey, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        save(key: key, data: data)
    }

    func loadString(key: KeychainKey) -> String? {
        guard let data = load(key: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
