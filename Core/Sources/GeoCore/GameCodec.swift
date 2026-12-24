import Foundation

/// Packs a match into a message link. Messages allows 5,000 characters, which this fits with a full 32-person chat.
///
/// Layout: `2~id~mode~spots~seconds~start~deadline~expected~host~player~player…`
/// Spot: `region.lat.lng`, separated by `*`.
/// Player: `id*name*joined*guess*guess…`, guess: `lat.lng.time`, `n.time` if missed, or empty. Numbers are base 36.
enum GameCodec {
    static let version = "2"
    static let maxLength = 5000
    static let maxNameLength = 12
    private static let base = "https://geodrop.invalid/g" // Never resolves, so nothing leaks if opened on a Mac.

    static func url(for game: Game) -> URL? {
        var c = URLComponents(string: base)
        c?.queryItems = [URLQueryItem(name: "s", value: encode(game))]
        return c?.url
    }

    static func game(from url: URL) -> Game? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "s" }?.value.flatMap(decode)
    }

    /// Nicknames are limited to letters, numbers and spaces so they stay short in a link.
    static func cleanName(_ s: String) -> String {
        let kept = String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " })
        return String(kept.trimmingCharacters(in: .whitespaces).prefix(maxNameLength))
    }

    static func encode(_ g: Game) -> String {
        let head = [version, g.id, g.mode.rawValue, g.spots.map { [int($0.region), fine($0.coordinate.lat), fine($0.coordinate.lng)].joined(separator: ".") }.joined(separator: "*"), int(g.roundSeconds),
                    g.startAt.map(time) ?? "", g.deadline.map(time) ?? "", int(g.expected), g.hostID]
        let players = g.players.values.sorted { $0.id < $1.id }.map { p -> String in
            let guesses = g.spots.indices.map { i -> String in
                guard let x = p.guesses[i] else { return "" }
                if x.missed { return "n." + time(x.at) }
                return [degrees(x.coordinate.lat), degrees(x.coordinate.lng), time(x.at)].joined(separator: ".")
            }
            return ([p.id, cleanName(p.name).replacingOccurrences(of: " ", with: "_"), time(p.joinedAt)] + guesses)
                .joined(separator: "*")
        }
        return (head + players).joined(separator: "~")
    }

    static func decode(_ s: String) -> Game? {
        let f = s.components(separatedBy: "~")
        guard s.count <= maxLength, f.count >= 9, f[0] == version, !f[1].isEmpty, let mode = Mode(rawValue: f[2]),
              let seconds = Int(f[4], radix: 36), (5...3600).contains(seconds),
              let expected = Int(f[7], radix: 36) else { return nil }
        let rawSpots = f[3].components(separatedBy: "*")
        let spots = rawSpots.compactMap { raw -> Spot? in
            let n = raw.components(separatedBy: ".").compactMap { Int($0, radix: 36) }
            guard n.count == 3, n[0] >= 0, abs(n[1]) <= 9_000_000, abs(n[2]) <= 18_100_000 else { return nil }
            return Spot(region: n[0], coordinate: Coordinate(lat: Double(n[1]) / 100_000, lng: Double(n[2]) / 100_000))
        }
        guard spots.count == rawSpots.count, spots.count <= 10 else { return nil }
        var g = Game(id: f[1], mode: mode, spots: spots, roundSeconds: seconds, startAt: readTime(f[5]),
                     deadline: readTime(f[6]), expected: expected, hostID: f[8])
        for part in f.dropFirst(9) {
            let v = part.components(separatedBy: "*")
            guard v.count >= 3, !v[0].isEmpty, let joined = readTime(v[2]) else { continue }
            var p = Player(id: v[0], name: cleanName(v[1].replacingOccurrences(of: "_", with: " ")), joinedAt: joined)
            for (i, raw) in v.dropFirst(3).enumerated() where i < spots.count {
                let n = raw.components(separatedBy: ".")
                if n.count == 2, n[0] == "n", let at = readTime(n[1]) { p.guesses[i] = .miss(at: at); continue }
                guard n.count == 3, let lat = readDegrees(n[0]), let lng = readDegrees(n[1]), let at = readTime(n[2]),
                      abs(lat) <= 90, abs(lng) <= 180 else { continue }
                p.guesses[i] = Guess(coordinate: Coordinate(lat: lat, lng: lng), at: at)
            }
            g.players[p.id] = p
        }
        return g
    }

    /// Rounds a value the way a trip through a message would, so every phone scores the same guess identically.
    static func rounded(_ c: Coordinate) -> Coordinate {
        Coordinate(lat: (c.lat * 1000).rounded() / 1000, lng: (c.lng * 1000).rounded() / 1000)
    }
    /// Round starts keep about a metre of precision, so every phone asks for the same street view.
    static func roundedSpot(_ c: Coordinate) -> Coordinate {
        Coordinate(lat: (c.lat * 100_000).rounded() / 100_000, lng: (c.lng * 100_000).rounded() / 100_000)
    }
    static func rounded(_ t: Double) -> Double { (t * 10).rounded() / 10 }

    private static func int(_ n: Int) -> String { String(n, radix: 36) }
    private static func fine(_ d: Double) -> String { int(Int((d * 100_000).rounded())) }
    private static func degrees(_ d: Double) -> String { int(Int((d * 1000).rounded())) }
    private static func readDegrees(_ s: String) -> Double? { Int(s, radix: 36).map { Double($0) / 1000 } }
    private static func time(_ t: Double) -> String { int(Int((t * 10).rounded())) }
    private static func readTime(_ s: String) -> Double? { Int(s, radix: 36).map { Double($0) / 10 } }
}
