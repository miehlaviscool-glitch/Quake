import MapKit
import SwiftUI

struct QuakeMapView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var feedViewModel: FeedViewModel
    @Bindable var mapViewModel: QuakeMapViewModel
    let locationService: LocationService
    let client: USGSClientProtocol
    var unit: DistanceUnit = .kilometers

    @State private var detailDestination: Feature?
    @State private var hapticSelectionCount = 0

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                mapCanvas
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 10) {
                    if mapViewModel.showLegend {
                        MagnitudeLegendView()
                            .padding(12)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(radius: 6, y: 2)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if let selected = mapViewModel.selectedQuake {
                        calloutCard(for: selected)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
                .animation(reduceMotion ? nil : .snappy, value: mapViewModel.selectedQuake?.id)
                .animation(reduceMotion ? nil : .snappy, value: mapViewModel.showLegend)
            }
            .navigationTitle("Seismic Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("Time Period") {
                            ForEach(FeedPeriod.allCases) { period in
                                Button {
                                    feedViewModel.selectPeriod(period)
                                } label: {
                                    if feedViewModel.selectedPeriod == period {
                                        Label(period.displayLabel, systemImage: "checkmark")
                                    } else {
                                        Text(period.displayLabel)
                                    }
                                }
                            }
                        }

                        Section("Minimum Magnitude") {
                            ForEach(FeedMagnitudeLevel.allCases) { level in
                                Button {
                                    feedViewModel.selectLevel(level)
                                } label: {
                                    if feedViewModel.selectedLevel == level {
                                        Label(level.displayLabel, systemImage: "checkmark")
                                    } else {
                                        Text(level.displayLabel)
                                    }
                                }
                            }
                        }
                    } label: {
                        Label(
                            "\(feedViewModel.selectedLevel.shortLabel) · \(feedViewModel.selectedPeriod.shortLabel)",
                            systemImage: "line.3.horizontal.decrease.circle"
                        )
                    }
                    .accessibilityLabel("Filter map earthquakes")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let userCoord = locationService.currentCoordinate {
                        Button {
                            hapticSelectionCount += 1
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
                                mapViewModel.focusOnCoordinate(userCoord, spanDelta: 6.0)
                            }
                        } label: {
                            Image(systemName: "location.fill")
                        }
                        .accessibilityLabel("Center map on my location")
                    }

                    Button {
                        hapticSelectionCount += 1
                        mapViewModel.showTectonicPlates.toggle()
                    } label: {
                        Image(systemName: mapViewModel.showTectonicPlates ? "globe.desk.fill" : "globe.desk")
                    }
                    .accessibilityLabel(
                        mapViewModel.showTectonicPlates
                            ? "Hide tectonic plate boundaries"
                            : "Show tectonic plate boundaries"
                    )

                    Button {
                        hapticSelectionCount += 1
                        mapViewModel.showLegend.toggle()
                    } label: {
                        Image(systemName: mapViewModel.showLegend ? "info.circle.fill" : "info.circle")
                    }
                    .accessibilityLabel(
                        mapViewModel.showLegend ? "Hide magnitude legend" : "Show magnitude legend"
                    )

                    Menu {
                        ForEach(QuakeMapStyleOption.allCases) { style in
                            Button {
                                mapViewModel.mapStyleOption = style
                            } label: {
                                if mapViewModel.mapStyleOption == style {
                                    Label(style.label, systemImage: "checkmark")
                                } else {
                                    Text(style.label)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "map")
                    }
                    .accessibilityLabel("Change map style")
                }
            }
            .navigationDestination(item: $detailDestination) { quake in
                QuakeDetailView(
                    quake: quake,
                    client: client,
                    unit: unit,
                    distanceKm: locationService.distanceKm(to: quake)
                )
            }
            .task {
                await feedViewModel.loadIfNeeded()
            }
            .sensoryFeedback(.selection, trigger: hapticSelectionCount)
        }
    }

    private var mapCanvas: some View {
        let items = mapViewModel.clusteredItems(from: feedViewModel.quakes)

        return Map(position: $mapViewModel.cameraPosition) {
            if mapViewModel.showTectonicPlates {
                ForEach(mapViewModel.plateSegments) { segment in
                    MapPolyline(coordinates: segment.coordinates)
                        .stroke(.orange.opacity(0.65), lineWidth: 1.8)
                }
            }

            ForEach(items) { item in
                switch item {
                case .single(let quake):
                    Annotation("", coordinate: item.coordinate, anchor: .center) {
                        Button {
                            hapticSelectionCount += 1
                            mapViewModel.selectQuake(quake)
                        } label: {
                            singleMarkerView(
                                for: quake,
                                isSelected: mapViewModel.selectedQuake?.id == quake.id
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            "Magnitude \(quake.formattedMagnitude) earthquake, \(quake.displayPlace)"
                        )
                    }

                case .cluster(let cluster):
                    Annotation("", coordinate: item.coordinate, anchor: .center) {
                        Button {
                            hapticSelectionCount += 1
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
                                mapViewModel.focusOnCluster(cluster)
                            }
                        } label: {
                            clusterMarkerView(for: cluster)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            "Cluster of \(cluster.count) earthquakes, maximum magnitude \(cluster.maxMagnitude.map { String(format: "%.1f", $0) } ?? "unknown"). Double tap to zoom in."
                        )
                    }
                }
            }
        }
        .mapStyle(mapViewModel.mapStyleOption.mapStyle)
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            mapViewModel.updateVisibleRegion(context.region)
        }
    }

    private func singleMarkerView(for quake: Feature, isSelected: Bool) -> some View {
        let diameter = QuakeMapClusterer.markerDiameter(for: quake.magnitude)
        let textColor: Color = quake.severity == .light ? .black : .white

        return ZStack {
            if isSelected {
                Circle()
                    .fill(quake.severity.color.opacity(0.32))
                    .frame(width: diameter + 14, height: diameter + 14)
            }

            Circle()
                .fill(quake.severity.color)
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle()
                        .stroke(.white, lineWidth: isSelected ? 2.5 : 1.5)
                )
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)

            if diameter >= 26 {
                Text(quake.formattedMagnitude)
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(textColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
    }

    private func clusterMarkerView(for cluster: QuakeCluster) -> some View {
        let diameter: CGFloat = cluster.count >= 50 ? 44 : (cluster.count >= 10 ? 38 : 32)
        let textColor: Color = cluster.maxSeverity == .light ? .black : .white

        return ZStack {
            Circle()
                .fill(cluster.maxSeverity.color.opacity(0.28))
                .frame(width: diameter + 10, height: diameter + 10)

            Circle()
                .fill(cluster.maxSeverity.color)
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle()
                        .stroke(.white, lineWidth: 2)
                )
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)

            Text("\(cluster.count)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(textColor)
        }
    }

    private func calloutCard(for quake: Feature) -> some View {
        HStack(spacing: 12) {
            MagnitudeBadgeView(magnitude: quake.magnitude, severity: quake.severity)

            VStack(alignment: .leading, spacing: 3) {
                Text(quake.displayPlace)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(QuakeFormatters.relativeTime(from: quake.date))
                    Text("•")
                    Text(QuakeFormatters.depth(quake.depthKm, unit: unit))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                if let dist = QuakeFormatters.distance(locationService.distanceKm(to: quake), unit: unit) {
                    Label(dist, systemImage: "location")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Button {
                detailDestination = quake
            } label: {
                Text("Details")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .accessibilityLabel("Open details for \(quake.displayPlace)")

            Button {
                mapViewModel.clearSelection()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss callout")
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}
