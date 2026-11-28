import Foundation

enum AppTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case feed
    case map
    case stats
    case saved
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed:
            return "Feed"
        case .map:
            return "Map"
        case .stats:
            return "Stats"
        case .saved:
            return "Saved"
        case .settings:
            return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .feed:
            return "waveform.path.ecg"
        case .map:
            return "map"
        case .stats:
            return "chart.xyaxis.line"
        case .saved:
            return "mappin.and.ellipse"
        case .settings:
            return "gearshape"
        }
    }

    var emptyStateDescription: String {
        switch self {
        case .feed:
            return "Real-time earthquake activity from the USGS Earthquake Hazards Program."
        case .map:
            return "Interactive MapKit seismic map with magnitude markers and tectonic plate boundaries."
        case .stats:
            return "Earthquake frequency, magnitude distribution, and depth analytics powered by Swift Charts."
        case .saved:
            return "Saved places such as home or family locations with nearby seismic activity."
        case .settings:
            return "Configure units, magnitude thresholds, notifications, appearance, and USGS attribution."
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .feed:
            return "Earthquake Feed"
        case .map:
            return "Earthquake Map"
        case .stats:
            return "Earthquake Statistics"
        case .saved:
            return "Saved Locations"
        case .settings:
            return "Settings"
        }
    }
}
