import Foundation
import Observation

@MainActor
@Observable
final class FeedViewModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case error(APIError)
    }

    var selectedPeriod: FeedPeriod
    var selectedLevel: FeedMagnitudeLevel
    var quakes: [Feature] = []
    var lastUpdated: Date?
    var state: LoadState = .idle
    var isRefreshing = false
    var offlineBannerMessage: String?

    private let client: USGSClientProtocol
    private var activeTask: Task<Void, Never>?

    init(
        client: USGSClientProtocol = USGSClient(),
        defaultPeriod: FeedPeriod = .day,
        defaultLevel: FeedMagnitudeLevel = .m2_5
    ) {
        self.client = client
        self.selectedPeriod = defaultPeriod
        self.selectedLevel = defaultLevel
    }

    var isLoadingInitial: Bool {
        state == .loading && quakes.isEmpty
    }

    var isEmpty: Bool {
        state == .loaded && quakes.isEmpty
    }

    var errorValue: APIError? {
        if case .error(let apiError) = state {
            return apiError
        }
        return nil
    }

    func loadIfNeeded() async {
        guard state == .idle else { return }
        await load(forceRefresh: false)
    }

    func refresh() async {
        await load(forceRefresh: true)
    }

    func selectPeriod(_ period: FeedPeriod) {
        guard period != selectedPeriod else { return }
        selectedPeriod = period
        reloadForFilterChange()
    }

    func selectLevel(_ level: FeedMagnitudeLevel) {
        guard level != selectedLevel else { return }
        selectedLevel = level
        reloadForFilterChange()
    }

    func load(forceRefresh: Bool = false) async {
        let period = selectedPeriod
        let level = selectedLevel

        if quakes.isEmpty {
            state = .loading
        } else if forceRefresh {
            isRefreshing = true
        }

        do {
            let collection = try await client.fetchSummary(
                level: level,
                period: period,
                forceRefresh: forceRefresh
            )
            guard !Task.isCancelled else { return }
            quakes = Self.sortedByMostRecent(collection.features)
            lastUpdated = collection.metadata.generatedDate
            offlineBannerMessage = nil
            state = .loaded
        } catch {
            let apiError = APIError.map(error)
            guard apiError != .cancelled else {
                isRefreshing = false
                return
            }

            if let cached = await client.cachedSummary(level: level, period: period),
               !cached.features.isEmpty {
                quakes = Self.sortedByMostRecent(cached.features)
                lastUpdated = cached.metadata.generatedDate
                offlineBannerMessage = apiError.errorDescription ?? "Showing cached earthquake data."
                state = .loaded
            } else if !quakes.isEmpty {
                offlineBannerMessage = apiError.errorDescription ?? "Unable to refresh. Showing previous data."
                state = .loaded
            } else {
                offlineBannerMessage = nil
                state = .error(apiError)
            }
        }

        isRefreshing = false
    }

    private func reloadForFilterChange() {
        activeTask?.cancel()
        quakes = []
        offlineBannerMessage = nil
        state = .loading
        activeTask = Task { [weak self] in
            guard let self else { return }
            await self.load(forceRefresh: false)
        }
    }

    private static func sortedByMostRecent(_ features: [Feature]) -> [Feature] {
        features.sorted { lhs, rhs in
            (lhs.properties.time ?? 0) > (rhs.properties.time ?? 0)
        }
    }
}
