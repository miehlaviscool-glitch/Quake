import SwiftUI

struct MagnitudeBadgeView: View {
    let magnitude: Double?
    let severity: MagnitudeSeverity
    var size: BadgeSize = .regular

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
        Text(formattedValue)
            .font(size.font)
            .foregroundStyle(foregroundColor)
            .minimumScaleFactor(0.75)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(minWidth: size.minWidth, minHeight: size.minHeight)
            .background(severity.color, in: RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous))
            .accessibilityLabel("Magnitude \(formattedValue), \(severity.label)")
    }
}

#Preview {
    HStack(spacing: 12) {
        MagnitudeBadgeView(magnitude: 1.8, severity: .minor)
        MagnitudeBadgeView(magnitude: 4.2, severity: .light)
        MagnitudeBadgeView(magnitude: 5.5, severity: .moderate)
        MagnitudeBadgeView(magnitude: 6.4, severity: .strong)
        MagnitudeBadgeView(magnitude: 7.8, severity: .major)
    }
    .padding()
}
