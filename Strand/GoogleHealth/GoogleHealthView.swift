import SwiftUI
import StrandDesign

/// Dedicated screen for connecting a Fitbit Air (and other Google Health wearables) via
/// the official Google Health API v4 (`health.googleapis.com/v4`).
///
/// Implements Google Health's required consent UX:
///   - Pre-consent scope disclosure explaining each permission's user benefit
///   - Zero-consent fallback card with prominent "Grant Scopes" button
///   - Partial-consent inline status with "Re-authorize missing scopes"
///   - `ACCOUNT_NOT_LINKED` guidance linking directly to Google Health / Fitbit account setup
struct GoogleHealthView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var intelligence: IntelligenceEngine
    @ObservedObject private var gh = GoogleHealthConnectModel.shared
    @Environment(\.openURL) private var openURL
    @State private var confirmDisconnect = false
    @State private var showClientSetup = false

    var body: some View {
        ScreenScaffold(
            title: "Google Health",
            subtitle: "Connect your Fitbit Air over the official Google Health API v4. Your biometrics stay stored locally on your device.",
            onRefresh: {
                if gh.isConnected {
                    gh.syncNow(daysBack: 14, repo: repo, intelligence: intelligence)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 18) {
                statusHeaderCard

                if gh.zeroConsentPrompt {
                    zeroConsentCard
                }

                if let linkURL = gh.accountNotLinkedURL {
                    accountNotLinkedCard(url: linkURL)
                }

                if gh.isConnected && !gh.missingScopes.isEmpty {
                    partialConsentCard
                }

                if gh.isConnected {
                    syncControlsCard
                }

                permissionsDisclosureCard
                oauthClientConfigCard
            }
        }
        .alert("Disconnect Google Health?", isPresented: $confirmDisconnect) {
            Button("Cancel", role: .cancel) { }
            Button("Disconnect & Remove Data", role: .destructive) {
                gh.disconnect(repo: repo)
            }
        } message: {
            Text("This revokes your Google Health OAuth access and deletes Fitbit Air data imported from Google Health on this device.")
        }
    }

    // MARK: - Connection Header

    private var statusHeaderCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.76, green: 0.33, blue: 0.60), Color(red: 0.16, green: 0.53, blue: 0.87)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 44, height: 44)
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fitbit Air · Google Health")
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text(gh.isConnected ? "Connected via Google Health API v4" : "Not connected")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    Spacer()
                    StatePill(gh.isConnected ? "Connected" : "Offline", tone: gh.isConnected ? .accent : .neutral)
                }

                if let last = gh.lastSyncedAt {
                    Text("Last synced \(last.formatted(date: .abbreviated, time: .shortened))")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                }

                if let status = gh.statusText {
                    HStack(spacing: 8) {
                        if gh.busy { ProgressView().controlSize(.small) }
                        Text(status)
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }

                if let err = gh.errorText {
                    Text(err)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.statusWarning)
                }

                if !gh.isConnected {
                    Button {
                        gh.connectAndSync(repo: repo, intelligence: intelligence, daysBack: 14)
                    } label: {
                        Label(gh.busy ? "Connecting…" : "Connect Google Health (Fitbit Air)", systemImage: "link.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NoopButtonStyle(.primary))
                    .disabled(gh.busy || !gh.isConfigured)

                    if !gh.isConfigured {
                        Text("Enter your Google Cloud iOS OAuth Client ID below to enable one-tap sign-in.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
            }
        }
    }

    // MARK: - Zero Consent Fallback

    private var zeroConsentCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Missing Permissions", systemImage: "hand.raised.fill")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.statusWarning)
                Text("No Google Health permissions were enabled. For the best experience with your Fitbit Air, we recommend enabling all read-only health scopes so Meridian can compute Charge, Night, and Move.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                Button {
                    gh.reauthorizeMissingScopes(repo: repo, intelligence: intelligence)
                } label: {
                    Label("Grant Scopes", systemImage: "checkmark.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(NoopButtonStyle(.primary))
                .disabled(gh.busy)
            }
        }
    }

    // MARK: - Account Not Linked Recovery

    private func accountNotLinkedCard(url: URL) -> some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Link Your Google Health Account", systemImage: "person.crop.circle.badge.exclamationmark")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.statusWarning)
                Text("Your Google Account isn't linked to Google Health yet. Open the Google Health app on your iPhone to finish setting up your Fitbit Air profile, then return here and connect again.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                Button {
                    openURL(url)
                } label: {
                    Label("Open Google Health Setup", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(NoopButtonStyle(.primary))
            }
        }
    }

    // MARK: - Partial Consent Banner

    private var partialConsentCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Some Metrics Are Limited", systemImage: "exclamationmark.triangle.fill")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.statusWarning)
                Text("Missing permissions: \(gh.missingScopes.map(\.title).joined(separator: ", ")). Meridian is syncing the categories you allowed.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                Button {
                    gh.reauthorizeMissingScopes(repo: repo, intelligence: intelligence)
                } label: {
                    Label("Re-authorize Missing Scopes", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(NoopButtonStyle(.primary))
                .disabled(gh.busy)
            }
        }
    }

    // MARK: - Sync Controls

    private var syncControlsCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Fitbit Air Sync")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)

                Picker("Data Source Filter", selection: $gh.sourceFamily) {
                    ForEach(GoogleHealthSourceFamily.allCases, id: \.self) { fam in
                        Text(fam.label).tag(fam)
                    }
                }
                .pickerStyle(.segmented)

                Text("Syncs automatically when you open Meridian (every 15 min after your Fitbit Air syncs to the Google Health app).")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)

                HStack(spacing: 10) {
                    Button {
                        gh.syncNow(daysBack: 14, repo: repo, intelligence: intelligence)
                    } label: {
                        Label("Sync 14 Days", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NoopButtonStyle(.primary))
                    .disabled(gh.busy)

                    Button {
                        gh.syncNow(daysBack: 90, repo: repo, intelligence: intelligence)
                    } label: {
                        Label("Backfill 90 Days", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(gh.busy)
                }

                Button(role: .destructive) {
                    confirmDisconnect = true
                } label: {
                    Label("Disconnect Google Health", systemImage: "xmark.circle")
                }
                .buttonStyle(NoopButtonStyle(.destructive))
                .disabled(gh.busy)
            }
        }
    }

    // MARK: - Pre-consent Scope Disclosure

    private var permissionsDisclosureCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Read-Only Permissions Requested")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text("Meridian never writes to or modifies your Google Health account, and no data leaves your device to any third-party server.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)

                ForEach(GoogleHealthScope.allCases) { scope in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: gh.isConnected
                              ? (gh.grantedScopes.contains(scope) ? "checkmark.circle.fill" : "minus.circle")
                              : "circle.fill")
                            .font(.system(size: gh.isConnected ? 16 : 6))
                            .foregroundStyle(gh.isConnected
                                             ? (gh.grantedScopes.contains(scope) ? StrandPalette.statusPositive : StrandPalette.textTertiary)
                                             : StrandPalette.accent)
                            .padding(.top, gh.isConnected ? 2 : 7)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scope.title)
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text(scope.userBenefit)
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - OAuth Client ID Setup (Works in unsigned sideloaded IPAs)

    private var oauthClientConfigCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Google Cloud OAuth Client ID")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Button(showClientSetup ? "Hide Guide" : "Setup Guide") {
                        withAnimation { showClientSetup.toggle() }
                    }
                    .font(StrandFont.footnote)
                }

                TextField("123456789-abc.apps.googleusercontent.com", text: $gh.clientIdDraft)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif

                HStack {
                    Button("Save Client ID") {
                        _ = gh.saveClientIdDraft()
                    }
                    .buttonStyle(NoopButtonStyle(.primary))
                    .disabled(gh.busy)

                    if gh.isConfigured {
                        Label("Ready", systemImage: "checkmark.seal.fill")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.statusPositive)
                    }
                }

                if showClientSetup {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Open developers.google.com/health/setup and enable the Google Health API in a Google Cloud project.")
                        Text("2. Under Google Auth Platform → Data Access, add the 4 read-only Google Health scopes above and add your Google email as a Test User.")
                        Text("3. Under Clients → Create Client → iOS, enter Meridian's bundle ID (default: com.meridian.noop) and copy the generated iOS Client ID ending in .apps.googleusercontent.com.")
                        Text("4. Paste it above, tap Save Client ID, then tap Connect Google Health (Fitbit Air).")
                    }
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                }
            }
        }
    }
}
