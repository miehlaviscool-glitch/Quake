import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var settings: AppSettings
    @Bindable var feedViewModel: FeedViewModel
    let client: USGSClientProtocol

    @State private var cacheSizeText = "Calculating…"
    @State private var showingClearCacheAlert = false
    @State private var cacheClearedBanner = false

    var body: some View {
        NavigationStack {
            Form {
                displaySection
                feedDefaultsSection
                alertDefaultsSection
                storageSection
                aboutSection
            }
            .navigationTitle("Settings")
            .task {
                await refreshCacheSize()
            }
            .alert("Clear Cached Data?", isPresented: $showingClearCacheAlert) {
                Button("Clear Cache", role: .destructive) {
                    Task {
                        await client.clearCache()
                        QuakeModelContainer.clearCachedQuakes(in: modelContext)
                        await refreshCacheSize()
                        cacheClearedBanner = true
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes cached USGS responses and offline earthquake snapshots. Your saved locations and preferences will not be affected.")
            }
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

    private var alertDefaultsSection: some View {
        Section {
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
        } header: {
            Text("Alert Thresholds")
        } footer: {
            Text("Used when checking for significant earthquakes near your saved locations.")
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

    private func refreshCacheSize() async {
        let bytes = await client.cacheSizeBytes()
        cacheSizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct AboutUSGSView: View {
    private var appVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.7.0"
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
