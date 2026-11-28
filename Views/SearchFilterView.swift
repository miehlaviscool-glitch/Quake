import CoreLocation
import MapKit
import SwiftUI

struct SearchFilterView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: SearchViewModel
    let locationService: LocationService
    let client: USGSClientProtocol
    var unit: DistanceUnit = .kilometers

    @State private var hapticCount = 0

    init(
        client: USGSClientProtocol,
        locationService: LocationService,
        unit: DistanceUnit = .kilometers
    ) {
        _viewModel = State(initialValue: SearchViewModel(client: client))
        self.locationService = locationService
        self.client = client
        self.unit = unit
    }

    var body: some View {
        NavigationStack {
            Form {
                dateRangeSection
                magnitudeSection
                depthSection
                radiusSection
                sortSection
                actionSection
                resultsSection
            }
            .navigationTitle("Search & Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        hapticCount += 1
                        viewModel.resetFilters()
                    }
                }
            }
            .navigationDestination(for: Feature.self) { quake in
                QuakeDetailView(
                    quake: quake,
                    client: client,
                    unit: unit,
                    distanceKm: locationService.distanceKm(to: quake)
                )
            }
            .sensoryFeedback(.selection, trigger: hapticCount)
        }
    }

    // MARK: - Form Sections

    private var dateRangeSection: some View {
        Section("Date Range") {
            DatePicker(
                "Start",
                selection: $viewModel.startDate,
                in: ...Date(),
                displayedComponents: [.date, .hourAndMinute]
            )
            DatePicker(
                "End",
                selection: $viewModel.endDate,
                in: ...Date(),
                displayedComponents: [.date, .hourAndMinute]
            )
        }
    }

    private var magnitudeSection: some View {
        Section("Magnitude Range") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Minimum")
                    Spacer()
                    Text(String(format: "M %.1f", viewModel.minMagnitude))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $viewModel.minMagnitude, in: 0.0...9.0, step: 0.5)
                    .accessibilityLabel("Minimum magnitude")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Maximum")
                    Spacer()
                    Text(String(format: "M %.1f", viewModel.maxMagnitude))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $viewModel.maxMagnitude, in: 0.5...10.0, step: 0.5)
                    .accessibilityLabel("Maximum magnitude")
            }
        }
    }

    private var depthSection: some View {
        Section("Depth Filter") {
            Toggle("Filter by Depth", isOn: $viewModel.useDepthFilter)

            if viewModel.useDepthFilter {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Min Depth")
                        Spacer()
                        Text(QuakeFormatters.depthShort(viewModel.minDepthKm, unit: unit))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.minDepthKm, in: 0...600, step: 10)
                        .accessibilityLabel("Minimum depth")
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Max Depth")
                        Spacer()
                        Text(QuakeFormatters.depthShort(viewModel.maxDepthKm, unit: unit))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.maxDepthKm, in: 10...700, step: 10)
                        .accessibilityLabel("Maximum depth")
                }
            }
        }
    }

    private var radiusSection: some View {
        Section("Location & Radius") {
            Picker("Area", selection: $viewModel.radiusOriginMode) {
                ForEach(RadiusOriginMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if viewModel.radiusOriginMode == .currentLocation {
                if let coord = locationService.currentCoordinate {
                    LabeledContent(
                        "Current Location",
                        value: QuakeFormatters.coordinates(latitude: coord.latitude, longitude: coord.longitude)
                    )
                } else {
                    HStack {
                        Text(locationService.statusDescription)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Enable") {
                            locationService.requestPermissionAndUpdate()
                        }
                    }
                }
            }

            if viewModel.radiusOriginMode == .customPoint {
                HStack {
                    TextField("Search city or place", text: $viewModel.placeSearchText)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.search)
                        .onSubmit {
                            Task { await viewModel.lookupCustomPlace() }
                        }

                    if viewModel.isSearchingPlace {
                        ProgressView()
                    } else {
                        Button("Find") {
                            Task { await viewModel.lookupCustomPlace() }
                        }
                        .disabled(viewModel.placeSearchText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                if let placeError = viewModel.placeSearchError {
                    Text(placeError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                LabeledContent("Center", value: viewModel.customLocationLabel)
                LabeledContent(
                    "Coordinates",
                    value: QuakeFormatters.coordinates(
                        latitude: viewModel.customLatitude,
                        longitude: viewModel.customLongitude
                    )
                )
            }

            if viewModel.radiusOriginMode != .anywhere {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Search Radius")
                        Spacer()
                        Text(String(format: "%.0f %@", unit.convert(kilometers: viewModel.maxRadiusKm), unit.symbol))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.maxRadiusKm, in: 50...5000, step: 50)
                        .accessibilityLabel("Search radius")
                }
            }
        }
    }

    private var sortSection: some View {
        Section("Sort Order") {
            Picker("Sort By", selection: $viewModel.sortOption) {
                ForEach(SearchSortOption.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
        }
    }

    private var actionSection: some View {
        Section {
            Button {
                hapticCount += 1
                Task {
                    await viewModel.search(userCoordinate: locationService.currentCoordinate)
                }
            } label: {
                HStack {
                    Spacer()
                    if viewModel.isLoading {
                        ProgressView()
                            .padding(.trailing, 6)
                    }
                    Label("Search USGS Catalog", systemImage: "magnifyingglass")
                        .font(.headline)
                    Spacer()
                }
            }
            .disabled(viewModel.isLoading)

            if viewModel.requiresLargeQueryConfirmation, let total = viewModel.totalMatchingCount {
                VStack(alignment: .leading, spacing: 8) {
                    Label(
                        "\(total.formatted()) earthquakes match these filters.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                    Text("To keep loading fast, Quake will fetch the top \(SearchViewModel.defaultFetchLimit) events. You can narrow your filters or continue anyway.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Load Top \(SearchViewModel.defaultFetchLimit) Results") {
                        Task {
                            await viewModel.search(
                                userCoordinate: locationService.currentCoordinate,
                                confirmLargeQuery: true
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }

            if let error = viewModel.error {
                Text(error.errorDescription ?? "Search failed.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if viewModel.hasSearched {
            Section {
                if viewModel.results.isEmpty {
                    ContentUnavailableView(
                        "No Matching Earthquakes",
                        systemImage: "magnifyingglass",
                        description: Text("Try widening your date range, lowering the minimum magnitude, or increasing the search radius.")
                    )
                } else {
                    ForEach(viewModel.results) { quake in
                        NavigationLink(value: quake) {
                            QuakeRowView(
                                quake: quake,
                                distanceKm: locationService.distanceKm(to: quake),
                                unit: unit
                            )
                        }
                    }
                }
            } header: {
                if let total = viewModel.totalMatchingCount {
                    Text("Results (\(viewModel.results.count) of \(total.formatted()))")
                } else {
                    Text("Results (\(viewModel.results.count))")
                }
            }
        }
    }
}
