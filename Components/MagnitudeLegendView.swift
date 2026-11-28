import SwiftUI

struct MagnitudeLegendView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Magnitude Scale")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 110), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(MagnitudeSeverity.allCases) { severity in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(severity.color)
                            .frame(width: 12, height: 12)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(severity.rangeText)
                                .font(.caption.weight(.semibold))
                            Text(severity.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(severity.accessibilityDescription)
                }
            }
        }
    }
}

#Preview {
    MagnitudeLegendView()
        .padding()
}
