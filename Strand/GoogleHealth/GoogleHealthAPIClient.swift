import Foundation

/// Authenticated user identity from `GET https://health.googleapis.com/v4/users/me/identity`.
/// Reference: https://developers.google.com/health/reference/rest/v4/users/getIdentity
struct GoogleHealthIdentity: Equatable, Sendable {
    let name: String
    let healthUserId: String
    let legacyUserId: String?
}

/// Supported Google Health API data source family filters.
enum GoogleHealthSourceFamily: String, CaseIterable, Sendable {
    /// Includes data from Google and Fitbit wearable tracker devices (such as Fitbit Air & Pixel Watch).
    case googleWearables = "users/me/dataSourceFamilies/google-wearables"
    /// Includes data from all available sources in Google Health.
    case allSources = "users/me/dataSourceFamilies/all-sources"

    var label: String {
        switch self {
        case .googleWearables: return "Fitbit & Google Wearables only"
        case .allSources: return "All Google Health sources"
        }
    }
}

/// REST client for the official Google Health API v4 (`https://health.googleapis.com/v4`).
///
/// Implements:
///   - `GET /users/me/identity` (including HTTP 400 `FAILED_PRECONDITION` / `ACCOUNT_NOT_LINKED`)
///   - `GET /users/me/dataTypes/{dataType}/dataPoints:reconcile` (automatic `nextPageToken` pagination)
///   - `POST /users/me/dataTypes/{dataType}/dataPoints:dailyRollUp` (civil-date daily aggregations)
///   - Automatic 401 refresh-once and 429 exponential backoff.
///
/// References:
///   - https://developers.google.com/health/reference/rest/v4/users/getIdentity
///   - https://developers.google.com/health/reference/rest/v4/users.dataTypes.dataPoints/reconcile
///   - https://developers.google.com/health/reference/rest/v4/users.dataTypes.dataPoints/dailyRollUp
final class GoogleHealthAPIClient {
    static let baseURL = "https://health.googleapis.com/v4"

    private let auth: GoogleHealthOAuthProvider
    private let session: URLSession
    private let maxPages = 400

    init(auth: GoogleHealthOAuthProvider, session: URLSession = .shared) {
        self.auth = auth
        self.session = session
    }

    /// Calls `GET https://health.googleapis.com/v4/users/me/identity`.
    /// Detects HTTP 400 `FAILED_PRECONDITION` + `ErrorInfo.reason == "ACCOUNT_NOT_LINKED"` so the UI
    /// can guide the user to link their Google Account in the Google Health / Fitbit mobile app.
    func fetchIdentity() async throws -> GoogleHealthIdentity {
        let url = URL(string: "\(Self.baseURL)/users/me/identity")!
        let (data, status) = try await requestWithRetry(url: url, method: "GET", body: nil)
        if status == 400, let redirect = Self.extractAccountNotLinkedRedirect(from: data) {
            throw GoogleHealthError.accountNotLinked(redirectURI: redirect)
        }
        guard (200..<300).contains(status) else {
            throw GoogleHealthError.badResponse(status, Self.shortError(data))
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let healthUserId = obj["healthUserId"] as? String else {
            throw GoogleHealthError.decode
        }
        return GoogleHealthIdentity(
            name: (obj["name"] as? String) ?? "users/me/identity",
            healthUserId: healthUserId,
            legacyUserId: obj["legacyUserId"] as? String
        )
    }

    /// Fetches all pages from `GET /users/me/dataTypes/{dataType}/dataPoints:reconcile`.
    /// Follows `nextPageToken` until exhausted.
    func reconcileAll(
        dataType: String,
        filter: String?,
        pageSize: Int,
        dataSourceFamily: GoogleHealthSourceFamily? = nil
    ) async throws -> [[String: Any]] {
        var all: [[String: Any]] = []
        var pageToken: String? = nil
        var pages = 0

        repeat {
            var comps = URLComponents(string: "\(Self.baseURL)/users/me/dataTypes/\(dataType)/dataPoints:reconcile")!
            var items: [URLQueryItem] = [
                .init(name: "pageSize", value: String(pageSize))
            ]
            if let filter, !filter.isEmpty {
                items.append(.init(name: "filter", value: filter))
            }
            if let family = dataSourceFamily {
                items.append(.init(name: "dataSourceFamily", value: family.rawValue))
            }
            if let pageToken {
                items.append(.init(name: "pageToken", value: pageToken))
            }
            comps.queryItems = items

            let (data, status) = try await requestWithRetry(url: comps.url!, method: "GET", body: nil)
            guard (200..<300).contains(status) else {
                throw GoogleHealthError.badResponse(status, Self.shortError(data))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw GoogleHealthError.decode
            }
            if let rows = obj["dataPoints"] as? [[String: Any]] {
                all.append(contentsOf: rows)
            }
            let next = (obj["nextPageToken"] as? String)
            pageToken = (next?.isEmpty == false) ? next : nil
            pages += 1
        } while pageToken != nil && pages < maxPages

        return all
    }

    /// Fetches daily rollups from `POST /users/me/dataTypes/{dataType}/dataPoints:dailyRollUp`.
    ///
    /// Respects Google Health API query range caps:
    ///   - 14 days max for `total-calories`, `heart-rate`, `active-minutes`, `calories-in-heart-rate-zone`
    ///   - 90 days max for all other data types (`steps`, `distance`, `active-zone-minutes`, etc.)
    func dailyRollUpAll(
        dataType: String,
        startDay: (year: Int, month: Int, day: Int),
        endDayExclusive: (year: Int, month: Int, day: Int),
        pageSize: Int = 90,
        dataSourceFamily: GoogleHealthSourceFamily? = nil
    ) async throws -> [[String: Any]] {
        let url = URL(string: "\(Self.baseURL)/users/me/dataTypes/\(dataType)/dataPoints:dailyRollUp")!
        var all: [[String: Any]] = []
        var pageToken: String? = nil
        var pages = 0

        repeat {
            var payload: [String: Any] = [
                "range": [
                    "start": ["date": ["year": startDay.year, "month": startDay.month, "day": startDay.day]],
                    "end": ["date": ["year": endDayExclusive.year, "month": endDayExclusive.month, "day": endDayExclusive.day]],
                ],
                "windowSizeDays": 1,
                "pageSize": pageSize,
            ]
            if let family = dataSourceFamily {
                payload["dataSourceFamily"] = family.rawValue
            }
            if let pageToken {
                payload["pageToken"] = pageToken
            }
            let body = try JSONSerialization.data(withJSONObject: payload)
            let (data, status) = try await requestWithRetry(url: url, method: "POST", body: body)
            guard (200..<300).contains(status) else {
                throw GoogleHealthError.badResponse(status, Self.shortError(data))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw GoogleHealthError.decode
            }
            if let rows = obj["rollupDataPoints"] as? [[String: Any]] {
                all.append(contentsOf: rows)
            }
            let next = obj["nextPageToken"] as? String
            pageToken = (next?.isEmpty == false) ? next : nil
            pages += 1
        } while pageToken != nil && pages < maxPages

        return all
    }

    private func requestWithRetry(url: URL, method: String, body: Data?) async throws -> (Data, Int) {
        var backoffSec: Double = 2.0
        for attempt in 0..<4 {
            let token = try await auth.validAccessToken()
            var req = URLRequest(url: url)
            req.httpMethod = method
            req.timeoutInterval = 30
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let body {
                req.httpBody = body
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }

            let (data, resp): (Data, URLResponse)
            do {
                (data, resp) = try await session.data(for: req)
            } catch {
                throw GoogleHealthError.network(error.localizedDescription)
            }

            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200..<300:
                return (data, status)
            case 401 where attempt == 0:
                _ = try await auth.refreshedAccessToken()
                continue
            case 429, 503 where attempt < 3:
                try? await Task.sleep(nanoseconds: UInt64(backoffSec * 1_000_000_000))
                backoffSec *= 2.0
                continue
            default:
                return (data, status)
            }
        }
        throw GoogleHealthError.rateLimited
    }

    static func extractAccountNotLinkedRedirect(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = root["error"] as? [String: Any],
              (err["status"] as? String) == "FAILED_PRECONDITION",
              let details = err["details"] as? [[String: Any]] else {
            return nil
        }
        for detail in details {
            if (detail["reason"] as? String) == "ACCOUNT_NOT_LINKED" {
                let meta = detail["metadata"] as? [String: Any]
                return (meta?["redirect_uri"] as? String) ?? GoogleHealthOAuth.defaultSignupURL
            }
        }
        return nil
    }

    private static func shortError(_ data: Data) -> String {
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = root["error"] as? [String: Any],
           let msg = err["message"] as? String {
            return msg
        }
        return String(data: data.prefix(240), encoding: .utf8) ?? ""
    }
}
