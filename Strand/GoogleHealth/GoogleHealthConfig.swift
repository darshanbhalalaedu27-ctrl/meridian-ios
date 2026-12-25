import Foundation

/// Google Health API v4 OAuth 2.0 scopes requested by Meridian for Fitbit Air and Google wearables.
/// Reference: https://developers.google.com/health/scopes
enum GoogleHealthScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case healthMetricsRead = "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly"
    case sleepRead = "https://www.googleapis.com/auth/googlehealth.sleep.readonly"
    case activityAndFitnessRead = "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly"
    case profileRead = "https://www.googleapis.com/auth/googlehealth.profile.readonly"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .healthMetricsRead:
            return "Heart Rate, HRV & Vitals"
        case .sleepRead:
            return "Sleep & Stages"
        case .activityAndFitnessRead:
            return "Steps, Workouts & Activity"
        case .profileRead:
            return "Google Health Identity"
        }
    }

    var userBenefit: String {
        switch self {
        case .healthMetricsRead:
            return "Reads resting heart rate, intraday heart rate, HRV, SpO2, respiratory rate, and nightly skin temperature from your Fitbit Air to calculate Charge and vitals."
        case .sleepRead:
            return "Reads nightly sleep sessions, naps, and sleep stages (Deep, REM, Light, Awake) for your Night clock, Rest score, and sleep debt."
        case .activityAndFitnessRead:
            return "Reads steps, workouts, calories, distance, active zone minutes, and VO2 max for Move and daily Effort."
        case .profileRead:
            return "Verifies that your Google Account is linked to Google Health before syncing."
        }
    }

    static let scopePrefix = "https://www.googleapis.com/auth/googlehealth"
}

/// Resolved Google Cloud iOS OAuth 2.0 client configuration.
///
/// Supports both:
///   1. Runtime Client ID stored in Keychain (so an unsigned community `.ipa` works without rebuilds), and
///   2. Build-time `GOOGLE_HEALTH_CLIENT_ID` from `Config/GoogleHealthSecrets.xcconfig` / CI secrets.
struct GoogleHealthCredentials: Equatable, Sendable {
    let clientId: String
    let callbackURLScheme: String
    let redirectURI: String

    static func resolve() -> GoogleHealthCredentials? {
        if let override = GoogleHealthTokenStore.loadClientId(),
           let creds = from(clientId: override) {
            return creds
        }
        if let bundled = Bundle.main.object(forInfoDictionaryKey: "GOOGLE_HEALTH_CLIENT_ID") as? String,
           let creds = from(clientId: bundled) {
            return creds
        }
        return nil
    }

    static func from(clientId raw: String) -> GoogleHealthCredentials? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
        let suffix = ".apps.googleusercontent.com"
        guard trimmed.hasSuffix(suffix), trimmed.count > suffix.count else { return nil }
        let prefix = String(trimmed.dropLast(suffix.count))
        let scheme = "com.googleusercontent.apps.\(prefix)"
        // Google OAuth 2.0 for iOS native apps uses the reversed client ID as a custom URI scheme.
        // ASWebAuthenticationSession intercepts this scheme directly without an embedded WebView.
        let redirect = "\(scheme):/oauth2redirect/google"
        return GoogleHealthCredentials(clientId: trimmed, callbackURLScheme: scheme, redirectURI: redirect)
    }
}

/// Errors surfaced by the Google Health OAuth and REST v4 pipeline.
enum GoogleHealthError: LocalizedError, Equatable {
    case missingClientId
    case invalidClientId
    case notConnected
    case authCancelled
    case authFailed(String)
    case zeroConsent
    case accountNotLinked(redirectURI: String)
    case tokenExchangeFailed(String)
    case network(String)
    case badResponse(Int, String)
    case rateLimited
    case decode

    var errorDescription: String? {
        switch self {
        case .missingClientId:
            return "Add your Google Cloud iOS OAuth Client ID first (see Google Health setup steps below)."
        case .invalidClientId:
            return "Client ID must end with .apps.googleusercontent.com (Google Cloud iOS OAuth 2.0 Client ID)."
        case .notConnected:
            return "Google Health is not connected yet."
        case .authCancelled:
            return "Sign-in was cancelled."
        case .authFailed(let detail):
            return "Google sign-in failed: \(detail)"
        case .zeroConsent:
            return "No Google Health permissions were granted. At least one health scope is required to sync your Fitbit Air."
        case .accountNotLinked:
            return "Your Google Account isn't linked to Google Health yet. Open the Google Health app to link your Fitbit account, then try again."
        case .tokenExchangeFailed(let detail):
            return "Couldn't complete Google authorization (\(detail))."
        case .network(let detail):
            return "Network error: \(detail)"
        case .badResponse(let code, let detail):
            return "Google Health API returned HTTP \(code): \(detail)"
        case .rateLimited:
            return "Google Health API rate limit reached. Try syncing again in a minute."
        case .decode:
            return "Couldn't read the response from Google Health API."
        }
    }
}
