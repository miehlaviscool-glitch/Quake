# Quake

**Quake** is a native iOS 17+ real-time earthquake monitor powered by the [USGS Earthquake Hazards Program API](https://earthquake.usgs.gov/fdsnws/event/1/). Built with **SwiftUI**, **MapKit**, **Swift Charts**, **SwiftData**, and **WidgetKit**, using Swift Concurrency (`async/await` + `URLSession`) and **zero third-party runtime dependencies**.

All project generation (via XcodeGen), unit testing on iOS Simulator, unsigned Release archiving, and `.ipa` packaging happen automatically in **GitHub Actions** — enabling full iOS development on Windows without a Mac.

---

## Features

- **Live Earthquake Feed:** Real-time USGS GeoJSON summary feeds with severity-colored magnitude badges (`<3` green, `3–4.9` yellow, `5–5.9` orange, `6–6.9` red, `7+` purple), relative timestamps, depth, distance from your location, pull-to-refresh, segmented period (`Hour` / `Day` / `Week` / `Month`) and magnitude (`All` / `M1.0+` / `M2.5+` / `M4.5+` / `Sig.`) filters, skeleton loading, and offline cached fallback.
- **Interactive Seismic Map:** Full-screen MapKit map with magnitude-scaled markers, zoom-aware spatial clustering, interactive callout cards opening event details, map style switching, magnitude legend, and a toggleable bundled **tectonic plate boundary** GeoJSON overlay.
- **Rich Event Details:** Magnitude & magnitude type, local + UTC timestamps, coordinates, depth, interactive epicenter mini map, tsunami advisory banner (`tsunami == 1`), PAGER impact alert level, felt reports, MMI/CDI intensity scale, ShakeMap & DYFI product badges, official USGS event page link, and native Share Sheet.
- **Custom Catalog Search & Filter:** Query the USGS FDSN Event API by date range, magnitude range, depth range, radius around your current location or any searched place, and sort order — with automatic `/count` pre-checks before large queries.
- **Seismic Statistics:** Swift Charts visualizations showing quakes per day/hour, magnitude distribution histogram, and depth vs. magnitude scatter plot, paired with KPI summary cards.
- **Saved Locations:** SwiftData-backed favorites (Home, Family, Work, etc.) with per-location monitoring radius and live 7-day nearby seismic activity.
- **Background Local Alerts:** `BGAppRefreshTask` (`com.miehlav.quake.refresh`) checks USGS feeds in the background and delivers de-duplicated local notifications for earthquakes above your configured magnitude and radius near saved places — no push server required.
- **Home Screen Widgets:** WidgetKit extension (`com.miehlav.quake.widget`) providing a **Small** widget (latest significant earthquake) and **Medium** widget (latest 3 nearby earthquakes), sharing snapshots via the App Group (`group.com.miehlav.quake`) with live USGS fallback.
- **Accessibility & Polish:** Full Light/Dark Mode, Dynamic Type (including Accessibility text sizes), VoiceOver labels, Reduce Motion support, subtle SwiftUI haptics, and a 60-second minimum poll cadence cache.

---

## Architecture & Folder Structure

Quake follows **MVVM** with Swift Observation (`@Observable`), protocol-backed networking (`USGSClientProtocol`), typed `APIError` handling, and an actor-based two-tier (in-memory + on-disk) cache. The Xcode project is generated from [`project.yml`](project.yml) by **XcodeGen** in CI and is never committed.

```text
.
├── .github/workflows/build.yml   # CI: XcodeGen, Simulator unit tests, unsigned IPA, Releases
├── project.yml                   # XcodeGen spec (single BASE_BUNDLE_ID for re-signing)
├── App/                          # QuakeApp, ContentView, AppTab, AppIdentifiers
├── Models/                       # USGS GeoJSON Codable models, AppSettings, formatters, severity
├── Services/                     # USGSClient, ResponseCache, LocationService, clustering, stats, alerts
├── ViewModels/                   # @Observable MVVM view models (Feed, Detail, Map, Search)
├── Views/                        # Feed, Map, Detail, Search, Stats, Saved Locations, Settings, About
├── Components/                   # MagnitudeBadgeView, QuakeRowView, Skeleton, ErrorState, Legend
├── Persistence/                  # SwiftData models (SavedLocation, CachedQuakeRecord), App Group store
├── Widgets/                      # WidgetKit extension (Small & Medium widgets, Info.plist, entitlements)
├── Resources/                    # Info.plist, Quake.entitlements, Assets.xcassets, tectonic_plates.geojson
└── Tests/                        # XCTest suite + bundled USGS GeoJSON fixtures
```

---

## Changing the Bundle Identifier (Re-Signing)

All identifiers derive automatically from a single build setting — `BASE_BUNDLE_ID` — in [`project.yml`](project.yml):

| Identifier | Derived Value (default) |
| :--- | :--- |
| Main App Bundle ID | `com.miehlav.quake` (`$(BASE_BUNDLE_ID)`) |
| Widget Extension | `com.miehlav.quake.widget` (`$(BASE_BUNDLE_ID).widget`) |
| App Group | `group.com.miehlav.quake` (`group.$(BASE_BUNDLE_ID)`) |
| Background Refresh Task | `com.miehlav.quake.refresh` (`$(BASE_BUNDLE_ID).refresh`) |

To customize for your own signing identity:
1. Edit `BASE_BUNDLE_ID` (and `options.bundleIdPrefix` if desired) in [`project.yml`](project.yml).
2. Commit and push so GitHub Actions regenerates `Quake.xcodeproj`, updates `Info.plist` and entitlements automatically, and builds a new `.ipa`.

---

## Downloading the `.ipa`

Every GitHub Actions run builds and tests the app and uploads an installable unsigned `.ipa` (with `PlugIns/QuakeWidget.appex` embedded):

- **From GitHub Releases (recommended):** Open the **Releases** page and download `Quake-v1.0.0.ipa` directly.
- **From Actions Artifacts (branch / PR builds):** Open the **Actions** tab → select a green **Build, Test & Package IPA** run → download the `Quake-<short-sha>.ipa` artifact from the **Artifacts** section (extract the `.ipa` from GitHub's wrapper `.zip` before sideloading).

---

## Installing on iPhone from Windows

### Prerequisites
- A Windows PC and a USB cable connected to your iPhone.
- Apple's direct installers for **iTunes** and **iCloud** (not the Microsoft Store editions) when using Sideloadly or AltStore.
- An Apple ID (free personal Apple ID or paid Apple Developer account).

### Option 1: Sideloadly (Recommended on Windows)
1. Download and install [Sideloadly](https://sideloadly.io/) on Windows.
2. Connect your iPhone via USB and tap **Trust This Computer** on your iPhone.
3. Open Sideloadly and verify your iPhone appears under **iDevice**.
4. Drag `Quake-v1.0.0.ipa` into Sideloadly's IPA slot.
5. Enter your Apple ID, click **Start**, and complete the password / 2FA prompt.
6. On your iPhone, open **Settings → General → VPN & Device Management**, tap your Apple ID under **Developer App**, and tap **Trust**.
7. With a free Apple ID, re-sign every **7 days** (Sideloadly's Wi-Fi auto-refresh daemon can renew automatically over your local network).

### Option 2: AltStore (Alternative)
1. Install [AltServer](https://altstore.io/) on Windows and install **AltStore** onto your iPhone via USB.
2. Copy `Quake-v1.0.0.ipa` to your iPhone (via Files / iCloud Drive / browser download).
3. Open **AltStore** → **My Apps** → tap **+** → pick `Quake-v1.0.0.ipa`.
4. AltStore signs, installs, and refreshes Quake over Wi-Fi whenever AltServer is running on your PC.

### Enabling Developer Mode on iPhone (iOS 16+)
The first time you sideload an app:
1. Go to **Settings → Privacy & Security → Developer Mode**.
2. Turn **Developer Mode** **On**.
3. Restart your iPhone when prompted and confirm **Turn On** after rebooting.

---

## Free Apple ID vs. Paid Apple Developer Account

| Capability | Free Apple ID | Paid Apple Developer (\$99/yr) |
| :--- | :--- | :--- |
| Signing expiration | **7 days** (requires weekly refresh) | **1 year** (365 days) |
| Active sideloaded apps | Maximum **3 active apps** (10 App IDs/week) | Unlimited apps |
| App Groups & Widgets | Free provisioning profiles often strip or restrict App Group entitlements; Sideloadly may drop extensions or require AltStore App Group patching (Quake's widget falls back to fetching USGS directly when App Group data isn't shared) | Full App Group & WidgetKit extension support |
| Background App Refresh | `BGAppRefreshTask` runs when enabled in iOS Settings, subject to iOS battery/usage scheduling and free-profile signing caveats | Full entitlement and reliable long-term signing |

---

## Data Attribution

All earthquake feeds, catalog searches, ShakeMap, PAGER, and Did You Feel It? (DYFI) data are provided by the **U.S. Geological Survey (USGS) Earthquake Hazards Program** ([earthquake.usgs.gov](https://earthquake.usgs.gov/)). USGS data is in the public domain.
