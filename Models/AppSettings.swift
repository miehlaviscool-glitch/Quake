import Foundation
import Observation
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private enum Keys {
        static let distanceUnit = "quake.settings.distanceUnit"
        static let defaultMagnitudeLevel = "quake.settings.defaultMagnitudeLevel"
        static let notificationThreshold = "quake.settings.notificationThreshold"
        static let notificationRadiusKm = "quake.settings.notificationRadiusKm"
        static let notificationsEnabled = "quake.settings.notificationsEnabled"
        static let theme = "quake.settings.theme"
    }

    private let defaults: UserDefaults

    var distanceUnit: DistanceUnit {
        didSet { defaults.set(distanceUnit.rawValue, forKey: Keys.distanceUnit) }
    }

    var defaultMagnitudeLevel: FeedMagnitudeLevel {
        didSet { defaults.set(defaultMagnitudeLevel.rawValue, forKey: Keys.defaultMagnitudeLevel) }
    }

    var notificationMagnitudeThreshold: Double {
        didSet { defaults.set(notificationMagnitudeThreshold, forKey: Keys.notificationThreshold) }
    }

    var notificationRadiusKm: Double {
        didSet { defaults.set(notificationRadiusKm, forKey: Keys.notificationRadiusKm) }
    }

    var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notificationsEnabled) }
    }

    var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }

    init(defaults: UserDefaults = AppSettings.sharedDefaults()) {
        self.defaults = defaults

        if let rawUnit = defaults.string(forKey: Keys.distanceUnit),
           let unit = DistanceUnit(rawValue: rawUnit) {
            self.distanceUnit = unit
        } else {
            self.distanceUnit = .kilometers
        }

        if let rawLevel = defaults.string(forKey: Keys.defaultMagnitudeLevel),
           let level = FeedMagnitudeLevel(rawValue: rawLevel) {
            self.defaultMagnitudeLevel = level
        } else {
            self.defaultMagnitudeLevel = .m2_5
        }

        if defaults.object(forKey: Keys.notificationThreshold) != nil {
            self.notificationMagnitudeThreshold = defaults.double(forKey: Keys.notificationThreshold)
        } else {
            self.notificationMagnitudeThreshold = 4.0
        }

        if defaults.object(forKey: Keys.notificationRadiusKm) != nil {
            self.notificationRadiusKm = defaults.double(forKey: Keys.notificationRadiusKm)
        } else {
            self.notificationRadiusKm = 250.0
        }

        if defaults.object(forKey: Keys.notificationsEnabled) != nil {
            self.notificationsEnabled = defaults.bool(forKey: Keys.notificationsEnabled)
        } else {
            self.notificationsEnabled = false
        }

        if let rawTheme = defaults.string(forKey: Keys.theme),
           let savedTheme = AppTheme(rawValue: rawTheme) {
            self.theme = savedTheme
        } else {
            self.theme = .system
        }
    }

    nonisolated static func sharedDefaults() -> UserDefaults {
        UserDefaults(suiteName: AppIdentifiers.current.appGroupID) ?? .standard
    }
}
