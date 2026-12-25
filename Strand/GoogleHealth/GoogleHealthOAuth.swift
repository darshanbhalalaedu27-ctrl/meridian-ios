import Foundation
import AuthenticationServices
import CryptoKit
import Security
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Pure OAuth 2.0 + PKCE (S256) request builders and response parsers for Google Health API v4.
/// Reference:
///   - https://developers.google.com/health/setup
///   - https://developers.google.com/health/scopes
///   - https://developers.google.com/health/migration/data-access
enum GoogleHealthOAuth {
    static let authorizeEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    static let revokeEndpoint = URL(string: "https://oauth2.googleapis.com/revoke")!
    static let defaultSignupURL = "https://fitbit.google.com/auth/signup"

    /// Cryptographically random RFC 7636 PKCE verifier (base64url, 43-128 chars).
    static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        }
        return base64URL(Data(bytes))
    }

    static func codeChallengeS256(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func authorizeURL(
        credentials: GoogleHealthCredentials,
        scopes: [GoogleHealthScope] = GoogleHealthScope.allCases,
        state: String,
        codeChallenge: String,
        forceConsent: Bool = true
    ) -> URL {
        var comps = URLComponents(url: authorizeEndpoint, resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = [
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: credentials.clientId),
            .init(name: "redirect_uri", value: credentials.redirectURI),
            .init(name: "scope", value: scopes.map(\.rawValue).joined(separator: " ")),
            .init(name: "state", value: state),
            .init(name: "code_challenge", value: codeChallenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "access_type", value: "offline"),
            .init(name: "include_granted_scopes", value: "true"),
        ]
        if forceConsent {
            items.append(.init(name: "prompt", value: "consent"))
        }
        comps.queryItems = items
        return comps.url!
    }

    static func tokenExchangeRequest(
        credentials: GoogleHealthCredentials,
        code: String,
        codeVerifier: String
    ) -> URLRequest {
        formPOST(tokenEndpoint, [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": credentials.redirectURI,
            "client_id": credentials.clientId,
            "code_verifier": codeVerifier,
        ])
    }

    static func refreshRequest(
        credentials: GoogleHealthCredentials,
        refreshToken: String
    ) -> URLRequest {
        formPOST(tokenEndpoint, [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": credentials.clientId,
        ])
    }

    static func revokeRequest(token: String) -> URLRequest {
        formPOST(revokeEndpoint, ["token": token])
    }

    static func parseTokenResponse(_ data: Data, existing: GoogleHealthTokens? = nil, now: Date = Date()) throws -> GoogleHealthTokens {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = obj["access_token"] as? String, !access.isEmpty else {
            let detail = String(data: data, encoding: .utf8) ?? "invalid response"
            throw GoogleHealthError.tokenExchangeFailed(detail)
        }
        let refresh = obj["refresh_token"] as? String
        let expiresIn = (obj["expires_in"] as? Double)
            ?? (obj["expires_in"] as? Int).map(Double.init)
            ?? 3600
        let scopeString = obj["scope"] as? String ?? ""
        let parsedScopes = scopeString
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        let expiresAt = now.addingTimeInterval(expiresIn)

        if let existing {
            return existing.updating(
                accessToken: access,
                refreshToken: refresh,
                expiresAt: expiresAt,
                grantedScopes: parsedScopes.isEmpty ? nil : parsedScopes,
                healthUserId: nil
            )
        }
        return GoogleHealthTokens(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: expiresAt,
            grantedScopes: parsedScopes,
            healthUserId: nil
        )
    }

    private static func formPOST(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        req.httpBody = fields
            .sorted { $0.key < $1.key }
            .map { "\(enc($0.key))=\(enc($0.value))" }
            .joined(separator: "&")
            .data(using: .utf8)
        return req
    }
}

/// Interactive ASWebAuthenticationSession OAuth 2.0 + PKCE provider for Google Health API v4.
/// Always uses the system browser context (never an embedded WebView), supporting passkeys and
/// Google Identity Services protections per https://developers.google.com/health/migration/data-access.
final class GoogleHealthOAuthProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let credentials: GoogleHealthCredentials
    private let session: URLSession
    private var anchor: ASPresentationAnchor?

    init(credentials: GoogleHealthCredentials, session: URLSession = .shared) {
        self.credentials = credentials
        self.session = session
    }

    var isConnected: Bool { GoogleHealthTokenStore.isConnected }

    func validAccessToken() async throws -> String {
        guard let tokens = GoogleHealthTokenStore.load() else { throw GoogleHealthError.notConnected }
        if !tokens.isExpired { return tokens.accessToken }
        return try await refreshedAccessToken()
    }

    func refreshedAccessToken() async throws -> String {
        guard let existing = GoogleHealthTokenStore.load(),
              let refresh = existing.refreshToken, !refresh.isEmpty else {
            throw GoogleHealthError.notConnected
        }
        let refreshed = try await exchange(
            GoogleHealthOAuth.refreshRequest(credentials: credentials, refreshToken: refresh),
            existing: existing
        )
        guard GoogleHealthTokenStore.save(refreshed) else {
            throw GoogleHealthError.tokenExchangeFailed("Keychain write failed")
        }
        return refreshed.accessToken
    }

    @MainActor
    func authorize(
        scopes: [GoogleHealthScope] = GoogleHealthScope.allCases,
        forceConsent: Bool = true
    ) async throws -> GoogleHealthTokens {
        self.anchor = Self.resolveAnchor()
        let state = UUID().uuidString
        let verifier = GoogleHealthOAuth.generateCodeVerifier()
        let challenge = GoogleHealthOAuth.codeChallengeS256(for: verifier)
        let authURL = GoogleHealthOAuth.authorizeURL(
            credentials: credentials,
            scopes: scopes,
            state: state,
            codeChallenge: challenge,
            forceConsent: forceConsent
        )

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let webSession = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: credentials.callbackURLScheme
            ) { url, err in
                if let url {
                    cont.resume(returning: url)
                } else if let asErr = err as? ASWebAuthenticationSessionError,
                          asErr.code == .canceledLogin {
                    cont.resume(throwing: GoogleHealthError.authCancelled)
                } else {
                    cont.resume(throwing: GoogleHealthError.authFailed(err?.localizedDescription ?? "cancelled"))
                }
            }
            webSession.presentationContextProvider = self
            webSession.prefersEphemeralWebBrowserSession = false
            if !webSession.start() {
                cont.resume(throwing: GoogleHealthError.authFailed("Couldn't open system sign-in sheet"))
            }
        }

        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
        guard query["state"] == state else {
            throw GoogleHealthError.authFailed("OAuth state mismatch")
        }
        if let err = query["error"], !err.isEmpty {
            if err == "access_denied" { throw GoogleHealthError.zeroConsent }
            throw GoogleHealthError.authFailed(err)
        }
        guard let code = query["code"], !code.isEmpty else {
            throw GoogleHealthError.authFailed("No authorization code returned")
        }

        let existing = GoogleHealthTokenStore.load()
        let tokens = try await exchange(
            GoogleHealthOAuth.tokenExchangeRequest(
                credentials: credentials,
                code: code,
                codeVerifier: verifier
            ),
            existing: existing
        )

        // Enforce Google Health zero-consent rule: at least one googlehealth.* scope must be granted.
        let healthScopes = tokens.grantedScopes.filter { $0.hasPrefix(GoogleHealthScope.scopePrefix) }
        guard !healthScopes.isEmpty else {
            throw GoogleHealthError.zeroConsent
        }

        guard GoogleHealthTokenStore.save(tokens) else {
            throw GoogleHealthError.tokenExchangeFailed("Keychain write failed")
        }
        return tokens
    }

    func revokeAndSignOut() async {
        if let tokens = GoogleHealthTokenStore.load() {
            let toRevoke = tokens.refreshToken ?? tokens.accessToken
            _ = try? await session.data(for: GoogleHealthOAuth.revokeRequest(token: toRevoke))
        }
        GoogleHealthTokenStore.clearTokens()
    }

    private func exchange(_ req: URLRequest, existing: GoogleHealthTokens?) async throws -> GoogleHealthTokens {
        let (data, resp): (Data, URLResponse)
        do { (data, resp) = try await session.data(for: req) }
        catch { throw GoogleHealthError.network(error.localizedDescription) }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw GoogleHealthError.tokenExchangeFailed("HTTP \(code): \(detail)")
        }
        return try GoogleHealthOAuth.parseTokenResponse(data, existing: existing)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor ?? Self.resolveAnchor()
    }

    @MainActor
    private static func resolveAnchor() -> ASPresentationAnchor {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return active?.keyWindow ?? active?.windows.first ?? ASPresentationAnchor()
        #elseif os(macOS)
        return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor()
        #else
        return ASPresentationAnchor()
        #endif
    }
}
