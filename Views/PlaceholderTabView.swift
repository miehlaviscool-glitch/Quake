import SwiftUI

struct PlaceholderTabView: View {
    let tab: AppTab

    private var appVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "v\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    ContentUnavailableView(
                        tab.title,
                        systemImage: tab.systemImage,
                        description: Text(tab.emptyStateDescription)
                    )
                    .padding(.top, 24)

                    if tab == .feed || tab == .map {
                        MagnitudeLegendView()
                            .padding(.horizontal)
                    }

                    if tab == .settings {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Build Info")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)

                            LabeledContent("Version", value: appVersionText)
                            LabeledContent("Bundle ID", value: AppIdentifiers.current.appBundleID)
                            LabeledContent("App Group", value: AppIdentifiers.current.appGroupID)
                            LabeledContent("Data Source", value: "USGS Earthquake Hazards Program")
                        }
                        .font(.subheadline)
                        .padding()
                        .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal)
                    }
                }
                .padding(.bottom, 32)
            }
            .navigationTitle(tab.title)
        }
    }
}

#Preview {
    PlaceholderTabView(tab: .feed)
}
