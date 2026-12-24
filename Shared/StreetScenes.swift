import MapKit

/// Loads Apple Look Around scenes, keeping recent ones so the next round can open at once.
@MainActor
enum StreetScenes {
    private static var cache: [(Coordinate, MKLookAroundScene)] = []

    /// Nil means Apple has no street view there. Throws if it couldn't be reached.
    static func scene(at c: Coordinate) async throws -> MKLookAroundScene? {
        if let hit = cache.first(where: { $0.0 == c }) { return hit.1 }
        guard let scene = try await MKLookAroundSceneRequest(coordinate: c.cl).scene else { return nil }
        cache = Array(([(c, scene)] + cache).prefix(12))
        return scene
    }

    static func prefetch(_ c: Coordinate) {
        Task { _ = try? await scene(at: c) }
    }
}

/// Finds random spots that really have street view, ahead of the match being created.
@MainActor
final class SpotFinder: ObservableObject {
    @Published private(set) var spots: [Spot] = []
    @Published private(set) var failed = false
    private var task: Task<Void, Never>?

    func start(_ count: Int, avoiding recent: [Int]) {
        guard task == nil, spots.count < count else { return }
        failed = false
        task = Task { [weak self] in
            await self?.search(count, avoiding: recent)
            self?.task = nil
        }
    }

    func take(_ count: Int) -> [Spot] {
        task?.cancel()
        defer { spots = [] }
        return Array(spots.prefix(count))
    }

    private func search(_ count: Int, avoiding recent: [Int]) async {
        var errors = 0
        for region in Region.order(avoiding: recent) where !spots.contains(where: { $0.region == region.id }) {
            // A few random points, then the centre, before moving on to somewhere else.
            for point in (0..<4).map({ _ in region.randomPoint() }) + [GameCodec.roundedSpot(region.center)] {
                if Task.isCancelled || spots.count >= count { return }
                do {
                    guard try await StreetScenes.scene(at: point) != nil else { continue }
                    if Task.isCancelled { return }
                    spots.append(Spot(region: region.id, coordinate: point))
                    errors = 0
                    break
                } catch {
                    errors += 1
                    if errors >= 4 { failed = true; return }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }
            }
        }
        if spots.count < count { failed = true }
    }
}
