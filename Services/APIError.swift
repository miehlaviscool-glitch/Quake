import Foundation

/// Typed errors surfaced by the USGS networking and decoding layer.
enum APIError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case networkUnavailable
    case requestTimedOut
    case rateLimited
    case httpStatus(Int)
    case decodingFailed(String)
    case cancelled
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The earthquake data URL is invalid."
        case .networkUnavailable:
            return "You appear to be offline."
        case .requestTimedOut:
            return "The request to USGS timed out."
        case .rateLimited:
            return "USGS temporarily rate-limited requests. Please wait a moment and try again."
        case .httpStatus(let code):
            return "USGS returned an unexpected server error (HTTP \(code))."
        case .decodingFailed:
            return "Unable to read the earthquake data returned by USGS."
        case .cancelled:
            return "The request was cancelled."
        case .unknown(let message):
            return message.isEmpty ? "An unexpected error occurred." : message
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .networkUnavailable:
            return "Check your internet connection and pull to refresh."
        case .requestTimedOut, .httpStatus, .rateLimited:
            return "Try again in a moment."
        case .decodingFailed:
            return "USGS may be experiencing a temporary feed format issue."
        case .invalidURL, .cancelled, .unknown:
            return nil
        }
    }

    var isRetryable: Bool {
        switch self {
        case .networkUnavailable, .requestTimedOut, .rateLimited, .httpStatus:
            return true
        case .invalidURL, .decodingFailed, .cancelled, .unknown:
            return false
        }
    }

    static func map(_ error: Error) -> APIError {
        if let apiError = error as? APIError {
            return apiError
        }
        if error is CancellationError {
            return .cancelled
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled:
                return .cancelled
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return .networkUnavailable
            case .timedOut:
                return .requestTimedOut
            default:
                return .unknown(urlError.localizedDescription)
            }
        }
        return .unknown(error.localizedDescription)
    }
}
