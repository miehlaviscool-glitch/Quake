import XCTest
@testable import Quake

final class QuakeStatisticsTests: XCTestCase {
    private func makeQuake(
        id: String,
        mag: Double?,
        depthKm: Double?,
        timeMs: Int64,
        tsunami: Int = 0
    ) -> Feature {
        let coords: [Double] = depthKm.map { [-122.0, 37.5, $0] } ?? [-122.0, 37.5]
        return Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Place \(id)",
                time: timeMs,
                updated: timeMs,
                tz: nil,
                url: nil,
                detail: nil,
                felt: nil,
                cdi: nil,
                mmi: nil,
                alert: nil,
                status: "reviewed",
                tsunami: tsunami,
                sig: 100,
                net: "us",
                code: id,
                ids: nil,
                sources: nil,
                types: nil,
                nst: nil,
                dmin: nil,
                rms: nil,
                gap: nil,
                magType: "ml",
                type: "earthquake",
                title: nil
            ),
            geometry: Geometry(type: "Point", coordinates: coords)
        )
    }

    func testSummaryStatisticsComputation() {
        let q1 = makeQuake(id: "1", mag: 2.0, depthKm: 10.0, timeMs: 1_732_800_000_000)
        let q2 = makeQuake(id: "2", mag: 6.0, depthKm: 30.0, timeMs: 1_732_800_000_000, tsunami: 1)
        let q3 = makeQuake(id: "3", mag: nil, depthKm: nil, timeMs: 1_732_800_000_000)

        let stats = QuakeStatisticsCalculator.summary(from: [q1, q2, q3])

        XCTAssertEqual(stats.totalCount, 3)
        XCTAssertEqual(stats.maxMagnitude, 6.0)
        XCTAssertEqual(stats.averageMagnitude ?? 0, 4.0, accuracy: 0.001)
        XCTAssertEqual(stats.averageDepthKm ?? 0, 20.0, accuracy: 0.001)
        XCTAssertEqual(stats.deepestKm, 30.0)
        XCTAssertEqual(stats.tsunamiCount, 1)

        let empty = QuakeStatisticsCalculator.summary(from: [])
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.maxMagnitude)
        XCTAssertNil(empty.averageMagnitude)
    }

    func testActivitySeriesBucketsDailyForWeekAndHourlyForDay() {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        let day1a = Int64(1_732_752_000_000) // 2024-11-28 00:00:00 UTC
        let day1b = day1a + 3_600_000        // +1 hour
        let day2 = day1a + 86_400_000        // +1 day

        let features = [
            makeQuake(id: "a", mag: 3.0, depthKm: 10, timeMs: day1a),
            makeQuake(id: "b", mag: 4.0, depthKm: 15, timeMs: day1b),
            makeQuake(id: "c", mag: 5.0, depthKm: 20, timeMs: day2)
        ]

        let daily = QuakeStatisticsCalculator.activitySeries(from: features, period: .week, calendar: utcCal)
        XCTAssertEqual(daily.count, 2)
        XCTAssertEqual(daily[0].count, 2)
        XCTAssertEqual(daily[1].count, 1)
        XCTAssertFalse(daily[0].isHourly)

        let hourly = QuakeStatisticsCalculator.activitySeries(from: features, period: .day, calendar: utcCal)
        XCTAssertEqual(hourly.count, 3)
        XCTAssertTrue(hourly[0].isHourly)
    }

    func testMagnitudeHistogramAndScatterPoints() {
        let features = [
            makeQuake(id: "1", mag: 2.1, depthKm: 5.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "2", mag: 4.2, depthKm: 12.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "3", mag: 5.4, depthKm: 40.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "4", mag: 6.5, depthKm: 18.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "5", mag: 7.3, depthKm: 65.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "6", mag: nil, depthKm: 10.0, timeMs: 1_732_800_000_000),
            makeQuake(id: "7", mag: 3.5, depthKm: nil, timeMs: 1_732_800_000_000)
        ]

        let bins = QuakeStatisticsCalculator.magnitudeHistogram(from: features)
        let bySeverity = Dictionary(uniqueKeysWithValues: bins.map { ($0.severity, $0.count) })
        XCTAssertEqual(bySeverity[.minor], 1)
        XCTAssertEqual(bySeverity[.light], 2)
        XCTAssertEqual(bySeverity[.moderate], 1)
        XCTAssertEqual(bySeverity[.strong], 1)
        XCTAssertEqual(bySeverity[.major], 1)

        let scatter = QuakeStatisticsCalculator.depthVsMagnitudePoints(from: features)
        XCTAssertEqual(scatter.count, 5)
    }
}
