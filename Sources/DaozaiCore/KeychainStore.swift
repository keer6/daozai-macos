import Foundation
import Security

public enum KeychainService {
    public static let aiQuota = "com.daozai.macos.ai-quota"
    public static let mail = "com.daozai.macos.mail"
    public static let qweather = "com.daozai.macos.qweather"
}

public enum SecretVaultError: Error, LocalizedError, Equatable, Sendable {
    case invalidInput
    case saveFailed(OSStatus)
    case deleteFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .invalidInput:
            return "凭据参数无效"
        case .saveFailed(let status):
            return "无法安全保存凭据（状态码 \(status)）"
        case .deleteFailed(let status):
            return "清理旧凭据未完成（状态码 \(status)）"
        }
    }
}

public protocol SecretVault: Sendable {
    func save(service: String, account: String, secret: String) throws
    func load(service: String, account: String) -> String?
    func delete(service: String, account: String) throws
}

/// Standard macOS login Keychain wrapper (`kSecClassGenericPassword`).
/// Deliberately omits `kSecUseDataProtectionKeychain` so un-sandboxed SwiftPM / local-signed builds never hit `errSecMissingEntitlement` (-34018).
public final class KeychainSecretVault: SecretVault, @unchecked Sendable {
    public static let shared = KeychainSecretVault()

    public init() {}

    public func save(service: String, account: String, secret: String) throws {
        let trimmedService = service.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedService.isEmpty, !trimmedAccount.isEmpty, let data = secret.data(using: .utf8) else {
            throw SecretVaultError.invalidInput
        }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: trimmedService,
            kSecAttrAccount as String: trimmedAccount
        ]

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let updateAttributes: [String: Any] = [
                kSecValueData as String: data
            ]
            let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttributes as CFDictionary)
            guard updateStatus == errSecSuccess else {
                throw SecretVaultError.saveFailed(updateStatus)
            }
            return
        }
        guard status == errSecSuccess else {
            throw SecretVaultError.saveFailed(status)
        }
    }

    public func load(service: String, account: String) -> String? {
        let trimmedService = service.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedService.isEmpty, !trimmedAccount.isEmpty else { return nil }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: trimmedService,
            kSecAttrAccount as String: trimmedAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func delete(service: String, account: String) throws {
        let trimmedService = service.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedService.isEmpty, !trimmedAccount.isEmpty else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: trimmedService,
            kSecAttrAccount as String: trimmedAccount
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretVaultError.deleteFailed(status)
        }
    }
}

/// Deterministic thread-safe vault for unit tests without touching the user's macOS login Keychain.
public final class InMemorySecretVault: SecretVault, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    public init(initial: [String: String] = [:]) {
        self.storage = initial
    }

    private func compositeKey(service: String, account: String) -> String {
        "\(service)\u{0000}\(account)"
    }

    public func save(service: String, account: String, secret: String) throws {
        guard !service.isEmpty, !account.isEmpty else {
            throw SecretVaultError.invalidInput
        }
        lock.lock()
        defer { lock.unlock() }
        storage[compositeKey(service: service, account: account)] = secret
    }

    public func load(service: String, account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[compositeKey(service: service, account: account)]
    }

    public func delete(service: String, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: compositeKey(service: service, account: account))
    }

    public func allKeys(forService service: String) -> [String] {
        let prefix = "\(service)\u{0000}"
        lock.lock()
        defer { lock.unlock() }
        return storage.keys.compactMap { key in
            key.hasPrefix(prefix) ? String(key.dropFirst(prefix.count)) : nil
        }.sorted()
    }
}

public enum KeychainSlotGenerator {
    /// Generates an opaque 48-character lowercase hex slot reference (24 random bytes).
    public static func generateSlotHex(byteCount: Int = 24) -> String {
        let count = max(16, byteCount)
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            var rng = SystemRandomNumberGenerator()
            for i in 0..<count {
                bytes[i] = UInt8.random(in: 0...255, using: &rng)
            }
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
