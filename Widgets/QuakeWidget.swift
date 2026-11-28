import SwiftUI
import WidgetKit

struct QuakeWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetQuakeSnapshot
}

private struct WidgetFeedPayload: Decodable {
    let features: [WidgetFeedFeature]
}

private struct WidgetFeedFeature: Decodable {
    let id: String
    let properties: WidgetFeedProperties
    let geometry: WidgetFeedGeometry
}

private struct WidgetFeedProperties: Decodable {
    let mag: Double?
    let place: String?
    let time: Int64?
    let tsunami: Int?
}

private struct WidgetFeedGeometry: Decodable {
    let coordinates: [Double]
}

struct QuakeTimelineProvider: TimelineProvider {
    private let store = WidgetSnapshotStore()

    func placeholder(in context: Context) -> QuakeWidgetEntry {
        QuakeWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuakeWidgetEntry) -> Void) {
        let snapshot = store.load() ?? .placeholder
        completion(QuakeWidgetEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuakeWidgetEntry>) -> Void) {
        Task {
            let now = Date()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: now)
                ?? now.addingTimeInterval(900)

            if let cached = store.load(),
               now.timeIntervalSince(cached.updatedAt) < 15 * 60,
               (cached.latestSignificant != nil || !cached.nearbyQuakes.isEmpty) {
                let entry = QuakeWidgetEntry(date: now, snapshot: cached)
                completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
                return
            }

            if let live = await fetchLiveFallbackSnapshot() {
                store.save(live)
                let entry = QuakeWidgetEntry(date: now, snapshot: live)
                completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
                return
            }

            let fallback = store.load() ?? .placeholder
            let entry = QuakeWidgetEntry(date: now, snapshot: fallback)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func fetchLiveFallbackSnapshot() async -> WidgetQuakeSnapshot? {
        guard let url = URL(string: "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/2.5_day.geojson") else {
            return nil
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(WidgetFeedPayload.self, from: data)
            let items: [WidgetQuakeItem] = decoded.features.map { feature in
                let eventDate = feature.properties.time.map { Date(timeIntervalSince1970: Double($0) / 1000.0) }
                let depthKm = feature.geometry.coordinates.indices.contains(2) ? feature.geometry.coordinates[2] : nil
                return WidgetQuakeItem(
                    id: feature.id,
                    magnitude: feature.properties.mag,
                    place: feature.properties.place ?? "Unknown Location",
                    date: eventDate,
                    depthKm: depthKm,
                    distanceKm: nil,
                    isTsunamiWarning: feature.properties.tsunami == 1
                )
            }
            let significant = items.first(where: { ($0.magnitude ?? 0) >= 4.5 }) ?? items.first
            return WidgetQuakeSnapshot(
                updatedAt: Date(),
                unit: .kilometers,
                latestSignificant: significant,
                nearbyQuakes: Array(items.prefix(3))
            )
        } catch {
            return nil
        }
    }
}

struct QuakeWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    let entry: QuakeWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallWidgetBody
        default:
            mediumWidgetBody
        }
    }

    // MARK: - Small Widget (Latest Significant Quake)

    private var smallWidgetBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Quake", systemImage: "waveform.path.ecg")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if entry.snapshot.latestSignificant?.isTsunamiWarning == true {
                    Image(systemName: "water.waves")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.blue)
                }
            }

            if let quake = entry.snapshot.latestSignificant {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("M\(quake.formattedMagnitude)")
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(quake.severity.accessibleTextColor(for: colorScheme))
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }

                Text(quake.place)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Spacer(minLength: 0)

                HStack {
                    Text(QuakeFormatters.relativeTime(from: quake.date, relativeTo: entry.date))
                    Spacer()
                    Text(QuakeFormatters.depthShort(quake.depthKm, unit: entry.snapshot.unit))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            } else {
                Spacer()
                Text("No significant quakes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(smallWidgetAccessibilityLabel)
    }

    private var smallWidgetAccessibilityLabel: String {
        guard let quake = entry.snapshot.latestSignificant else {
            return "Quake widget. No recent significant earthquakes."
        }
        return "Latest significant earthquake: Magnitude \(quake.formattedMagnitude), \(quake.place), \(QuakeFormatters.relativeTime(from: quake.date, relativeTo: entry.date))."
    }

    // MARK: - Medium Widget (Latest 3 Nearby Quakes)

    private var mediumWidgetBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Nearby Earthquakes", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(QuakeFormatters.relativeTime(from: entry.snapshot.updatedAt, relativeTo: entry.date))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if entry.snapshot.nearbyQuakes.isEmpty {
                Spacer()
                Text("Open Quake to sync recent nearby earthquakes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                VStack(spacing: 6) {
                    ForEach(entry.snapshot.nearbyQuakes.prefix(3)) { quake in
                        HStack(spacing: 8) {
                            Text(quake.formattedMagnitude)
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(quake.severity == .light ? .black : .white)
                                .frame(width: 36, height: 24)
                                .background(
                                    quake.severity.color,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )

                            VStack(alignment: .leading, spacing: 1) {
                                Text(quake.place)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    Text(QuakeFormatters.relativeTime(from: quake.date, relativeTo: entry.date))
                                    if let dist = QuakeFormatters.distance(quake.distanceKm, unit: entry.snapshot.unit) {
                                        Text("• \(dist)")
                                    } else {
                                        Text("• \(QuakeFormatters.depthShort(quake.depthKm, unit: entry.snapshot.unit))")
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            }

                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct QuakeSummaryWidget: Widget {
    let kind: String = "QuakeSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuakeTimelineProvider()) { entry in
            QuakeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Quake Monitor")
        .description("Latest significant earthquake (Small) or latest 3 nearby earthquakes (Medium).")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct QuakeWidgetBundle: WidgetBundle {
    var body: some Widget {
        QuakeSummaryWidget()
    }
}
