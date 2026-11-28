import MapKit
import SwiftUI

struct QuakeDetailView: View {
    @State private var viewModel: QuakeDetailViewModel
    var unit: DistanceUnit = .kilometers
    var distanceKm: Double? = nil

    init(
        quake: Feature,
        client: USGSClientProtocol = USGSClient(),
        unit: DistanceUnit = .kilometers,
        distanceKm: Double? = nil
    ) {
        _viewModel = State(initialValue: QuakeDetailViewModel(quake: quake, client: client))
        self.unit = unit
        self.distanceKm = distanceKm
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if viewModel.isTsunamiWarning {
                    tsunamiBanner
                }

                heroHeader

                if let coordinate = epicenterCoordinate {
                    miniMapCard(coordinate: coordinate)
                }

                timeAndLocationCard

                impactAndIntensityCard

                if viewModel.isLoadingDetail {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading full USGS event products…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                } else if let detailError = viewModel.detailError {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.secondary)
                        Text("Extended ShakeMap/DYFI details unavailable: \(detailError.errorDescription ?? "Offline")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Retry") {
                            Task {
                                await viewModel.loadDetail(forceRefresh: true)
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(12)
                    .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                actionsSection
            }
            .padding()
        }
        .navigationTitle("Earthquake Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(
                    item: QuakeFormatters.shareText(for: viewModel.quake, unit: unit),
                    subject: Text("M \(viewModel.quake.formattedMagnitude) Earthquake"),
                    message: Text(viewModel.quake.displayPlace)
                ) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityLabel("Share earthquake details")
            }
        }
        .task {
            await viewModel.loadDetail()
        }
    }

    private var epicenterCoordinate: CLLocationCoordinate2D? {
        guard let lat = viewModel.quake.latitude,
              let lon = viewModel.quake.longitude else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    // MARK: - Sections

    private var tsunamiBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "water.waves")
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Tsunami Advisory Flagged")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("USGS has flagged potential tsunami activity for this event. Check official tsunami warning centers for local alerts.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            LinearGradient(
                colors: [.blue, .indigo],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tsunami advisory flagged for this earthquake. Check official tsunami warning centers.")
    }

    private var heroHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            MagnitudeBadgeView(
                magnitude: viewModel.effectiveMagnitude,
                severity: MagnitudeSeverity(magnitude: viewModel.effectiveMagnitude),
                size: .large
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.quake.displayPlace)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    Text(MagnitudeSeverity(magnitude: viewModel.effectiveMagnitude).label)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    if let magType = viewModel.effectiveMagType {
                        Text("• \(magType)")
                            .font(.subheadline.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                Text(QuakeFormatters.relativeTime(from: viewModel.quake.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func miniMapCard(coordinate: CLLocationCoordinate2D) -> some View {
        let region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 3.5, longitudeDelta: 3.5)
        )
        let severity = MagnitudeSeverity(magnitude: viewModel.effectiveMagnitude)

        return VStack(alignment: .leading, spacing: 0) {
            Map(initialPosition: .region(region), interactionModes: [.pan, .zoom]) {
                Annotation(viewModel.quake.displayPlace, coordinate: coordinate) {
                    ZStack {
                        Circle()
                            .fill(severity.color.opacity(0.25))
                            .frame(width: 44, height: 44)
                        Circle()
                            .fill(severity.color)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .stroke(.white, lineWidth: 2)
                            )
                    }
                }
            }
            .frame(height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityLabel("Map centered on epicenter at \(QuakeFormatters.coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude))")
        }
    }

    private var timeAndLocationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Origin & Location", systemImage: "globe.americas")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 10) {
                detailRow(label: "Local Time", value: QuakeFormatters.localTimestamp(from: viewModel.quake.date))
                Divider()
                detailRow(label: "UTC Time", value: QuakeFormatters.utcTimestamp(from: viewModel.quake.date))
                Divider()
                detailRow(
                    label: "Coordinates",
                    value: QuakeFormatters.coordinates(
                        latitude: viewModel.quake.latitude,
                        longitude: viewModel.quake.longitude
                    )
                )
                Divider()
                detailRow(label: "Depth", value: QuakeFormatters.depthShort(viewModel.quake.depthKm, unit: unit))

                if let distanceText = QuakeFormatters.distance(distanceKm, unit: unit) {
                    Divider()
                    detailRow(label: "Distance", value: distanceText)
                }

                Divider()
                detailRow(label: "Status", value: viewModel.reviewStatusLabel)
            }
            .padding()
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var impactAndIntensityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Impact & Intensity", systemImage: "gauge.with.dots.needle.67percent")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 12) {
                if let pager = viewModel.effectivePagerAlert {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(pager.color)
                            .frame(width: 14, height: 14)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("PAGER Alert: \(pager.displayName)")
                                .font(.subheadline.weight(.semibold))
                            Text(pager.summaryDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                } else {
                    detailRow(label: "PAGER Alert", value: "Not Issued")
                    Divider()
                }

                detailRow(
                    label: "Felt Reports (DYFI)",
                    value: viewModel.effectiveFeltCount.map { "\($0.formatted()) reports" } ?? "None reported"
                )
                Divider()
                detailRow(
                    label: "ShakeMap Intensity (MMI)",
                    value: QuakeFormatters.intensityDescription(viewModel.effectiveMMI) ?? "Not available"
                )
                Divider()
                detailRow(
                    label: "Felt Intensity (CDI)",
                    value: QuakeFormatters.intensityDescription(viewModel.effectiveCDI) ?? "Not available"
                )

                if viewModel.hasShakeMap || viewModel.hasDYFI {
                    Divider()
                    HStack(spacing: 8) {
                        if viewModel.hasShakeMap {
                            productBadge(title: "ShakeMap", systemImage: "waveform.path.ecg")
                        }
                        if viewModel.hasDYFI {
                            productBadge(title: "Did You Feel It?", systemImage: "person.2")
                        }
                    }
                }
            }
            .padding()
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 10) {
            if let eventURL = viewModel.eventURL {
                Link(destination: eventURL) {
                    Label("View Official USGS Event Page", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityLabel("Open official USGS event page in Safari")
            }

            ShareLink(
                item: QuakeFormatters.shareText(for: viewModel.quake, unit: unit)
            ) {
                Label("Share Earthquake Summary", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func productBadge(title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .foregroundStyle(Color.accentColor)
    }
}
