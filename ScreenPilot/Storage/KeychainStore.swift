import Foundation
import Security
import ScreenPilotCore

struct KeychainStore: Sendable {
    private let service = (Bundle.main.bundleIdentifier ?? "ScreenPilot") + ".provider-keys"
    func load(_ provider: ModelProvider) throws -> String? {
        var query = base(provider)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError.operation(status) }
        return String(data: data, encoding: .utf8)
    }
    func save(_ key: String, for provider: ModelProvider) throws {
        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.count <= 2048,
              !value.contains("\n"), !value.contains("\r") else { throw KeychainError.invalid }
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(base(provider) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let insert = base(provider).merging(attributes) { _, new in new }
            let added = SecItemAdd(insert as CFDictionary, nil)
            guard added == errSecSuccess else { throw KeychainError.operation(added) }
        } else if status != errSecSuccess { throw KeychainError.operation(status) }
    }
    func delete(_ provider: ModelProvider) throws {
        let status = SecItemDelete(base(provider) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.operation(status) }
    }
    private func base(_ provider: ModelProvider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: provider.rawValue, kSecAttrSynchronizable as String: false]
    }
}

enum KeychainError: Error, LocalizedError {
    case operation(OSStatus), invalid
    var errorDescription: String? {
        switch self {
        case .operation: "无法访问设备钥匙串，请解锁设备后重试。"
        case .invalid: "API Key 为空、过长或包含换行，请重新填写。"
        }
    }
}
