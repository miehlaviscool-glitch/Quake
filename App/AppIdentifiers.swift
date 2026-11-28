import Foundation

/// Central source of truth for bundle, App Group, widget, and background task identifiers.
/// All identifiers derive from a single base bundle ID configured in `project.yml`
/// (`BASE_BUNDLE_ID`) so sideload re-signing works consistently.
struct AppIdentifiers: Equatable, Sendable {
    static let defaultBaseBundleID = "com.miehlav.quake"
    static let infoPlistBaseBundleIDKey = "QuakeBaseBundleIdentifier"

    let baseBundleID: String

    init(baseBundleID: String) {
        let trimmed = baseBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseBundleID = trimmed.isEmpty ? Self.defaultBaseBundleID : trimmed
    }

    init(bundle: Bundle = .main) {
        let configured = bundle.object(forInfoDictionaryKey: Self.infoPlistBaseBundleIDKey) as? String
        let rawBase = configured ?? bundle.bundleIdentifier ?? Self.defaultBaseBundleID
        let normalized = Self.stripKnownSuffixes(from: rawBase)
        self.init(baseBundleID: normalized)
    }

    /// Main iOS app bundle identifier (e.g. `com.miehlav.quake`).
    var appBundleID: String {
        baseBundleID
    }

    /// WidgetKit extension bundle identifier (e.g. `com.miehlav.quake.widget`).
    var widgetBundleID: String {
        "\(baseBundleID).widget"
    }

    /// Shared App Group identifier (e.g. `group.com.miehlav.quake`).
    var appGroupID: String {
        "group.\(baseBundleID)"
    }

    /// Background App Refresh task identifier (e.g. `com.miehlav.quake.refresh`).
    var backgroundRefreshTaskID: String {
        "\(baseBundleID).refresh"
    }

    static let current = AppIdentifiers()

    private static func stripKnownSuffixes(from identifier: String) -> String {
        let suffixes = [".widget", ".tests"]
        for suffix in suffixes where identifier.hasSuffix(suffix) {
            return String(identifier.dropLast(suffix.count))
        }
        return identifier
    }
}
