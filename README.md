# Quake

**Quake** is a native iOS earthquake tracker powered by the [USGS Earthquake Hazards Program API](https://earthquake.usgs.gov/fdsnws/event/1/). Built with SwiftUI, MapKit, Swift Charts, SwiftData, and WidgetKit for iOS 17.0+, with zero third-party runtime dependencies.

All building, unit testing, and unsigned `.ipa` packaging run in **GitHub Actions** so you can develop on Windows without a Mac and sideload onto your iPhone.

---

## Architecture & Folder Structure

Quake uses **MVVM** with Swift Observation (`@Observable`), Swift Concurrency (`async/await` + `URLSession`), and an XcodeGen project spec (`project.yml` — `.xcodeproj` is generated in CI and never committed).

```text
.
├── .github/workflows/build.yml   # CI: XcodeGen, Simulator tests, unsigned IPA, Releases
├── project.yml                   # XcodeGen spec (single BASE_BUNDLE_ID for re-signing)
├── App/                          # App entry point, TabView shell, AppIdentifiers
├── Models/                       # USGS GeoJSON Codable models & magnitude severity scale
├── Services/                     # Protocol-backed USGSClient, caching, location, notifications
├── ViewModels/                   # @Observable MVVM view models
├── Views/                        # SwiftUI screens (Feed, Map, Detail, Stats, Saved, Settings)
├── Components/                   # Reusable SwiftUI components (badges, legends, states)
├── Persistence/                  # SwiftData models & shared App Group storage
├── Widgets/                      # WidgetKit extension (small & medium widgets)
├── Resources/                    # Info.plist, Assets.xcassets (AppIcon, AccentColor), GeoJSON
└── Tests/                        # XCTest unit test suite
```

---

## Changing the Bundle Identifier (Re-Signing)

All identifiers derive from a single setting — `BASE_BUNDLE_ID` — in [`project.yml`](project.yml):

| Identifier | Derived Value (default) |
| :--- | :--- |
| Main App Bundle ID | `com.miehlav.quake` (`$(BASE_BUNDLE_ID)`) |
| Widget Extension | `com.miehlav.quake.widget` (`$(BASE_BUNDLE_ID).widget`) |
| App Group | `group.com.miehlav.quake` (`group.$(BASE_BUNDLE_ID)`) |
| Background Refresh Task | `com.miehlav.quake.refresh` (`$(BASE_BUNDLE_ID).refresh`) |

To use your own identifier:
1. Open `project.yml` and update `BASE_BUNDLE_ID` (and `options.bundleIdPrefix` if desired).
2. Push your change so GitHub Actions regenerates `Quake.xcodeproj` and builds a fresh `.ipa`.

At runtime, `AppIdentifiers` reads the configured base ID from `Info.plist` (`QuakeBaseBundleIdentifier`) so the app, widget extension, App Group container, and background refresh task stay in sync.

---

## Downloading the `.ipa`

Every GitHub Actions run produces an installable unsigned `.ipa`:

- **From Releases (recommended for milestones):** Open the repository's **Releases** page and download `Quake-vX.Y.Z.ipa` directly.
- **From Actions Artifacts (branch / PR builds):** Open the **Actions** tab → select a green **Build, Test & Package IPA** run → scroll to **Artifacts** → download `Quake-<short-sha>.ipa` (GitHub wraps workflow artifacts in a `.zip`, so extract the `.ipa` inside before sideloading).

---

## Sideloading on iPhone from Windows

### Prerequisites
- A Windows PC with a USB cable connected to your iPhone.
- **iTunes** and **iCloud** installed from Apple's direct installers (not the Microsoft Store versions) when using Sideloadly or AltStore.
- An Apple ID (free personal Apple ID or paid Apple Developer account).

### Option 1: Sideloadly (Recommended on Windows)
1. Download and install [Sideloadly](https://sideloadly.io/) for Windows.
2. Connect your iPhone via USB and tap **Trust This Computer** on the phone.
3. Launch Sideloadly and verify your iPhone appears under **iDevice**.
4. Drag and drop `Quake-vX.Y.Z.ipa` into Sideloadly's IPA box.
5. Enter your Apple ID email, click **Start**, and complete your Apple ID password / 2FA prompt when asked.
6. Once installed, on your iPhone go to **Settings → General → VPN & Device Management**, tap your Apple ID under **Developer App**, and tap **Trust**.
7. With a free Apple ID, re-sign the app every **7 days** (Sideloadly's Wi-Fi auto-refresh daemon can handle this automatically while on the same network).

### Option 2: AltStore (Alternative)
1. Install [AltServer](https://altstore.io/) on Windows and install **AltStore** onto your iPhone via USB.
2. Transfer `Quake-vX.Y.Z.ipa` to your iPhone (e.g. via iCloud Drive, Files, or AirDrop/web download).
3. Open **AltStore** on your iPhone → **My Apps** → tap **+** → select `Quake-vX.Y.Z.ipa`.
4. AltStore signs and installs Quake and can refresh it over Wi-Fi whenever AltServer is running on your PC.

### Enabling Developer Mode on iPhone (iOS 16+)
The first time you sideload an app on iOS 16 or newer, iOS requires Developer Mode:
1. Open **Settings → Privacy & Security → Developer Mode**.
2. Toggle **Developer Mode** **On**.
3. Restart your iPhone when prompted and confirm **Turn On** after reboot.

---

## Free Apple ID vs. Paid Apple Developer Account

| Capability | Free Apple ID | Paid Apple Developer (\$99/yr) |
| :--- | :--- | :--- |
| Signing expiration | **7 days** (requires weekly refresh) | **1 year** (365 days) |
| Active sideloaded apps | Maximum **3 active apps** (and 10 App IDs/week) | Unlimited apps |
| App Groups & Widgets | Free provisioning profiles often strip or restrict App Group entitlements, which can limit widget data sharing unless re-signed with AltStore's App Group patching or a paid account | Full App Group & WidgetKit support |
| Background App Refresh | `BGAppRefreshTask` works when enabled in iOS Settings, though iOS throttles frequency based on usage and battery; re-signing caveats apply to restricted entitlements | Full entitlement support and predictable signing |

---

## Data Attribution

Earthquake data is provided by the **U.S. Geological Survey (USGS) Earthquake Hazards Program** via the public [USGS GeoJSON Feeds and FDSN Event Web Service](https://earthquake.usgs.gov/fdsnws/event/1/). USGS data is in the public domain.
