import SwiftUI

/// Why a message is being sent. Decides its wording and whether it replaces the previous bubble.
enum MessageKind: Equatable {
    case invite, joined, started, guess(round: Int), finished, results
}

enum Stage: Equatable {
    case home
    case join
    case tooLate
    case needsUpdate
    case lobby
    case countdown(until: Double)
    /// Deadline only: about to start a timed round.
    case ready(round: Int)
    case playing(round: Int, until: Double?)
    case reveal(round: Int, until: Double?)
    case waiting
    case final
}

@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var game: Game?
    @Published private(set) var stage: Stage = .home
    @Published private(set) var playerID: String
    @Published var name: String { didSet { defaults.set(name, forKey: "name.\(playerID)") } }
    /// The pin on the guess map, movable until it is submitted.
    @Published var pin: Coordinate?
    /// True when friends may not have this player's latest guesses yet.
    @Published private(set) var needsSync = false
    @Published var isCompact = false
    @Published var setupMode: Mode?

    /// Finds places while the setup screen is open, so an invite can go out the moment it's tapped.
    let finder = SpotFinder()

    /// Sends the match to the chat and reports whether it went. Nil when playing solo.
    var transport: ((Game, MessageKind, @escaping @MainActor (Bool) -> Void) -> Void)?
    var requestExpand: () -> Void = {}
    var participantCount: () -> Int = { 1 }

    private let defaults: UserDefaults
    private var reviewing: Int?
    private var pinRound: Int?
    /// Deadline only: opening a match waits for a tap before the next round's clock starts.
    private var waitingToStart = false
    private var timer: Timer?

    init(playerID: String = "me", defaults: UserDefaults = .standard) {
        self.playerID = playerID
        self.defaults = defaults
        name = defaults.string(forKey: "name.\(playerID)") ?? ""
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    deinit { timer?.invalidate() }

    nonisolated static var now: Double { GameCodec.rounded(Date().timeIntervalSince1970) }

    var me: Player? { game?.players[playerID] }
    var cleanName: String { GameCodec.cleanName(name) }

    /// Messages gives each person in a chat their own id on this device, so set it before opening a match.
    func identify(as id: String) {
        guard id != playerID else { return }
        playerID = id
        name = defaults.string(forKey: "name.\(id)") ?? ""
    }

    // MARK: Starting

    private var recentRegions: [Int] { defaults.array(forKey: "recentRegions") as? [Int] ?? [] }

    func findSpots(_ rounds: Int) { finder.start(rounds, avoiding: recentRegions) }

    func create(mode: Mode, rounds: Int, seconds: Int, hours: Int) {
        guard finder.spots.count >= rounds else { return }
        let now = Self.now
        let spots = finder.take(rounds)
        defaults.set(Array((spots.map(\.region) + recentRegions).prefix(Region.all.count / 2)), forKey: "recentRegions")

        var g = Game(id: Self.newID(), mode: mode, spots: spots, roundSeconds: seconds, hostID: playerID)
        if mode == .deadline {
            g.deadline = now + Double(hours) * 3600
            g.expected = max(2, participantCount())
        }
        g.join(id: playerID, name: mode == .solo ? "You" : cleanName, at: now)
        setupMode = nil
        show(g)
        if mode != .solo { send(.invite) }
    }

    private static func newID() -> String {
        String((0..<8).map { _ in "abcdefghijkmnpqrstuvwxyz23456789".randomElement()! })
    }

    /// Opens a match from a tapped bubble, folding in anything this phone already knew about it.
    func open(_ incoming: Game) {
        setupMode = nil
        let changed = game?.id != incoming.id
        var g = incoming
        if let saved = load(incoming.id) { g.merge(saved) }
        if changed { needsSync = g.players[playerID] != incoming.players[playerID] }
        show(g)
    }

    /// A message arrived while the game is on screen.
    func receive(_ incoming: Game) {
        if var g = game, g.id == incoming.id {
            g.merge(incoming)
            update(g)
        } else if var saved = load(incoming.id) {
            saved.merge(incoming)
            save(saved)
        }
    }

    func goHome() {
        game = nil
        reviewing = nil
        needsSync = false
        tick()
    }

    // MARK: Playing

    func join() {
        guard var g = game, !cleanName.isEmpty else { return }
        g.join(id: playerID, name: cleanName, at: Self.now)
        update(g)
        if g.mode == .live { send(.joined) }
    }

    func startLive() {
        guard var g = game, g.mode == .live, g.startAt == nil else { return }
        g.startAt = Self.now + 6 // Time for the message to reach everyone.
        update(g)
        send(.started)
    }

    func submit() {
        guard var g = game, let pin = pin, case .playing(let round, _) = stage else { return }
        g.submit(Guess(coordinate: GameCodec.rounded(pin), at: Self.now), round: round, playerID: playerID)
        if g.mode != .live { reviewing = round }
        if g.mode != .solo { needsSync = true }
        update(g)
        if g.mode == .live { send(.guess(round: round)) }
    }

    /// Moves on from a reveal when playing at your own pace.
    func next() {
        guard let g = game else { return }
        reviewing = nil
        waitingToStart = false
        tick()
        if g.mode == .deadline, g.hasFinished(playerID), needsSync { send(.finished) }
    }

    // MARK: Deadline clock

    func startRound() {
        waitingToStart = false
        tick()
    }

    /// Street view is on screen, so this player's clock starts. It's saved and keeps running if they leave.
    func streetReady(_ round: Int) {
        guard let g = game, g.mode == .deadline, me?.guesses[round] == nil, clockEnd(g, round) == nil else { return }
        var clocks = defaults.dictionary(forKey: clockKey) as? [String: Double] ?? [:]
        clocks = clocks.filter { $0.value > Self.now - 14 * 86400 }
        clocks["\(g.id).\(round)"] = Self.now
        defaults.set(clocks, forKey: clockKey)
        tick()
    }

    private var clockKey: String { "clocks.\(playerID)" }

    private func clockEnd(_ g: Game, _ round: Int) -> Double? {
        let clocks = defaults.dictionary(forKey: clockKey) as? [String: Double]
        return clocks?["\(g.id).\(round)"].map { $0 + Double(g.roundSeconds) }
    }

    /// Records a round whose clock ran out with no pin, including while the player was away.
    private func missIfOutOfTime(at now: Double) {
        guard var g = game, g.mode == .deadline, reviewing == nil, !g.resultsOpen(at: now),
              let round = g.nextRound(for: playerID), g.players[playerID] != nil,
              let end = clockEnd(g, round), now >= end else { return }
        g.submit(.miss(at: GameCodec.rounded(now)), round: round, playerID: playerID)
        reviewing = round
        needsSync = true
        game = g
        save(g)
    }

    func send(_ kind: MessageKind) {
        guard let g = game, let transport = transport else { return }
        transport(g, kind) { [weak self] ok in
            guard let self = self, self.game?.id == g.id else { return }
            // A guess made while this was on its way still needs sending.
            if ok { self.needsSync = self.game?.players[self.playerID] != g.players[self.playerID] }
        }
    }

    // MARK: Results

    func region(_ round: Int) -> Region? {
        game.flatMap { g in g.spots.indices.contains(round) ? Region.find(g.spots[round].region) : nil }
    }

    /// Gets a round's street view ready before it starts.
    func prefetch(_ round: Int) {
        guard let g = game, g.spots.indices.contains(round) else { return }
        StreetScenes.prefetch(g.spots[round].coordinate)
    }

    func standings(through round: Int) -> [Game.Standing] {
        game?.standings(through: round) ?? []
    }

    func total(before round: Int) -> Int {
        standings(through: round - 1).first { $0.id == playerID }?.total ?? 0
    }

    /// Everyone whose guess may be shown. In deadline play that is only you until results open.
    func visiblePlayers(at now: Double = GameModel.now) -> [Player] {
        guard let g = game else { return [] }
        let all = g.players.values.sorted { ($0.joinedAt, $0.id) < ($1.joinedAt, $1.id) }
        return g.mode == .deadline && !g.resultsOpen(at: now) ? all.filter { $0.id == playerID } : all
    }

    // MARK: State

    private func show(_ g: Game) {
        reviewing = nil
        waitingToStart = g.mode == .deadline
        pin = nil
        pinRound = nil
        update(g)
        requestExpand()
    }

    private func update(_ g: Game) {
        if g != game { game = g }
        save(g)
        tick()
    }

    private func tick() {
        let now = Date().timeIntervalSince1970
        // Lock in an unsubmitted pin as a live round runs out, or if a friend's guess arrives late and has already ended it.
        if case .playing(let round, let until?) = stage, now >= until - 0.3 || !isPlaying(round, at: now), pin != nil, pinRound == round,
           let me = me, me.guesses[round] == nil {
            submit()
            return
        }
        missIfOutOfTime(at: now)
        let s = currentStage(at: now)
        if case .playing(let round, _) = s, pinRound != round {
            pinRound = round
            pin = nil
        }
        if s != stage { stage = s }
    }

    private func isPlaying(_ round: Int, at now: Double) -> Bool {
        if case .playing(round, _) = currentStage(at: now) { return true }
        return false
    }

    /// Live only: who started the ten-second rush, while this player still has to guess.
    func rusher(in round: Int) -> String? {
        guard let g = game, g.mode == .live, me?.guesses[round] == nil else { return nil }
        return g.players.values.filter { $0.guesses[round] != nil && $0.joinedAt <= g.startAt ?? 0 }
            .min { ($0.guesses[round]?.at ?? 0, $0.id) < ($1.guesses[round]?.at ?? 0, $1.id) }?.name
    }

    private func currentStage(at now: Double) -> Stage {
        guard let g = game else { return .home }
        guard g.spots.allSatisfy({ Region.find($0.region) != nil }) else { return .needsUpdate }
        if g.players[playerID] == nil {
            guard g.resultsOpen(at: now) else { return .join }
            return g.players.values.contains { !$0.guesses.isEmpty } ? .final : .tooLate
        }
        switch g.mode {
        case .live:
            switch g.livePhase(at: now) {
            case .lobby: return .lobby
            case .countdown(let t): return .countdown(until: t)
            case .playing(let r, let t): return .playing(round: r, until: t)
            case .reveal(let r, let t): return .reveal(round: r, until: t)
            case .finished: return .final
            }
        case .deadline, .solo:
            if let r = reviewing { return .reveal(round: r, until: nil) }
            if g.resultsOpen(at: now) { return .final }
            if let r = g.nextRound(for: playerID) {
                guard g.mode == .deadline else { return .playing(round: r, until: nil) }
                let end = clockEnd(g, r)
                return waitingToStart && end == nil ? .ready(round: r) : .playing(round: r, until: end)
            }
            return .waiting
        }
    }

    // MARK: Saving

    private var storeKey: String { "games.\(playerID)" }

    private func load(_ id: String) -> Game? {
        let list = defaults.stringArray(forKey: storeKey) ?? []
        return list.lazy.compactMap(GameCodec.decode).first { $0.id == id }
    }

    private func save(_ g: Game) {
        let old = (defaults.stringArray(forKey: storeKey) ?? []).filter { !$0.hasPrefix("\(GameCodec.version)~\(g.id)~") }
        defaults.set(Array(([GameCodec.encode(g)] + old).prefix(20)), forKey: storeKey)
    }

    /// The most recent match still being played, for picking it back up from the app drawer.
    var resumable: Game? {
        let now = Self.now
        return (defaults.stringArray(forKey: storeKey) ?? []).lazy.compactMap(GameCodec.decode).first {
            $0.mode == .deadline && !$0.resultsOpen(at: now) && !$0.hasFinished(self.playerID)
        }
    }

    #if DEBUG
    /// Puts a prepared match on screen, for previews and screenshots.
    func preview(_ g: Game, reviewing round: Int? = nil, pin: Coordinate? = nil) {
        game = g
        reviewing = round
        tick()
        self.pin = pin
    }
    #endif
}
