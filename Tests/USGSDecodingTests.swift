import XCTest
@testable import Quake

final class USGSDecodingTests: XCTestCase {
    private func loadFixture(named name: String, ext: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: ext) else {
            XCTFail("Missing test fixture \(name).\(ext)")
            throw APIError.invalidURL
        }
        return try Data(contentsOf: url)
    }

    func testDecodeSummaryFeedWithFullNullAndEdgeCaseFeatures() throws {
        let data = try loadFixture(named: "summary_sample", ext: "geojson")
        let collection = try JSONDecoder().decode(FeatureCollection.self, from: data)

        XCTAssertEqual(collection.type, "FeatureCollection")
        XCTAssertEqual(collection.metadata.count, 3)
        XCTAssertEqual(collection.metadata.generated, 1732800000000)
        XCTAssertEqual(
            collection.metadata.generatedDate.timeIntervalSince1970,
            1_732_800_000.0,
            accuracy: 0.001
        )
        XCTAssertEqual(collection.features.count, 3)

        // Feature 0: full fields including tsunami, PAGER, felt, CDI, MMI
        let major = collection.features[0]
        XCTAssertEqual(major.id, "nc75000001")
        XCTAssertEqual(major.magnitude, 6.4)
        XCTAssertEqual(major.formattedMagnitude, "6.4")
        XCTAssertEqual(major.severity, .strong)
        XCTAssertEqual(major.displayPlace, "42 km WSW of Ferndale, CA")
        XCTAssertEqual(major.date?.timeIntervalSince1970 ?? 0, 1_732_799_280.0, accuracy: 0.001)
        XCTAssertEqual(major.longitude ?? 0, -124.7125, accuracy: 0.0001)
        XCTAssertEqual(major.latitude ?? 0, 40.4218, accuracy: 0.0001)
        XCTAssertEqual(major.depthKm ?? 0, 16.4, accuracy: 0.0001)
        XCTAssertTrue(major.isTsunamiWarning)
        XCTAssertEqual(major.properties.alert, .orange)
        XCTAssertEqual(major.properties.felt, 1428)
        XCTAssertEqual(major.properties.cdi, 6.8)
        XCTAssertEqual(major.properties.mmi, 7.1)
        XCTAssertEqual(major.properties.magType, "mww")
        XCTAssertNotNil(major.eventURL)
        XCTAssertNotNil(major.detailURL)

        // Feature 1: nullable fields (mag, place, felt, cdi, mmi, alert, detail)
        let nullable = collection.features[1]
        XCTAssertEqual(nullable.id, "ak024null01")
        XCTAssertNil(nullable.magnitude)
        XCTAssertEqual(nullable.formattedMagnitude, "—")
        XCTAssertEqual(nullable.severity, .minor)
        XCTAssertEqual(nullable.displayPlace, "Unknown Location")
        XCTAssertNil(nullable.properties.felt)
        XCTAssertNil(nullable.properties.cdi)
        XCTAssertNil(nullable.properties.mmi)
        XCTAssertNil(nullable.properties.alert)
        XCTAssertNil(nullable.detailURL)
        XCTAssertFalse(nullable.isTsunamiWarning)
        XCTAssertEqual(nullable.depthKm ?? 0, 45.2, accuracy: 0.0001)

        // Feature 2: negative magnitude, unknown future alert value, 2D coordinates without depth
        let edge = collection.features[2]
        XCTAssertEqual(edge.id, "nc75000002")
        XCTAssertEqual(edge.magnitude, -0.3)
        XCTAssertEqual(edge.severity, .minor)
        XCTAssertNil(edge.properties.alert)
        XCTAssertEqual(edge.longitude ?? 0, -122.815, accuracy: 0.0001)
        XCTAssertEqual(edge.latitude ?? 0, 38.821, accuracy: 0.0001)
        XCTAssertNil(edge.depthKm)
    }

    func testDecodeEventDetailWithProducts() throws {
        let data = try loadFixture(named: "event_detail_sample", ext: "geojson")
        let detail = try JSONDecoder().decode(EventDetail.self, from: data)

        XCTAssertEqual(detail.id, "nc75000001")
        XCTAssertEqual(detail.properties.alert, .orange)
        XCTAssertTrue(detail.hasShakeMap)
        XCTAssertTrue(detail.hasDYFI)
        XCTAssertTrue(detail.hasPagerProduct)
        XCTAssertEqual(detail.shakeMapMaxMMI, 7.1)
        XCTAssertEqual(detail.dyfiMaxCDI, 6.8)
        XCTAssertEqual(detail.dyfiResponseCount, 1428)
        XCTAssertEqual(detail.geometry.longitude ?? 0, -124.7125, accuracy: 0.0001)
        XCTAssertEqual(detail.geometry.latitude ?? 0, 40.4218, accuracy: 0.0001)
        XCTAssertEqual(detail.geometry.depthKm ?? 0, 16.4, accuracy: 0.0001)
    }

    func testDecodeFDSNCountResponse() throws {
        let data = try loadFixture(named: "fdsn_count_sample", ext: "json")
        let response = try JSONDecoder().decode(FDSNCountResponse.self, from: data)

        XCTAssertEqual(response.count, 42)
        XCTAssertEqual(response.maxAllowed, 20000)
    }
}
