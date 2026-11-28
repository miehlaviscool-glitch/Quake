import XCTest
@testable import Quake

final class QuakeTests: XCTestCase {
    func testAppIdentifiersDeriveFromSingleBaseID() {
        let identifiers = AppIdentifiers(baseBundleID: "com.example.customquake")

        XCTAssertEqual(identifiers.appBundleID, "com.example.customquake")
        XCTAssertEqual(identifiers.widgetBundleID, "com.example.customquake.widget")
        XCTAssertEqual(identifiers.appGroupID, "group.com.example.customquake")
        XCTAssertEqual(identifiers.backgroundRefreshTaskID, "com.example.customquake.refresh")
    }

    func testDefaultAppIdentifiersMatchProjectConfiguration() {
        let identifiers = AppIdentifiers.current

        XCTAssertEqual(identifiers.appBundleID, "com.miehlav.quake")
        XCTAssertEqual(identifiers.widgetBundleID, "com.miehlav.quake.widget")
        XCTAssertEqual(identifiers.appGroupID, "group.com.miehlav.quake")
        XCTAssertEqual(identifiers.backgroundRefreshTaskID, "com.miehlav.quake.refresh")
    }

    func testEmptyBaseBundleIDFallsBackToDefault() {
        let identifiers = AppIdentifiers(baseBundleID: "   ")

        XCTAssertEqual(identifiers.appBundleID, AppIdentifiers.defaultBaseBundleID)
    }

    func testMagnitudeSeverityBoundaries() {
        XCTAssertEqual(MagnitudeSeverity(magnitude: nil), .minor)
        XCTAssertEqual(MagnitudeSeverity(magnitude: -0.5), .minor)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 2.99), .minor)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 3.0), .light)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 4.9), .light)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 5.0), .moderate)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 5.99), .moderate)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 6.0), .strong)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 6.9), .strong)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 7.0), .major)
        XCTAssertEqual(MagnitudeSeverity(magnitude: 9.1), .major)
    }

    func testAppNavigationModelDefaultsAndSelection() {
        let model = AppNavigationModel()
        XCTAssertEqual(model.selectedTab, .feed)

        model.select(.map)
        XCTAssertEqual(model.selectedTab, .map)

        model.select(.settings)
        XCTAssertEqual(model.selectedTab, .settings)
    }

    func testAllTabsProvideAccessibleMetadata() {
        XCTAssertEqual(AppTab.allCases.count, 5)
        for tab in AppTab.allCases {
            XCTAssertFalse(tab.title.isEmpty)
            XCTAssertFalse(tab.systemImage.isEmpty)
            XCTAssertFalse(tab.accessibilityLabel.isEmpty)
            XCTAssertFalse(tab.emptyStateDescription.isEmpty)
        }
    }
}
