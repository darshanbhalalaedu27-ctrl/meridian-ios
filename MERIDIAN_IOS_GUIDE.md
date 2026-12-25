# Meridian 1.0 for iOS (Unsigned IPA) + Google Health (Fitbit Air)

This repository ports **Meridian 1.0** (originally Android-only) to **iOS** as an **unsigned `.ipa`** ready to sideload via **AltStore, SideStore, or Sideloadly**, with native **Google Health API v4** (`health.googleapis.com/v4`) support for **Fitbit Air** and other Google wearables.

---

## What Was Built for iOS

1. **Meridian 1.0 Calm UI & Native Metal Shaders (`StrandiOS/Meridian/`)**
   - **4-Room Navigation (`Now`, `Night`, `Move`, `Mind`)** plus **Body** and **Touch** rooms.
   - **Native Apple Metal Aura Shaders (`MeridianShaders.metal`)**: 1:1 port of Meridian's `aura.sksl` and `flow.sksl`, plus a 60fps interactive fluid touch canvas for **Zen Space**.
   - **Full Mind Audio Library (`StrandiOS/Resources/Mind/`)**: All **45 guided meditations**, **4 courses**, and **3 sleep stories** (`library.txt`), with all **1,277 voice clips** (`Iris`, `Cole`, `Rowan`) converted from `.ogg` to iOS-native `.m4a` and all **12 procedural ambient soundscapes** (`Rain`, `Waves`, `Stream`, `Wind`, `Fire`, `Night`, `Train`, `Brown noise`, `White noise`, `Bowls`, `Drift`, `Deep focus`) ported to `AVAudioEngine` / `AVAudioSourceNode` with lock-screen background playback.
   - **Meridian App Icon**: Rendered directly from Meridian's launcher artwork into `StrandiOS/Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png`.

2. **Google Health API v4 Integration for Fitbit Air (`Strand/GoogleHealth/`)**
   - Official **Google Health API v4** (`https://health.googleapis.com/v4`) REST client with **OAuth 2.0 + PKCE (S256)** via iOS `ASWebAuthenticationSession` (system browser, never an embedded WebView).
   - Syncs Fitbit Air metrics directly into Meridian's local SQLite store (`deviceId = "google-health-api"`):
     - `daily-resting-heart-rate`, `daily-heart-rate-variability`, `heart-rate` (intraday)
     - `sleep` (sessions + Deep/REM/Light/Awake hypnogram stages + efficiency)
     - `daily-oxygen-saturation` (SpO₂), `daily-respiratory-rate`, `daily-sleep-temperature-derivations` (nightly & baseline delta)
     - `steps`, `distance`, `total-calories`, `active-zone-minutes`, `daily-vo2-max`, `exercise` (workouts)
   - Automatically triggers Meridian's on-device `IntelligenceEngine` scoring so **Charge**, **Rest**, **Effort**, **Night**, **Move**, and **Body** populate for Fitbit Air users without requiring a WHOOP strap.
   - Implements Google Health's required consent UX: pre-consent scope disclosure, graceful partial-consent handling with re-authorization, zero-consent fallback UI, `users.getIdentity` check with `ACCOUNT_NOT_LINKED` recovery guidance, and token revocation on disconnect.

---

## Step 1: Build `Meridian-1.0.0-ios-unsigned.ipa` (No Mac Required)

iOS `.ipa` binaries must be compiled with Apple's Xcode toolchain on macOS. This repository includes a ready-to-run GitHub Actions workflow (`.github/workflows/meridian-ios-ipa.yml`) that compiles the unsigned `.ipa` on GitHub's `macos-26` runner for free:

1. Create a new repository on GitHub (public or private).
2. Push this local repository to your GitHub repo:
   ```powershell
   cd C:\Users\User\.gemini\antigravity\scratch\meridian-ios
   git add -A
   git commit -m "Meridian 1.0 iOS port with Google Health (Fitbit Air)"
   git remote set-url origin https://github.com/<YOUR_USERNAME>/<YOUR_REPO>.git
   git push -u origin main
   ```
3. *(Optional)* To bake your Google Cloud iOS OAuth Client ID into the build, go to **GitHub Repo → Settings → Secrets and variables → Actions → New repository secret**, add `GOOGLE_HEALTH_CLIENT_ID`, and paste your iOS Client ID (`...apps.googleusercontent.com`). You can also skip this and paste the Client ID directly inside the Meridian app after installing.
4. Go to the **Actions** tab → select **Build Meridian iOS Unsigned IPA** → click **Run workflow**.
5. When the job finishes, download **`Meridian-1.0.0-ios-unsigned.ipa`** from the workflow run's **Artifacts** section.

### Building Locally on a Mac (Optional)

```bash
brew install xcodegen
xcodegen generate
xcodebuild -scheme MeridianiOS -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
APP=$(find build/dd/Build/Products/Release-iphoneos -maxdepth 1 -name '*.app' -type d | head -1)
rm -rf "$APP/Watch"
Tools/prepare-ios-sideload-app.sh "$APP"
mkdir -p Payload && cp -R "$APP" Payload/
zip -qr Meridian-1.0.0-ios-unsigned.ipa Payload
```

---

## Step 2: Sideload onto Your iPhone

Install `Meridian-1.0.0-ios-unsigned.ipa` with your preferred sideloader:
- **SideStore** (recommended — refreshes over Wi-Fi on-device)
- **AltStore** (macOS / Windows companion)
- **Sideloadly** (Windows / macOS)

The build runs `Tools/prepare-ios-sideload-app.sh` so AltStore/SideStore automatically provisions the shared App Group for Meridian's widgets and HealthKit capability.

---

## Step 3: Connect Your Google Health Account & Fitbit Air

1. Make sure your **Fitbit Air** is paired and syncing in the official **Google Health** iOS app (Fitbit devices sync to Google Health automatically roughly every 15 minutes when the Google Health app is open).
2. Set up a free personal Google Cloud OAuth 2.0 **iOS** Client ID following Google's official guide:
   - Guide: https://developers.google.com/health/setup
   - Enable the **Google Health API** in your Google Cloud project.
   - Under **Google Auth Platform → Data Access**, add these 4 read-only scopes (https://developers.google.com/health/scopes):
     - `https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly`
     - `https://www.googleapis.com/auth/googlehealth.sleep.readonly`
     - `https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly`
     - `https://www.googleapis.com/auth/googlehealth.profile.readonly`
   - Under **Audience**, add your Google Account email as a **Test User**.
   - Under **Clients → Create Client → iOS**, enter Meridian's bundle ID (default `com.meridian.noop`, or `<your-prefix>.noop` if customized) and copy the generated iOS Client ID ending in `.apps.googleusercontent.com`.
3. Open **Meridian** on your iPhone → tap **Fitbit Air** on the **Now** screen (or **Connect Google Health (Fitbit Air)** during onboarding).
4. Paste your iOS OAuth Client ID → tap **Save Client ID** → tap **Connect Google Health (Fitbit Air)**.
5. Sign in with your Google Account in the system browser sheet, grant the read-only scopes, and Meridian will pull your Fitbit Air history and compute your **Charge**, **Rest**, **Effort**, **Night**, and **Body** dashboards automatically.

> **Note on Google Fit & Legacy Fitbit Web API:** Google Fit APIs are deprecated (use the [Google Health API](https://developers.google.com/health) instead), and the legacy Fitbit Web API has been retired in favor of the Google Health API ([migration guide](https://developers.google.com/health/migration) and [parity tool](https://developers.google.com/health/migration/parity-tool)).
