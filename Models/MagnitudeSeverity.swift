import SwiftUI

/// Severity classification and consistent color scale across the entire app:
/// - `< 3.0`: Green (Minor)
/// - `3.0–4.9`: Yellow (Light)
/// - `5.0–5.9`: Orange (Moderate)
/// - `6.0–6.9`: Red (Strong)
/// - `7.0+`: Purple (Major)
enum MagnitudeSeverity: CaseIterable, Identifiable, Hashable, Sendable {
    case minor
    case light
    case moderate
    case strong
    case major

    var id: String { label }

    init(magnitude: Double?) {
        guard let magnitude else {
            self = .minor
            return
        }
        switch magnitude {
        case ..<3.0:
            self = .minor
        case 3.0..<5.0:
            self = .light
        case 5.0..<6.0:
            self = .moderate
        case 6.0..<7.0:
            self = .strong
        default:
            self = .major
        }
    }

    var label: String {
        switch self {
        case .minor:
            return "Minor"
        case .light:
            return "Light"
        case .moderate:
            return "Moderate"
        case .strong:
            return "Strong"
        case .major:
            return "Major"
        }
    }

    var rangeText: String {
        switch self {
        case .minor:
            return "< 3.0"
        case .light:
            return "3.0–4.9"
        case .moderate:
            return "5.0–5.9"
        case .strong:
            return "6.0–6.9"
        case .major:
            return "7.0+"
        }
    }

    var color: Color {
        switch self {
        case .minor:
            return .green
        case .light:
            return .yellow
        case .moderate:
            return .orange
        case .strong:
            return .red
        case .major:
            return .purple
        }
    }

    /// High-contrast text color suitable for rendering magnitude text directly on light or dark surfaces.
    func accessibleTextColor(for colorScheme: ColorScheme) -> Color {
        if self == .light && colorScheme == .light {
            return Color(red: 0.72, green: 0.50, blue: 0.0)
        }
        return color
    }

    var accessibilityDescription: String {
        "\(label), magnitude \(rangeText)"
    }
}
