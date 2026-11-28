import SwiftUI

struct MagnitudeBadgeView: View {
    let magnitude: Double?
    let severity: MagnitudeSeverity
    var size: BadgeSize = .regular

    @ScaledMetric(relativeTo: .body) private var scaleFactor: CGFloat = 1.0

    enum BadgeSize {
        case compact
        case regular
        case large

        var minWidth: CGFloat {
            switch self {
            case .compact: return 44
            case .regular: return 54
            case .large: return 72
            }
        }

        var minHeight: CGFloat {
            switch self {
            case .compact: return 36
            case .regular: return 48
            case .large: return 64
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .compact: return 10
            case .regular: return 12
            case .large: return 16
            }
        }

        var font: Font {
            switch self {
            case .compact: return .subheadline.weight(.bold).monospacedDigit()
            case .regular: return .title3.weight(.bold).monospacedDigit()
            case .large: return .title.weight(.bold).monospacedDigit()
            }
        }
    }

    private var formattedValue: String {
        guard let magnitude else { return "—" }
        return String(format: "%.1f", magnitude)
    }

    private var foregroundColor: Color {
        switch severity {
        case .light:
            return .black
        case .minor, .moderate, .strong, .major:
            return .white
        }
    }

    var body: some View {
        let clampedScale = min(max(scaleFactor, 0.9), 1.45)

        Text(formattedValue)
            .font(size.font)
            .foregroundStyle(foregroundColor)
            .minimumScaleFactor(0.7)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(
                minWidth: size.minWidth * clampedScale,
                minHeight: size.minHeight * clampedScale
            )
            .background(severity.color, in: RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous))
            .accessibilityLabel("Magnitude \(formattedValue), \(severity.label)")
    }
}
