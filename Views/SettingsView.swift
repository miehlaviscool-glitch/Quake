import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedLocation.createdAt, order: .forward) private var savedLocations: [SavedLocation]
    @Bindable var settings: AppSettings
    @Bindable var feedViewModel: FeedViewModel
    @Bindable var notificationService: NotificationService
    let client: USGSClientProtocol

    @State private var cacheSizeText = "Calculating…"
    @State private var showingClearCacheAlert = false
    @State private var cacheClearedBanner = false
    @State private var isCheckingAlerts = false
    @State private var testNotificationSent = false
    @State private var hapticFeedbackCount = 0

    var body: some View {
        NavigationStack {
            Form {
                displaySection
                feedDefaultsSection
                notificationsSection
                storageSection
                aboutSection
            }
            .navigationTitle("Settings")
            .task {
                await refreshCacheSize()
                await notificationService.refreshAuthorizationStatus()
            }
            .alert("Clear Cached Data?", isPresented: $showingClearCacheAlert) {
                Button("Clear Cache", role: .destructive) {
                    Task {
                        await client.clearCache()
                        QuakeModelContainer.clearCachedQuakes(in: modelContext)
                        await refreshCacheSize()
                        cacheClearedBanner = true
                        hapticFeedbackCount += 1
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes cached USGS responses and offline earthquake snapshots. Your saved locations and preferences will not be affected.")
            }
            .sensoryFeedback(.success, trigger: hapticFeedbackCount)
        }
    }

    private var displaySection: some View {
        Section("Display & Units") {
            Picker("Distance & Depth Units", selection: $settings.distanceUnit) {
                ForEach(DistanceUnit.allCases) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }

            Picker("Appearance", selection: $settings.theme) {
                ForEach(AppTheme.allCases) { theme in
                    Text(theme.displayName).tag(theme)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var feedDefaultsSection: some View {
        Section("Feed Defaults") {
            Picker("Default Magnitude Threshold", selection: $settings.defaultMagnitudeLevel) {
                ForEach(FeedMagnitudeLevel.allCases) { level in
                    Text(level.displayLabel).tag(level)
                }
            }
            .onChange(of: settings.defaultMagnitudeLevel) { _, newValue in
                feedViewModel.selectLevel(newValue)
            }
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle(
                "Nearby Earthquake Alerts",
                isOn: Binding(
                    get: { settings.notificationsEnabled },
                    set: { enabled in
                        Task { await handleNotificationToggle(enabled) }
                    }
                )
            )

            LabeledContent("Permission Status", value: notificationService.authorizationLabel)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Alert Magnitude Threshold")
                    Spacer()
                    Text(String(format: "M %.1f+", settings.notificationMagnitudeThreshold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.notificationMagnitudeThreshold, in: 2.0...8.0, step: 0.5)
                    .accessibilityLabel("Notification magnitude threshold")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Default Alert Radius")
                    Spacer()
                    Text(
                        String(
                            format: "%.0f %@",
                            settings.distanceUnit.convert(kilometers: settings.notificationRadiusKm),
                            settings.distanceUnit.symbol
                        )
                    )
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
                Slider(value: $settings.notificationRadiusKm, in: 25...2000, step: 25)
                    .accessibilityLabel("Notification alert radius")
            }

            Button {
                Task { await runManualAlertCheck() }
            } label: {
                HStack {
                    Label("Check Saved Locations Now", systemImage: "bell.badge")
                    Spacer()
                    if isCheckingAlerts {
                        ProgressView()
                    }
                }
            }
            .disabled(isCheckingAlerts || !notificationService.isAuthorized)

            Button {
                Task {
                    testNotificationSent = await notificationService.sendTestNotification()
                }
            } label: {
                Label("Send Test Notification", systemImage: "paperplane")
            }
            .disabled(!notificationService.isAuthorized)

            if let status = notificationService.lastCheckStatusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if testNotificationSent {
                Label("Test notification scheduled.", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        } header: {
            Text("Background Alerts")
        } footer: {
            Text("Uses iOS Background App Refresh (\(AppIdentifiers.current.backgroundRefreshTaskID)) to check USGS feeds locally and de-duplicate alerts by event ID. No external push server is used.")
        }
    }

    private var storageSection: some View {
        Section("Storage & Cache") {
            LabeledContent("Cached Feed Data", value: cacheSizeText)

            Button(role: .destructive) {
                showingClearCacheAlert = true
            } label: {
                Label("Clear Cache", systemImage: "trash")
            }

            if cacheClearedBanner {
                Label("Cache cleared.", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            NavigationLink {
                AboutUSGSView()
            } label: {
                Label("About Quake & USGS Attribution", systemImage: "info.circle")
            }
        }
    }

    private func handleNotificationToggle(_ enabled: Bool) async {
        if enabled {
            let granted = await notificationService.requestAuthorization()
            settings.notificationsEnabled = granted
            if granted {
                BackgroundRefreshManager.shared.scheduleNextRefresh()
            }
        } else {
            settings.notificationsEnabled = false
            BackgroundRefreshManager.shared.cancelPendingRefresh()
        }
    }

    private func runManualAlertCheck() async {
        isCheckingAlerts = true
        let snapshots = savedLocations.map { SavedLocationSnapshot(location: $0) }
        SharedPreferencesStore().saveLocationSnapshots(snapshots)
        _ = await notificationService.checkAndDeliverAlerts(
            client: client,
            savedLocations: snapshots,
            minMagnitude: settings.notificationMagnitudeThreshold,
            defaultRadiusKm: settings.notificationRadiusKm,
            unit: settings.distanceUnit
        )
        isCheckingAlerts = false
    }

    private func refreshCacheSize() async {
        let bytes = await client.cacheSizeBytes()
        cacheSizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct AboutUSGSView: View {
    private var appVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "v\(version) (\(build))"
    }

    var body: some View {
        List {
            Section("Data Attribution") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("U.S. Geological Survey (USGS)")
                        .font(.headline)
                    Text("Real-time earthquake feeds, event details, ShakeMap, PAGER, Did You Feel It? (DYFI) reports, and FDSN catalog searches are powered by the USGS Earthquake Hazards Program. USGS earthquake data is in the public domain.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                if let usgsURL = URL(string: "https://earthquake.usgs.gov/") {
                    Link(destination: usgsURL) {
                        Label("Visit USGS Earthquake Hazards Program", systemImage: "safari")
                    }
                }
            }

            Section("Magnitude Color Scale") {
                MagnitudeLegendView()
                    .padding(.vertical, 4)
            }

            Section("Application Info") {
                LabeledContent("Version", value: appVersionText)
                LabeledContent("Bundle ID", value: AppIdentifiers.current.appBundleID)
                LabeledContent("App Group", value: AppIdentifiers.current.appGroupID)
                LabeledContent("Background Task", value: AppIdentifiers.current.backgroundRefreshTaskID)
            }
        }
        .navigationTitle("About Quake")
        .navigationBarTitleDisplayMode(.inline)
    }
}
