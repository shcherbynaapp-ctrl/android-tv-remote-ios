import Foundation

/// A TV found on the network or added by hand.
struct TVDevice: Codable, Identifiable, Hashable {
    var name: String
    var model: String
    var host: String
    var platform: TVPlatform
    var lastUsed: Date?

    var id: String { "\(platform.rawValue)@\(host)" }
}

/// Remembers the TVs the user has used. Secrets (tokens, keys) live in the Keychain.
final class DeviceStore: ObservableObject {
    @Published private(set) var saved: [TVDevice] = []
    private let key = "savedTVs"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([TVDevice].self, from: data) {
            saved = list
        }
    }

    var last: TVDevice? { saved.max { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) } }

    func remember(_ device: TVDevice) {
        var d = device
        d.lastUsed = Date()
        saved.removeAll { $0.id == d.id }
        saved.insert(d, at: 0)
        persist()
    }

    func rename(_ device: TVDevice, to name: String) {
        guard let i = saved.firstIndex(where: { $0.id == device.id }) else { return }
        saved[i].name = name
        persist()
    }

    func forget(_ device: TVDevice) {
        saved.removeAll { $0.id == device.id }
        Keychain.delete(device.id)
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// Small Keychain wrapper for per-TV secrets (Samsung token, LG client key, Sony PSK, Vizio token).
enum Keychain {
    private static let service = "alltv.secrets"

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String, for account: String) {
        delete(account)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecValueData as String: Data(value.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}
