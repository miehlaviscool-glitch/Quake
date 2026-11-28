import SwiftUI

struct FeedView: View {
    @Bindable var viewModel: FeedViewModel
    let locationService: LocationService
    let client: USGSClientProtocol
    var unit: DistanceUnit = .kilometers

    @State private var showingLegend = false
    @State private var showingSearch = false
    @State private var hapticRefreshCount = 0
    @State private var hapticSelectionCount = 0

    init(
        viewModel: FeedViewModel,
        locationService: LocationService,
        client: USGSClientProtocol = USGSClient(),
        unit: DistanceUnit = .kilometers
    ) {
        self.viewModel = viewModel
        self.locationService = locationService
        self.client = client
        self.unit = unit
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar

                if let banner = viewModel.offlineBannerMessage {
                    offlineBanner(message: banner)
                }

                contentBody
            }
            .navigationTitle("Earthquakes")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        showingLegend = true
                    } label: {
                        Label("Magnitude Legend", systemImage: "info.circle")
                    }
                    .accessibilityLabel("Show magnitude scale legend")

                    if !locationService.isAuthorized && !locationService.isDeniedOrRestricted {
                        Button {
                            locationService.requestPermissionAndUpdate()
                        } label: {
                            Label("Enable Location", systemImage: "location")
                        }
                        .accessibilityLabel("Enable location for distance display")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        hapticSelectionCount += 1
                        showingSearch = true
                    } label: {
                        Label("Search & Filter", systemImage: "magnifyingglass")
                    }
                    .accessibilityLabel("Open custom earthquake search and filters")

                    Button {
                        hapticRefreshCount += 1
                        Task {
                            await viewModel.refresh()
                        }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(viewModel.isRefreshing || viewModel.isLoadingInitial)
                    .accessibilityLabel("Refresh earthquake feed")
                }
            }
            .sheet(isPresented: $showingLegend) {
                NavigationStack {
                    ScrollView {
                        MagnitudeLegendView()
                            .padding()
                    }
                    .navigationTitle("Magnitude Scale")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                showingLegend = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showingSearch) {
                SearchFilterView(
                    client: client,
                    locationService: locationService,
                    unit: unit
                )
            }
            .task {
                locationService.requestPermissionAndUpdate()
                await viewModel.loadIfNeeded()
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: hapticRefreshCount)
            .sensoryFeedback(.selection, trigger: hapticSelectionCount)
        }
    }

    private var filterBar: some View {
        VStack(spacing: 10) {
            Picker(
                "Time Period",
                selection: Binding(
                    get: { viewModel.selectedPeriod },
                    set: { newValue in
                        hapticSelectionCount += 1
                        viewModel.selectPeriod(newValue)
                    }
                )
            ) {
                ForEach(FeedPeriod.allCases) { period in
                    Text(period.shortLabel).tag(period)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Time period filter")

            Picker(
                "Minimum Magnitude",
                selection: Binding(
                    get: { viewModel.selectedLevel },
                    set: { newValue in
                        hapticSelectionCount += 1
                        viewModel.selectLevel(newValue)
                    }
                )
            ) {
                ForEach(FeedMagnitudeLevel.allCases) { level in
                    Text(level.shortLabel).tag(level)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Minimum magnitude filter")
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func offlineBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .accessibilityHidden(true)
            Text(message)
                .font(.caption)
                .lineLimit(2)
            Spacer(minLength: 4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.orange)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Offline notice: \(message)")
    }

    @ViewBuilder
    private var contentBody: some View {
        if viewModel.isLoadingInitial {
            SkeletonQuakeListView()
        } else if let error = viewModel.errorValue, viewModel.quakes.isEmpty {
            ErrorStateView(error: error) {
                hapticRefreshCount += 1
                Task {
                    await viewModel.load(forceRefresh: true)
                }
            }
        } else if viewModel.isEmpty {
            ContentUnavailableView {
                Label("No Earthquakes Found", systemImage: "waveform.path.ecg")
            } description: {
                Text(
                    "No \(viewModel.selectedLevel.displayLabel.lowercased()) earthquakes were reported in the \(viewModel.selectedPeriod.displayLabel.lowercased())."
                )
            } actions: {
                Button {
                    hapticRefreshCount += 1
                    Task {
                        await viewModel.refresh()
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }
        } else {
            List {
                Section {
                    ForEach(viewModel.quakes) { quake in
                        NavigationLink(value: quake) {
                            QuakeRowView(
                                quake: quake,
                                distanceKm: locationService.distanceKm(to: quake),
                                unit: unit
                            )
                        }
                    }
                } header: {
                    feedStatusHeader
                }
            }
            .listStyle(.plain)
            .navigationDestination(for: Feature.self) { quake in
                QuakeDetailView(
                    quake: quake,
                    client: client,
                    unit: unit,
                    distanceKm: locationService.distanceKm(to: quake)
                )
            }
            .refreshable {
                hapticRefreshCount += 1
                locationService.requestOneTimeLocation()
                await viewModel.refresh()
            }
        }
    }

    private var feedStatusHeader: some View {
        HStack {
            Text("\(viewModel.quakes.count) \(viewModel.quakes.count == 1 ? "earthquake" : "earthquakes")")
            Spacer()
            if let lastUpdated = viewModel.lastUpdated {
                Text("Updated \(QuakeFormatters.relativeTime(from: lastUpdated))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .textCase(nil)
    }
}
