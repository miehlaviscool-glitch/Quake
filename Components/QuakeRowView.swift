import SwiftUI

struct QuakeRowView: View {
    let quake: Feature
    var distanceKm: Double? = nil
    var unit: DistanceUnit = .kilometers

    private var relativeTimeText: String {
        QuakeFormatters.relativeTime(from: quake.date)
    }

    private var depthText: String {
        QuakeFormatters.depth(quake.depthKm, unit: unit)
    }

    private var distanceText: String? {
        QuakeFormatters.distance(distanceKm, unit: unit)
    }

    private var accessibilitySummary: String {
        var parts: [String] = [
            "Magnitude \(quake.formattedMagnitude), \(quake.severity.label)",
            quake.displayPlace,
            relativeTimeText,
            depthText
        ]
        if let distanceText {
            parts.append(distanceText)
        }
        if quake.isTsunamiWarning {
            parts.append("Tsunami advisory issued")
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            MagnitudeBadgeView(
                magnitude: quake.magnitude,
                severity: quake.severity
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(quake.displayPlace)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Spacer(minLength: 4)

                    if quake.isTsunamiWarning {
                        Image(systemName: "water.waves")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.blue, in: Capsule())
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 10) {
                    Label(relativeTimeText, systemImage: "clock")
                    Label(depthText, systemImage: "arrow.down.to.line")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                if let distanceText {
                    Label(distanceText, systemImage: "location")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }
}
