import Foundation
import Observation

@MainActor
@Observable
final class QuakeDetailViewModel {
    let quake: Feature
    var detail: EventDetail?
    var isLoadingDetail = false
    var detailError: APIError?

    private let client: USGSClientProtocol

    init(quake: Feature, client: USGSClientProtocol = USGSClient()) {
        self.quake = quake
        self.client = client
    }

    var effectiveMagnitude: Double? {
        detail?.properties.mag ?? quake.magnitude
    }

    var effectiveMagType: String? {
        let raw = detail?.properties.magType ?? quake.properties.magType
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed.uppercased()
    }

    var effectivePagerAlert: PagerAlert? {
        detail?.properties.alert ?? quake.properties.alert
    }

    var effectiveFeltCount: Int? {
        detail?.dyfiResponseCount ?? detail?.properties.felt ?? quake.properties.felt
    }

    var effectiveMMI: Double? {
        detail?.shakeMapMaxMMI ?? detail?.properties.mmi ?? quake.properties.mmi
    }

    var effectiveCDI: Double? {
        detail?.dyfiMaxCDI ?? detail?.properties.cdi ?? quake.properties.cdi
    }

    var isTsunamiWarning: Bool {
        (detail?.properties.tsunami ?? quake.properties.tsunami) == 1
    }

    var hasShakeMap: Bool {
        detail?.hasShakeMap ?? (quake.properties.types?.contains("shakemap") ?? false)
    }

    var hasDYFI: Bool {
        detail?.hasDYFI ?? (quake.properties.types?.contains("dyfi") ?? false)
    }

    var eventURL: URL? {
        if let raw = detail?.properties.url, let url = URL(string: raw) {
            return url
        }
        return quake.eventURL
    }

    var reviewStatusLabel: String {
        (detail?.properties.status ?? quake.properties.status ?? "Unknown").capitalized
    }

    func loadDetail(forceRefresh: Bool = false) async {
        guard let detailURL = quake.detailURL else {
            return
        }
        isLoadingDetail = true
        detailError = nil

        do {
            detail = try await client.fetchEventDetail(url: detailURL, forceRefresh: forceRefresh)
        } catch {
            let mapped = APIError.map(error)
            if mapped != .cancelled {
                detailError = mapped
            }
        }

        isLoadingDetail = false
    }
}
