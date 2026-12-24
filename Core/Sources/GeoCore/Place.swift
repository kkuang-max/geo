import Foundation

/// A 360° photo and where it was taken. Listed in Places.json; never reuse or renumber an id.
struct Place: Codable, Equatable, Identifiable {
    var id: Int
    var file: String
    var lat: Double
    var lng: Double
    var name: String
    var country: String
    var author: String
    var license: String
    var source: String

    var coordinate: Coordinate { Coordinate(lat: lat, lng: lng) }
}

enum PlacePicker {
    /// Picks rounds at random, avoiding recently played places and repeated countries where it can.
    static func pick(_ count: Int, from places: [Place], avoiding recent: [Int]) -> [Int] {
        let fresh = places.filter { !recent.contains($0.id) }.shuffled()
        let stale = places.filter { recent.contains($0.id) }.shuffled()
        var chosen: [Place] = []
        for p in fresh where chosen.count < count && !chosen.contains(where: { $0.country == p.country }) { chosen.append(p) }
        for p in fresh + stale where chosen.count < count && !chosen.contains(p) { chosen.append(p) }
        return chosen.map(\.id)
    }
}
