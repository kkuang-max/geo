import Foundation

struct Coordinate: Equatable {
    var lat: Double
    var lng: Double

    /// Great-circle distance in kilometres.
    func distance(to other: Coordinate) -> Double {
        let r = Double.pi / 180
        let dLat = (other.lat - lat) * r
        let dLng = (other.lng - lng) * r
        let a = pow(sin(dLat / 2), 2) + cos(lat * r) * cos(other.lat * r) * pow(sin(dLng / 2), 2)
        return 6371.0088 * 2 * atan2(sqrt(a), sqrt(max(0, 1 - a)))
    }
}

struct Guess: Equatable {
    var coordinate: Coordinate
    /// When it was submitted, in seconds since 1970.
    var at: Double
    /// Deadline only: time ran out with no pin. Counts as played and scores nothing.
    var missed = false

    static func miss(at time: Double) -> Guess { Guess(coordinate: Coordinate(lat: 0, lng: 0), at: time, missed: true) }
}

/// Where a round starts, and the region it belongs to.
struct Spot: Equatable {
    var region: Int
    var coordinate: Coordinate
}

struct Player: Equatable, Identifiable {
    var id: String
    var name: String
    var joinedAt: Double
    /// Round index → guess.
    var guesses: [Int: Guess] = [:]
}

enum Mode: String, CaseIterable {
    case live = "L"
    case deadline = "D"
    case solo = "S"
}

enum Scoring {
    static let maxPoints = 5000

    /// 5,000 points on the spot, falling away exponentially with distance.
    static func points(distanceKm d: Double) -> Int {
        d <= 1 ? maxPoints : Int((Double(maxPoints) * exp(-d / 1492.7)).rounded())
    }
}

/// Where a live match is at a given moment.
enum LivePhase: Equatable {
    case lobby
    case countdown(until: Double)
    case playing(round: Int, until: Double)
    case reveal(round: Int, until: Double)
    case finished
}

/// The whole state of a match. There is no server: every message carries this, and each phone merges
/// what it receives with what it already knows, so the order messages arrive in does not matter.
struct Game: Equatable, Identifiable {
    static let revealSeconds = 12.0
    /// Live only: how long everyone else gets once someone has guessed.
    static let rushSeconds = 10.0
    /// Allows for small clock differences between phones.
    static let grace = 2.0

    var id: String
    var mode: Mode
    /// One per round.
    var spots: [Spot]
    /// Seconds per round. Shared in live play; in deadline play each player has their own clock. Unused solo.
    var roundSeconds: Int = 60
    /// Live only: when round one begins. Nil while in the lobby.
    var startAt: Double?
    /// Deadline only.
    var deadline: Double?
    /// Deadline only: how many people are in the chat, so results can open early once all have played.
    var expected: Int = 1
    var hostID: String
    var players: [String: Player] = [:]

    var rounds: Int { spots.count }

    // MARK: Changes

    mutating func join(id: String, name: String, at time: Double) {
        if players[id] != nil { players[id]?.name = name; return }
        players[id] = Player(id: id, name: name, joinedAt: time)
    }

    /// Records a guess. The first guess in a round is final.
    mutating func submit(_ guess: Guess, round: Int, playerID: String) {
        guard spots.indices.contains(round), players[playerID] != nil,
              players[playerID]?.guesses[round] == nil else { return }
        players[playerID]?.guesses[round] = guess
    }

    mutating func merge(_ other: Game) {
        guard other.id == id else { return }
        if let theirs = other.startAt { startAt = min(startAt ?? theirs, theirs) }
        for (pid, theirs) in other.players {
            guard var mine = players[pid] else { players[pid] = theirs; continue }
            if theirs.joinedAt < mine.joinedAt { mine.joinedAt = theirs.joinedAt }
            for (round, guess) in theirs.guesses {
                if let own = mine.guesses[round], own.at <= guess.at { continue }
                mine.guesses[round] = guess
            }
            players[pid] = mine
        }
    }

    // MARK: Progress

    func hasFinished(_ playerID: String) -> Bool {
        guard let p = players[playerID] else { return false }
        return spots.indices.allSatisfy { p.guesses[$0] != nil }
    }

    func nextRound(for playerID: String) -> Int? {
        spots.indices.first { players[playerID]?.guesses[$0] == nil }
    }

    /// Deadline play: nobody's score is shown until this is true.
    func resultsOpen(at now: Double) -> Bool {
        switch mode {
        case .live: return livePhase(at: now) == .finished
        case .solo: return players.keys.allSatisfy(hasFinished)
        case .deadline:
            if let deadline = deadline, now >= deadline { return true }
            return players.count >= expected && players.keys.allSatisfy(hasFinished)
        }
    }

    // MARK: Live timing

    /// Every phone works out the same timetable from the start time and the guesses, so rounds stay in step.
    /// Among everyone who joined before the start, the first guess leaves the others `rushSeconds`, and the round
    /// ends as soon as all have guessed.
    func roundWindow(_ round: Int) -> (start: Double, end: Double)? {
        guard var start = startAt, spots.indices.contains(round) else { return nil }
        let roster = players.values.filter { $0.joinedAt <= start }
        for i in 0...round {
            var end = start + Double(roundSeconds)
            let times = roster.compactMap { $0.guesses[i]?.at }
            if let first = times.min() { end = min(end, max(start, first + Game.rushSeconds)) }
            if !roster.isEmpty, times.count == roster.count, let last = times.max() {
                end = min(end, max(start, last + 1))
            }
            if i == round { return (start, end) }
            start = end + Game.revealSeconds
        }
        return nil
    }

    func livePhase(at now: Double) -> LivePhase {
        guard let startAt = startAt else { return .lobby }
        if now < startAt { return .countdown(until: startAt) }
        for i in spots.indices {
            guard let w = roundWindow(i) else { break }
            if now < w.end { return .playing(round: i, until: w.end) }
            if now < w.end + Game.revealSeconds { return .reveal(round: i, until: w.end + Game.revealSeconds) }
        }
        return .finished
    }

    // MARK: Results

    struct RoundResult: Equatable {
        var guess: Coordinate
        var distance: Double
        var points: Int
    }

    func result(for playerID: String, round: Int) -> RoundResult? {
        guard spots.indices.contains(round), let guess = players[playerID]?.guesses[round], !guess.missed else { return nil }
        // The full round, not the rush: a guess made before hearing of the first one still counts.
        if mode == .live, let w = roundWindow(round), guess.at > w.start + Double(roundSeconds) + Game.grace { return nil }
        if mode == .deadline, let deadline = deadline, guess.at > deadline + Game.grace { return nil }
        let d = guess.coordinate.distance(to: spots[round].coordinate)
        return RoundResult(guess: guess.coordinate, distance: d, points: Scoring.points(distanceKm: d))
    }

    struct Standing: Equatable, Identifiable {
        var id: String
        var name: String
        var total: Int
        /// Equal totals share a rank.
        var rank: Int
        var perRound: [Int?]
    }

    /// Standings counting rounds up to and including `lastRound`.
    func standings(through lastRound: Int) -> [Standing] {
        var rows = players.values.map { p -> Standing in
            let per = spots.indices.map { i -> Int? in
                i <= lastRound ? result(for: p.id, round: i)?.points : nil
            }
            return Standing(id: p.id, name: p.name, total: per.compactMap { $0 }.reduce(0, +), rank: 0, perRound: per)
        }
        rows.sort { ($1.total, $0.name, $0.id) < ($0.total, $1.name, $1.id) }
        for i in rows.indices {
            rows[i].rank = i > 0 && rows[i].total == rows[i - 1].total ? rows[i - 1].rank : i + 1
        }
        return rows
    }
}
