import SwiftUI

struct ErrorStateView: View {
    let error: APIError
    let onRetry: () -> Void

    private var iconName: String {
        switch error {
        case .networkUnavailable:
            return "wifi.slash"
        case .requestTimedOut:
            return "clock.badge.exclamationmark"
        case .rateLimited:
            return "hourglass"
        default:
            return "exclamationmark.triangle"
        }
    }

    private var titleText: String {
        switch error {
        case .networkUnavailable:
            return "No Internet Connection"
        case .requestTimedOut:
            return "Request Timed Out"
        case .rateLimited:
            return "USGS Temporarily Busy"
        default:
            return "Unable to Load Earthquakes"
        }
    }

    var body: some View {
        ContentUnavailableView {
            Label(titleText, systemImage: iconName)
        } description: {
            VStack(spacing: 6) {
                if let description = error.errorDescription {
                    Text(description)
                }
                if let suggestion = error.recoverySuggestion {
                    Text(suggestion)
                }
            }
        } actions: {
            Button(action: onRetry) {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("Retry loading earthquakes")
        }
    }
}
