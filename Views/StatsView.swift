import Charts
import SwiftUI

struct StatsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var feedViewModel: FeedViewModel
    var unit: DistanceUnit = .kilometers

    @State private var hapticSelectionCount = 0

    private var summary: QuakeSummaryStats {
        QuakeStatisticsCalculator.summary(from: feedViewModel.quakes)
    }

    private var timeSeries: [QuakeTimeBucket] {
        QuakeStatisticsCalculator.activitySeries(
            from: feedViewModel.quakes,
            period: feedViewModel.selectedPeriod
        )
    }

    private var histogramBins: [MagnitudeHistogramBin] {
        QuakeStatisticsCalculator.magnitudeHistogram(from: feedViewModel.quakes)
    }

    private var scatterPoints: [DepthMagnitudePoint] {
        QuakeStatisticsCalculator.depthVsMagnitudePoints(from: feedViewModel.quakes)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                periodControlBar

                if feedViewModel.isLoadingInitial {
                    Spacer()
                    ProgressView("Loading seismic statistics…")
                    Spacer()
                } else if let error = feedViewModel.errorValue, feedViewModel.quakes.isEmpty {
                    ErrorStateView(error: error) {
                        Task { await feedViewModel.load(forceRefresh: true) }
                    }
                } else if feedViewModel.quakes.isEmpty {
                    ContentUnavailableView(
                        "No Data to Chart",
                        systemImage: "chart.xyaxis.line",
                        description: Text(
                            "No \(feedViewModel.selectedLevel.displayLabel.lowercased()) earthquakes found in the \(feedViewModel.selectedPeriod.displayLabel.lowercased())."
                        )
                    )
                } else {
                    ScrollView {
                        VStack(spacing: 18) {
                            kpiGrid
                            activityOverTimeCard
                            magnitudeHistogramCard
                            depthVsMagnitudeCard
                        }
                        .padding()
                    }
                    .refreshable {
                        await feedViewModel.refresh()
                    }
                }
            }
            .navigationTitle("Statistics")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(FeedMagnitudeLevel.allCases) { level in
                            Button {
                                hapticSelectionCount += 1
                                feedViewModel.selectLevel(level)
                            } label: {
                                if feedViewModel.selectedLevel == level {
                                    Label(level.displayLabel, systemImage: "checkmark")
                                } else {
                                    Text(level.displayLabel)
                                }
                            }
                        }
                    } label: {
                        Label(feedViewModel.selectedLevel.shortLabel, systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filter minimum magnitude for statistics")
                }
            }
            .task {
                await feedViewModel.loadIfNeeded()
            }
            .sensoryFeedback(.selection, trigger: hapticSelectionCount)
        }
    }

    private var periodControlBar: some View {
        Picker(
            "Period",
            selection: Binding(
                get: { feedViewModel.selectedPeriod },
                set: { newPeriod in
                    hapticSelectionCount += 1
                    feedViewModel.selectPeriod(newPeriod)
                }
            )
        ) {
            ForEach(FeedPeriod.allCases) { period in
                Text(period.shortLabel).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
        .accessibilityLabel("Statistics time period")
    }

    // MARK: - KPI Summary Grid

    private var kpiGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            kpiCard(
                title: "Total Quakes",
                value: summary.totalCount.formatted(),
                systemImage: "waveform.path.ecg",
                tint: .accentColor
            )
            kpiCard(
                title: "Max Magnitude",
                value: summary.maxMagnitude.map { String(format: "M %.1f", $0) } ?? "—",
                systemImage: "arrow.up.circle.fill",
                tint: MagnitudeSeverity(magnitude: summary.maxMagnitude).accessibleTextColor(for: colorScheme)
            )
            kpiCard(
                title: "Average Magnitude",
                value: summary.averageMagnitude.map { String(format: "M %.2f", $0) } ?? "—",
                systemImage: "chart.bar.fill",
                tint: .blue
            )
            kpiCard(
                title: "Average Depth",
                value: QuakeFormatters.depthShort(summary.averageDepthKm, unit: unit),
                systemImage: "arrow.down.to.line",
                tint: .teal
            )
        }
    }

    private func kpiCard(title: String, value: String, systemImage: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Chart 1: Quakes per Day / Hour

    private var activityOverTimeCard: some View {
        let isHourly = feedViewModel.selectedPeriod == .hour || feedViewModel.selectedPeriod == .day
        let chartTitle = isHourly ? "Quakes per Hour" : "Quakes per Day"
        let calendarUnit: Calendar.Component = isHourly ? .hour : .day

        return chartCard(
            title: chartTitle,
            subtitle: "\(feedViewModel.selectedPeriod.displayLabel) · \(feedViewModel.selectedLevel.displayLabel)"
        ) {
            Chart(timeSeries) { bucket in
                BarMark(
                    x: .value("Time", bucket.date, unit: calendarUnit),
                    y: .value("Count", bucket.count)
                )
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(4)
            }
            .chartYAxisLabel("Events")
            .frame(height: 200)
            .accessibilityLabel("\(chartTitle) bar chart with \(timeSeries.count) time intervals and \(summary.totalCount) total earthquakes.")
        }
    }

    // MARK: - Chart 2: Magnitude Distribution Histogram

    private var magnitudeHistogramCard: some View {
        chartCard(
            title: "Magnitude Distribution",
            subtitle: "Earthquake counts by severity tier"
        ) {
            Chart(histogramBins) { bin in
                BarMark(
                    x: .value("Magnitude", bin.severity.rangeText),
                    y: .value("Count", bin.count)
                )
                .foregroundStyle(bin.severity.color)
                .cornerRadius(6)
                .annotation(position: .top) {
                    if bin.count > 0 {
                        Text("\(bin.count)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartYAxisLabel("Events")
            .frame(height: 210)
            .accessibilityLabel(histogramAccessibilitySummary)
        }
    }

    private var histogramAccessibilitySummary: String {
        let details = histogramBins
            .filter { $0.count > 0 }
            .map { "\($0.severity.label) \($0.severity.rangeText): \($0.count)" }
            .joined(separator: ", ")
        return "Magnitude distribution histogram. \(details)"
    }

    // MARK: - Chart 3: Depth vs. Magnitude Scatter

    private var depthVsMagnitudeCard: some View {
        chartCard(
            title: "Depth vs. Magnitude",
            subtitle: "Epicenter depth (\(unit.symbol)) compared to magnitude"
        ) {
            Chart(scatterPoints) { point in
                PointMark(
                    x: .value("Magnitude", point.magnitude),
                    y: .value("Depth (\(unit.symbol))", unit.convert(kilometers: point.depthKm))
                )
                .foregroundStyle(point.severity.color.opacity(0.8))
                .symbolSize(42)
            }
            .chartXAxisLabel("Magnitude")
            .chartYAxisLabel("Depth (\(unit.symbol))")
            .frame(height: 220)
            .accessibilityLabel(
                "Depth versus magnitude scatter plot with \(scatterPoints.count) earthquakes. Deepest event is \(QuakeFormatters.depthShort(summary.deepestKm, unit: unit))."
            )
        }
    }

    private func chartCard<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .padding()
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
