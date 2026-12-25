import Foundation
import Security

/// OAuth 2.0 tokens and granted scope metadata for Google Health API v4.
/// Stored exclusively in iOS/macOS Keychain (never UserDefaults or plain files).
struct GoogleHealthTokens: Equatable, Codable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date
    let grantedScopes: [String]
    let healthUserId: String?

    /// Refresh 90 seconds before expiry (Google access tokens live 1 hour).
    var isExpired: Bool { Date() >= expiresAt.addingTimeInterval(-90) }

    var grantedHealthScopes: Set<GoogleHealthScope> {
        Set(grantedScopes.compactMap(GoogleHealthScope.init(rawValue:)))
    }

    var missingScopes: [GoogleHealthScope] {
        let granted = grantedHealthScopes
        return GoogleHealthScope.allCases.filter { !granted.contains($0) }
    }

    func hasScope(_ scope: GoogleHealthScope) -> Bool {
        grantedScopes.contains(scope.rawValue)
    }

    func updating(accessToken: String, refreshToken: String?, expiresAt: Date,
                  grantedScopes: [String]?, healthUserId: String?) -> GoogleHealthTokens {
        GoogleHealthTokens(
            accessToken: accessToken,
            refreshToken: refreshToken ?? self.refreshToken,
            expiresAt: expiresAt,
            grantedScopes: (grantedScopes?.isEmpty == false ? grantedScopes! : self.grantedScopes),
            healthUserId: healthUserId ?? self.healthUserId
        )
    }
}

/// Keychain Services wrapper for Google Health OAuth tokens and optional runtime iOS Client ID.
enum GoogleHealthTokenStore {
    private static let service = "com.meridian.googlehealth"
    private static let tokenAccount = "oauth-tokens"
    private static let clientIdAccount = "oauth-client-id"

    private static func query(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    @discardableResult
    static func save(_ tokens: GoogleHealthTokens) -> Bool {
        guard let data = try? JSONEncoder().encode(tokens) else { return false }
        return writeData(data, account: tokenAccount)
    }

    static func load() -> GoogleHealthTokens? {
        guard let data = readData(account: tokenAccount) else { return nil }
        return try? JSONDecoder().decode(GoogleHealthTokens.self, from: data)
    }

    static func clearTokens() {
        SecItemDelete(query(account: tokenAccount) as CFDictionary)
    }

    static var isConnected: Bool { load() != nil }

    @discardableResult
    static func saveClientId(_ clientId: String) -> Bool {
        let trimmed = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            clearClientId()
            return true
        }
        guard let data = trimmed.data(using: .utf8) else { return false }
        return writeData(data, account: clientIdAccount)
    }

    static func loadClientId() -> String? {
        guard let data = readData(account: clientIdAccount),
              let s = String(data: data, encoding: .utf8),
              !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }

    static func clearClientId() {
        SecItemDelete(query(account: clientIdAccount) as CFDictionary)
    }

    private static func writeData(_ data: Data, account: String) -> Bool {
        let base = query(account: account)
        SecItemDelete(base as CFDictionary)
        var attrs = base
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attrs as CFDictionary, nil) == errSecSuccess
    }

    private static func readData(account: String) -> Data? {
        var q = query(account: account)
        q[kSecReturnData as String] = kCFBooleanTrue
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }
}
