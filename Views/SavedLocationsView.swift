import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct SavedLocationsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedLocation.createdAt, order: .forward) private var locations: [SavedLocation]

    @Bindable var feedViewModel: FeedViewModel
    let locationService: LocationService
    let client: USGSClientProtocol
    var unit: DistanceUnit

    @State private var showingAddSheet = false
    @State private var hapticSuccessCount = 0
    private let sharedStore = SharedPreferencesStore()

    var body: some View {
        NavigationStack {
            Group {
                if locations.isEmpty {
                    ContentUnavailableView {
                        Label("No Saved Locations", systemImage: "mappin.and.ellipse")
                    } description: {
                        Text("Save places like Home, Family, or Work to monitor nearby earthquake activity and receive alerts.")
                    } actions: {
                        Button {
                            showingAddSheet = true
                        } label: {
                            Label("Add Location", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(locations) { location in
                            let snapshot = SavedLocationSnapshot(location: location)
                            let nearby = SavedLocationActivityMatcher.nearbyQuakes(
                                for: snapshot,
                                in: feedViewModel.quakes
                            )

                            NavigationLink {
                                SavedLocationDetailView(
                                    location: location,
                                    feedQuakes: feedViewModel.quakes,
                                    client: client,
                                    unit: unit
                                )
                            } label: {
                                savedLocationRow(location: location, nearby: nearby)
                            }
                        }
                        .onDelete(perform: deleteLocations)
                    }
                    .listStyle(.insetGrouped)
                    .refreshable {
                        await feedViewModel.refresh()
                    }
                }
            }
            .navigationTitle("Saved Locations")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Label("Add Location", systemImage: "plus")
                    }
                    .accessibilityLabel("Add saved location")
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                AddSavedLocationView(
                    locationService: locationService,
                    unit: unit
                ) { newLocation in
                    modelContext.insert(newLocation)
                    try? modelContext.save()
                    hapticSuccessCount += 1
                    syncSnapshots()
                }
            }
            .sensoryFeedback(.success, trigger: hapticSuccessCount)
            .task {
                await feedViewModel.loadIfNeeded()
                syncSnapshots()
            }
            .onChange(of: locations.count) {
                syncSnapshots()
            }
        }
    }

    private func savedLocationRow(
        location: SavedLocation,
        nearby: [SavedLocationActivityMatcher.NearbyQuake]
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: location.alertEnabled ? "bell.badge.fill" : "mappin.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 34)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(location.name)
                    .font(.headline)

                if !location.subtitle.isEmpty {
                    Text(location.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                let radiusText = String(format: "%.0f %@", unit.convert(kilometers: location.radiusKm), unit.symbol)
                Text("Monitoring within \(radiusText)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(nearby.count)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(nearby.isEmpty ? .secondary : Color.accentColor)
                Text(nearby.count == 1 ? "quake" : "quakes")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(location.name), \(nearby.count) nearby \(nearby.count == 1 ? "earthquake" : "earthquakes")"
        )
    }

    private func deleteLocations(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(locations[index])
        }
        try? modelContext.save()
        syncSnapshots()
    }

    private func syncSnapshots() {
        let snapshots = locations.map { SavedLocationSnapshot(location: $0) }
        sharedStore.saveLocationSnapshots(snapshots)
    }
}

struct SavedLocationDetailView: View {
    @Bindable var location: SavedLocation
    let feedQuakes: [Feature]
    let client: USGSClientProtocol
    var unit: DistanceUnit

    @State private var fdsnNearby: [SavedLocationActivityMatcher.NearbyQuake]?
    @State private var isLoadingNearby = false
    @State private var loadError: APIError?

    private var displayedNearby: [SavedLocationActivityMatcher.NearbyQuake] {
        if let fdsnNearby {
            return fdsnNearby
        }
        return SavedLocationActivityMatcher.nearbyQuakes(
            for: SavedLocationSnapshot(location: location),
            in: feedQuakes
        )
    }

    var body: some View {
        List {
            Section("Location Settings") {
                LabeledContent(
                    "Coordinates",
                    value: QuakeFormatters.coordinates(latitude: location.latitude, longitude: location.longitude)
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Monitoring Radius")
                        Spacer()
                        Text(String(format: "%.0f %@", unit.convert(kilometers: location.radiusKm), unit.symbol))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $location.radiusKm, in: 25...1500, step: 25)
                        .accessibilityLabel("Monitoring radius")
                }

                Toggle("Include in Local Alerts", isOn: $location.alertEnabled)
            }

            Section {
                if isLoadingNearby && displayedNearby.isEmpty {
                    HStack {
                        ProgressView()
                        Text("Checking recent 7-day activity…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else if displayedNearby.isEmpty {
                    ContentUnavailableView(
                        "No Nearby Activity",
                        systemImage: "checkmark.shield",
                        description: Text("No earthquakes detected within your configured radius over the past 7 days.")
                    )
                } else {
                    ForEach(displayedNearby) { item in
                        NavigationLink(value: item.quake) {
                            QuakeRowView(
                                quake: item.quake,
                                distanceKm: item.distanceKm,
                                unit: unit
                            )
                        }
                    }
                }

                if let loadError {
                    Text("Live 7-day lookup unavailable (\(loadError.errorDescription ?? "Offline")). Showing current feed matches.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Nearby Activity (Past 7 Days)")
            }
        }
        .navigationTitle(location.name)
        .navigationDestination(for: Feature.self) { quake in
            QuakeDetailView(
                quake: quake,
                client: client,
                unit: unit,
                distanceKm: GeoDistance.kilometers(
                    from: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude),
                    to: quake
                )
            )
        }
        .task {
            await fetchNearbyWeek()
        }
        .refreshable {
            await fetchNearbyWeek()
        }
    }

    private func fetchNearbyWeek() async {
        isLoadingNearby = true
        loadError = nil
        let now = Date()
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86_400)
        let query = FDSNQuery(
            startTime: weekAgo,
            endTime: now,
            minMagnitude: 1.0,
            latitude: location.latitude,
            longitude: location.longitude,
            maxRadiusKm: location.radiusKm,
            orderBy: .time,
            limit: 100
        )

        do {
            let collection = try await client.queryEvents(query, forceRefresh: false)
            fdsnNearby = SavedLocationActivityMatcher.nearbyQuakes(
                for: SavedLocationSnapshot(location: location),
                in: collection.features
            )
        } catch {
            let mapped = APIError.map(error)
            if mapped != .cancelled {
                loadError = mapped
            }
        }
        isLoadingNearby = false
    }
}

struct AddSavedLocationView: View {
    @Environment(\.dismiss) private var dismiss
    let locationService: LocationService
    var unit: DistanceUnit
    let onSave: (SavedLocation) -> Void

    @State private var name = ""
    @State private var searchText = ""
    @State private var subtitle = ""
    @State private var latitude: Double?
    @State private var longitude: Double?
    @State private var radiusKm: Double = 250
    @State private var alertEnabled = true
    @State private var isSearching = false
    @State private var searchError: String?

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && latitude != nil && longitude != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Label") {
                    TextField("Name (e.g., Home, Family, Work)", text: $name)
                        .textInputAutocapitalization(.words)
                }

                Section("Choose Place") {
                    HStack {
                        TextField("Search city, address, or landmark", text: $searchText)
                            .submitLabel(.search)
                            .onSubmit { Task { await lookupPlace() } }

                        if isSearching {
                            ProgressView()
                        } else {
                            Button("Find") {
                                Task { await lookupPlace() }
                            }
                            .disabled(searchText.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    if let coord = locationService.currentCoordinate {
                        Button {
                            latitude = coord.latitude
                            longitude = coord.longitude
                            subtitle = "Current GPS Location"
                            if name.isEmpty {
                                name = "My Location"
                            }
                        } label: {
                            Label("Use Current Location", systemImage: "location.fill")
                        }
                    }

                    if let searchError {
                        Text(searchError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if let lat = latitude, let lon = longitude {
                        LabeledContent("Selected", value: subtitle.isEmpty ? "Custom Coordinates" : subtitle)
                        LabeledContent("Coordinates", value: QuakeFormatters.coordinates(latitude: lat, longitude: lon))
                    }
                }

                Section("Alert Radius") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Radius")
                            Spacer()
                            Text(String(format: "%.0f %@", unit.convert(kilometers: radiusKm), unit.symbol))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $radiusKm, in: 25...1500, step: 25)
                            .accessibilityLabel("Alert radius")
                    }

                    Toggle("Enable Notifications for This Place", isOn: $alertEnabled)
                }
            }
            .navigationTitle("Add Location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let lat = latitude, let lon = longitude else { return }
                        let saved = SavedLocation(
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            subtitle: subtitle,
                            latitude: lat,
                            longitude: lon,
                            radiusKm: radiusKm,
                            alertEnabled: alertEnabled
                        )
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func lookupPlace() async {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isSearching = true
        searchError = nil
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        do {
            let response = try await MKLocalSearch(request: request).start()
            if let first = response.mapItems.first {
                let coord = first.placemark.coordinate
                latitude = coord.latitude
                longitude = coord.longitude
                subtitle = first.name ?? query
                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    name = first.name ?? query
                }
            } else {
                searchError = "No matching location found."
            }
        } catch {
            searchError = "Unable to search for that place right now."
        }
        isSearching = false
    }
}
