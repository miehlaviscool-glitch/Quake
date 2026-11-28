import Foundation

struct QuakeSummaryStats: Equatable, Sendable {
    let totalCount: Int
    let maxMagnitude: Double?
    let averageMagnitude: Double?
    let averageDepthKm: Double?
    let deepestKm: Double?
    let tsunamiCount: Int
}

struct QuakeTimeBucket: Identifiable, Equatable, Sendable {
    let date: Date
    let count: Int
    let isHourly: Bool

    var id: Date { date }
}

struct MagnitudeHistogramBin: Identifiable, Equatable, Sendable {
    let severity: MagnitudeSeverity
    let count: Int

    var id: String { severity.id }
}

struct DepthMagnitudePoint: Identifiable, Equatable, Sendable {
    let id: String
    let magnitude: Double
    let depthKm: Double
    let severity: MagnitudeSeverity
    let place: String
}

/// Pure, deterministic statistics computations feeding Swift Charts on the Stats tab.
enum QuakeStatisticsCalculator {
    static func summary(from features: [Feature]) -> QuakeSummaryStats {
        let mags = features.compactMap(\.magnitude)
        let depths = features.compactMap(\.depthKm)

        let avgMag = mags.isEmpty ? nil : mags.reduce(0, +) / Double(mags.count)
        let avgDepth = depths.isEmpty ? nil : depths.reduce(0, +) / Double(depths.count)

        return QuakeSummaryStats(
            totalCount: features.count,
            maxMagnitude: mags.max(),
            averageMagnitude: avgMag,
            averageDepthKm: avgDepth,
            deepestKm: depths.max(),
            tsunamiCount: features.filter(\.isTsunamiWarning).count
        )
    }

    /// Groups earthquakes by day (for week/month periods) or by hour (for hour/day periods).
    static func activitySeries(
        from features: [Feature],
        period: FeedPeriod,
        calendar: Calendar = .current
    ) -> [QuakeTimeBucket] {
        let isHourly = (period == .hour || period == .day)
        var counts: [Date: Int] = [:]

        for feature in features {
            guard let date = feature.date else { continue }
            let bucketDate: Date
            if isHourly {
                let comps = calendar.dateComponents([.year, .month, .day, .hour], from: date)
                bucketDate = calendar.date(from: comps) ?? date
            } else {
                bucketDate = calendar.startOfDay(for: date)
            }
            counts[bucketDate, default: 0] += 1
        }

        return counts
            .map { QuakeTimeBucket(date: $0.key, count: $0.value, isHourly: isHourly) }
            .sorted { $0.date < $1.date }
    }

    /// Computes earthquake counts across the 5 consistent `MagnitudeSeverity` buckets.
    static func magnitudeHistogram(from features: [Feature]) -> [MagnitudeHistogramBin] {
        var counts: [MagnitudeSeverity: Int] = [:]
        for severity in MagnitudeSeverity.allCases {
            counts[severity] = 0
        }
        for feature in features where feature.magnitude != nil {
            counts[feature.severity, default: 0] += 1
        }
        return MagnitudeSeverity.allCases.map { severity in
            MagnitudeHistogramBin(severity: severity, count: counts[severity] ?? 0)
        }
    }

    /// Extracts `(magnitude, depthKm)` scatter plot points, omitting events missing either value.
    static func depthVsMagnitudePoints(from features: [Feature]) -> [DepthMagnitudePoint] {
        features.compactMap { feature in
            guard let mag = feature.magnitude, let depth = feature.depthKm else {
                return nil
            }
            return DepthMagnitudePoint(
                id: feature.id,
                magnitude: mag,
                depthKm: max(0, depth),
                severity: feature.severity,
                place: feature.displayPlace
            )
        }
    }
}
