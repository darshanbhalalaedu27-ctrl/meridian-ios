import Foundation
import Combine
import WhoopStore
#if os(iOS)
import UIKit
#endif

/// Shared MainActor view model managing Google Health (Fitbit Air) OAuth state, granular scope
/// health, phased syncing, and throttled foreground auto-sync (matching Fitbit Air's 15-min cadence).
@MainActor
final class GoogleHealthConnectModel: ObservableObject {
    static let shared = GoogleHealthConnectModel()

    private static let lastSyncKey = "meridian.googleHealth.lastSyncedAt"
    private static let sourceFamilyKey = "meridian.googleHealth.sourceFamily"
    private static let autoSyncIntervalSeconds: TimeInterval = 15 * 60

    @Published var busy = false
    @Published var statusText: String?
    @Published var errorText: String?
    @Published var isConnected: Bool = false
    @Published var healthUserId: String?
    @Published var grantedScopes: Set<GoogleHealthScope> = []
    @Published var missingScopes: [GoogleHealthScope] = []
    @Published var zeroConsentPrompt = false
    @Published var accountNotLinkedURL: URL?
    @Published var lastSummary: GoogleHealthSyncSummary?
    @Published var lastSyncedAt: Date?
    @Published var clientIdDraft: String = ""
    @Published var sourceFamily: GoogleHealthSourceFamily = .googleWearables {
        didSet { UserDefaults.standard.set(sourceFamily.rawValue, forKey: Self.sourceFamilyKey) }
    }

    var isConfigured: Bool { GoogleHealthCredentials.resolve() != nil }

    init() {
        if let raw = UserDefaults.standard.string(forKey: Self.sourceFamilyKey),
           let fam = GoogleHealthSourceFamily(rawValue: raw) {
            self.sourceFamily = fam
        }
        let ts = UserDefaults.standard.double(forKey: Self.lastSyncKey)
        if ts > 0 { self.lastSyncedAt = Date(timeIntervalSince1970: ts) }
        self.clientIdDraft = GoogleHealthTokenStore.loadClientId()
            ?? ((Bundle.main.object(forInfoDictionaryKey: "GOOGLE_HEALTH_CLIENT_ID") as? String)
                .flatMap { $0.hasPrefix("$(") ? nil : $0 } ?? "")
        reloadTokenState()
    }

    func reloadTokenState() {
        if let tokens = GoogleHealthTokenStore.load() {
            isConnected = true
            healthUserId = tokens.healthUserId
            grantedScopes = tokens.grantedHealthScopes
            missingScopes = tokens.missingScopes
        } else {
            isConnected = false
            healthUserId = nil
            grantedScopes = []
            missingScopes = GoogleHealthScope.allCases
        }
    }

    @discardableResult
    func saveClientIdDraft() -> Bool {
        let trimmed = clientIdDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            GoogleHealthTokenStore.clearClientId()
            errorText = nil
            objectWillChange.send()
            return true
        }
        guard GoogleHealthCredentials.from(clientId: trimmed) != nil else {
            errorText = GoogleHealthError.invalidClientId.localizedDescription
            return false
        }
        GoogleHealthTokenStore.saveClientId(trimmed)
        errorText = nil
        objectWillChange.send()
        return true
    }

    func connectAndSync(repo: Repository, intelligence: IntelligenceEngine, daysBack: Int = 14) {
        if !clientIdDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard saveClientIdDraft() else { return }
        }
        guard let creds = GoogleHealthCredentials.resolve() else {
            errorText = GoogleHealthError.missingClientId.localizedDescription
            return
        }
        setBusy(true)
        errorText = nil
        zeroConsentPrompt = false
        accountNotLinkedURL = nil
        statusText = "Opening Google sign-in…"

        Task {
            do {
                let provider = GoogleHealthOAuthProvider(credentials: creds)
                let tokens = try await provider.authorize(
                    scopes: GoogleHealthScope.allCases,
                    forceConsent: true
                )

                // Verify Google Health account link via users.getIdentity
                statusText = "Verifying Google Health profile…"
                let client = GoogleHealthAPIClient(auth: provider)
                let identity = try await client.fetchIdentity()
                let updated = tokens.updating(
                    accessToken: tokens.accessToken,
                    refreshToken: tokens.refreshToken,
                    expiresAt: tokens.expiresAt,
                    grantedScopes: tokens.grantedScopes,
                    healthUserId: identity.healthUserId
                )
                GoogleHealthTokenStore.save(updated)
                reloadTokenState()

                try await runSyncPass(
                    client: client,
                    granted: updated.grantedHealthScopes,
                    daysBack: daysBack,
                    repo: repo,
                    intelligence: intelligence
                )
            } catch let ghErr as GoogleHealthError {
                handleError(ghErr)
            } catch {
                errorText = error.localizedDescription
                statusText = nil
            }
            setBusy(false)
        }
    }

    func reauthorizeMissingScopes(repo: Repository, intelligence: IntelligenceEngine) {
        connectAndSync(repo: repo, intelligence: intelligence, daysBack: 14)
    }

    func syncNow(daysBack: Int = 14, repo: Repository, intelligence: IntelligenceEngine) {
        guard !busy else { return }
        guard let creds = GoogleHealthCredentials.resolve(),
              let tokens = GoogleHealthTokenStore.load() else {
            errorText = GoogleHealthError.notConnected.localizedDescription
            return
        }
        setBusy(true)
        errorText = nil
        accountNotLinkedURL = nil
        statusText = "Syncing Fitbit Air from Google Health…"

        Task {
            do {
                let provider = GoogleHealthOAuthProvider(credentials: creds)
                let client = GoogleHealthAPIClient(auth: provider)
                try await runSyncPass(
                    client: client,
                    granted: tokens.grantedHealthScopes,
                    daysBack: daysBack,
                    repo: repo,
                    intelligence: intelligence
                )
            } catch let ghErr as GoogleHealthError {
                handleError(ghErr)
            } catch {
                errorText = error.localizedDescription
                statusText = nil
            }
            setBusy(false)
        }
    }

    /// Automatic throttled foreground sync (max once every 15 minutes) so Fitbit Air data stays fresh.
    func syncIfDue(repo: Repository, intelligence: IntelligenceEngine) {
        guard isConnected, !busy, GoogleHealthCredentials.resolve() != nil else { return }
        if let last = lastSyncedAt, Date().timeIntervalSince(last) < Self.autoSyncIntervalSeconds {
            return
        }
        syncNow(daysBack: 14, repo: repo, intelligence: intelligence)
    }

    func disconnect(repo: Repository) {
        setBusy(true)
        errorText = nil
        zeroConsentPrompt = false
        accountNotLinkedURL = nil
        statusText = "Disconnecting Google Health…"

        Task {
            if let creds = GoogleHealthCredentials.resolve() {
                await GoogleHealthOAuthProvider(credentials: creds).revokeAndSignOut()
            } else {
                GoogleHealthTokenStore.clearTokens()
            }
            if let store = await repo.storeHandle() {
                try? await store.deleteAllData(deviceId: Repository.googleHealthSource)
                try? DeviceRegistryStore(dbQueue: store.registryWriter).archive(Repository.googleHealthSource)
            }
            UserDefaults.standard.removeObject(forKey: Self.lastSyncKey)
            lastSyncedAt = nil
            lastSummary = nil
            reloadTokenState()
            await repo.refresh()
            statusText = "Disconnected from Google Health."
            setBusy(false)
        }
    }

    private func runSyncPass(
        client: GoogleHealthAPIClient,
        granted: Set<GoogleHealthScope>,
        daysBack: Int,
        repo: Repository,
        intelligence: IntelligenceEngine
    ) async throws {
        guard let store = await repo.storeHandle() else {
            throw GoogleHealthError.network("Local store is unavailable")
        }
        let coord = GoogleHealthSyncCoordinator(client: client, store: store)
        let summary = try await coord.sync(
            daysBack: daysBack,
            includeIntradayHR: true,
            sourceFamily: sourceFamily,
            grantedScopes: granted
        ) { [weak self] msg in
            Task { @MainActor in self?.statusText = msg }
        }

        statusText = "Computing Charge, Rest & Effort…"
        await repo.refresh()
        await intelligence.analyzeRecent(maxDays: min(max(daysBack, 21), 90), force: true, triggerLabel: "google-health")
        await repo.refresh()

        let now = Date()
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncKey)
        lastSyncedAt = now
        lastSummary = summary

        var line = "Synced \(summary.days) days · \(summary.sleeps) sleeps · \(summary.workouts) workouts · \(summary.hrSamples) HR samples"
        if !summary.skippedTypes.isEmpty {
            line += " (skipped: \(summary.skippedTypes.joined(separator: ", ")))"
        }
        statusText = line
    }

    private func handleError(_ err: GoogleHealthError) {
        statusText = nil
        switch err {
        case .zeroConsent:
            zeroConsentPrompt = true
            errorText = err.localizedDescription
        case .accountNotLinked(let redirectURI):
            accountNotLinkedURL = URL(string: redirectURI) ?? URL(string: GoogleHealthOAuth.defaultSignupURL)
            errorText = err.localizedDescription
        case .authCancelled:
            errorText = nil
        default:
            errorText = err.localizedDescription
        }
    }

    private func setBusy(_ on: Bool) {
        busy = on
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = on
        #endif
    }
}
