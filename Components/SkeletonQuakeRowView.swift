import SwiftUI

struct SkeletonQuakeRowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.secondary.opacity(0.22))
                .frame(width: 54, height: 48)

            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.secondary.opacity(0.24))
                    .frame(height: 16)
                    .frame(maxWidth: 220)

                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(.secondary.opacity(0.18))
                        .frame(width: 78, height: 12)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(.secondary.opacity(0.18))
                        .frame(width: 92, height: 12)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .opacity(reduceMotion ? 1.0 : (isAnimating ? 0.45 : 1.0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct SkeletonQuakeListView: View {
    var count: Int = 8

    var body: some View {
        List {
            ForEach(0..<count, id: \.self) { _ in
                SkeletonQuakeRowView()
            }
        }
        .listStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading earthquakes")
    }
}
