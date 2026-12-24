import Combine
import MapKit
import SwiftUI

// MARK: Playing a round

struct PlayView: View {
    @ObservedObject var model: GameModel
    let round: Int
    let until: Double?
    @StateObject private var ui = RoundUI()
    @State private var scene: MKLookAroundScene?
    @State private var failed = false

    var body: some View {
        GeometryReader { geo in
            // The same layout sits underneath, so the round is playable while street view loads or if it can't.
            VStack(spacing: 0) {
                RoundHeader(model: model, ui: ui, round: round, until: until).frame(height: RoundUI.topBar)
                Group {
                    if failed {
                        VStack(spacing: 14) {
                            Text("Street view didn't load.").font(.headline).foregroundColor(.paper)
                            Button("Try again") { Task { await load() } }.buttonStyle(QuietButton()).frame(width: 180)
                        }
                    } else {
                        ProgressView().tint(.paper)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.panel)
                if scene == nil {
                    GuessPanel(model: model, ui: ui, round: round)
                        .frame(height: RoundUI.bottomBar(open: ui.mapOpen, height: geo.size.height))
                }
            }
        }
        .background {
            if let scene = scene {
                StreetView(scene: scene, ui: ui, ended: ended) {
                    RoundHeader(model: model, ui: ui, round: round, until: until)
                } bottom: {
                    GuessPanel(model: model, ui: ui, round: round)
                }
            }
        }
        .task { await load() }
    }

    private var ended: AnyPublisher<Void, Never> {
        let round = round
        return model.$stage.filter {
            if case .playing(round, _) = $0 { return false }
            return true
        }.map { _ in }.eraseToAnyPublisher()
    }

    private func load() async {
        guard let spot = model.game?.spots[round] else { return }
        failed = false
        for attempt in 0..<4 {
            if let found = try? await StreetScenes.scene(at: spot.coordinate) {
                scene = found
                model.streetReady(round)
                return
            }
            try? await Task.sleep(nanoseconds: UInt64(attempt + 1) * 600_000_000)
            if Task.isCancelled { return }
        }
        failed = true
    }
}

struct RoundHeader: View {
    @ObservedObject var model: GameModel
    @ObservedObject var ui: RoundUI
    let round: Int
    let until: Double?

    /// Read live, because a friend's guess can bring the end forward mid-round.
    private var ends: Double? {
        if case .playing(round, let now) = model.stage { return now }
        return until
    }

    var body: some View {
        HStack(spacing: 18) {
            if let g = model.game {
                stat("Round", "\(round + 1)/\(g.rounds)")
                stat("Score", Format.number(model.total(before: round)))
                Spacer()
                HStack(spacing: 10) {
                    icon("arrow.uturn.backward", "Back to where you started") { ui.backToStart?() }
                    if g.mode != .live { icon("xmark", "Leave match") { model.goHome() } }
                }
                if let until = ends {
                    Ticking { now in
                        let left = until - now
                        Text(Format.clock(left))
                            .font(.title3.weight(.black)).monospacedDigit().foregroundColor(.white)
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(left <= 10 ? Color(hex: 0xC23B4E) : Color.violet, in: Capsule())
                            .accessibilityLabel("\(Int(max(0, left))) seconds left")
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.navy.ignoresSafeArea())
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2.weight(.bold)).foregroundColor(.lilac)
            Text(value).font(.headline.weight(.heavy)).monospacedDigit().foregroundColor(.paper)
        }
        .accessibilityElement(children: .combine)
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.subheadline.weight(.heavy)).foregroundColor(.paper)
                .frame(width: 40, height: 40).background(Color.raised, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

/// The guess map and submit button. Solid, because Apple's place name is behind it.
struct GuessPanel: View {
    @ObservedObject var model: GameModel
    @ObservedObject var ui: RoundUI
    let round: Int

    private var locked: Bool { model.me?.guesses[round] != nil }

    var body: some View {
        // One map that changes size, so its position and pin survive opening and closing.
        let layout = ui.mapOpen ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            ZStack(alignment: .topTrailing) {
                GuessMap(pin: $model.pin, color: PlayerColor.hex(model.playerID, in: model.game), isLocked: locked)
                    .allowsHitTesting(ui.mapOpen)
                    .accessibilityHidden(!ui.mapOpen)
                if ui.mapOpen {
                    Button { ui.mapOpen = false } label: { sizeIcon("arrow.down.right.and.arrow.up.left", 44) }
                        .padding(8).accessibilityLabel("Shrink map")
                } else {
                    Button { ui.mapOpen = true } label: { Color.clear.contentShape(Rectangle()) }
                        .accessibilityLabel(model.pin == nil ? "Open map to guess" : "Open map to change your guess")
                    sizeIcon("arrow.up.left.and.arrow.down.right", 32).padding(6)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(spacing: 8) {
                if let name = model.rusher(in: round) {
                    Text("\(name) guessed! Drop your pin now.")
                        .font(.subheadline.weight(.heavy)).foregroundColor(.white)
                        .multilineTextAlignment(.center).minimumScaleFactor(0.8)
                }
                footer
            }
        }
        .onChange(of: model.rusher(in: round) != nil) { rushing in
            if rushing { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.navy.ignoresSafeArea())
    }

    private func sizeIcon(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name).font(.footnote.weight(.heavy)).foregroundColor(.white)
            .frame(width: size, height: size).background(Color.navy, in: Circle())
    }

    @ViewBuilder private var footer: some View {
        if locked {
            VStack(spacing: 8) {
                Text(waitingText)
                    .font(.subheadline.weight(.heavy)).foregroundColor(.paper).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 52)
                if model.needsSync, model.transport != nil {
                    Button("Send guess again") { model.send(.guess(round: round)) }.buttonStyle(QuietButton())
                }
            }
        } else if model.pin == nil {
            Button(ui.mapOpen ? "Tap the map to drop a pin" : "Guess") { ui.mapOpen = true }
                .buttonStyle(GoButton()).disabled(ui.mapOpen)
        } else {
            Button("Submit Guess") { model.submit() }.buttonStyle(GoButton())
        }
    }

    private var waitingText: String {
        guard let g = model.game else { return "" }
        let names = g.players.values.filter { $0.guesses[round] == nil }.map(\.name).sorted()
        switch names.count {
        case 0: return "Everyone's in"
        case 1...2: return "Locked in. Waiting for \(names.joined(separator: " and "))"
        default: return "Locked in. Waiting for \(names.count) players"
        }
    }
}

// MARK: Reveal

struct RevealView: View {
    @ObservedObject var model: GameModel
    let round: Int
    let until: Double?
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let g = model.game, let region = model.region(round) {
            let mine = g.result(for: model.playerID, round: round)
            VStack(spacing: 0) {
                RevealMap(answer: g.spots[round].coordinate, pins: pins(g))
                    .ignoresSafeArea(edges: .top)
                    .accessibilityLabel("Map showing \(region.name) and the guesses")
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(region.name).font(.title2.weight(.heavy)).foregroundColor(.paper)
                        Text(region.country).font(.subheadline.weight(.semibold)).foregroundColor(.lilac)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        if let r = mine {
                            Text("+\(Format.number(shown ? r.points : 0))")
                                .font(.system(size: 40, weight: .black)).monospacedDigit().foregroundColor(.go)
                            Spacer()
                            Text("\(Format.distance(r.distance)) away").font(.headline).foregroundColor(.paper)
                        } else {
                            Text(g.players[model.playerID]?.guesses[round]?.missed == true ? "Time ran out" : "No guess this round").font(.title3.weight(.heavy)).foregroundColor(.dim)
                        }
                    }
                    ScoreBar(points: shown ? mine?.points ?? 0 : 0)
                    if g.mode == .live { standings(g) }
                    footer(g)
                }
                .padding(20)
                .background(Color.navy)
            }
            .onAppear {
                model.prefetch(round + 1)
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9).delay(0.2)) { shown = true }
                if (mine?.points ?? 0) > 4000 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            }
        }
    }

    private func pins(_ g: Game) -> [RevealMap.Pin] {
        model.visiblePlayers().compactMap { p in
            g.result(for: p.id, round: round).map {
                RevealMap.Pin(name: p.name, color: PlayerColor.hex(p.id, in: g), coordinate: $0.guess)
            }
        }
    }

    private func standings(_ g: Game) -> some View {
        let rows = model.standings(through: round)
        return ScrollView {
            VStack(spacing: 10) {
                ForEach(rows) { s in
                    HStack(spacing: 10) {
                        Text("\(s.rank)").font(.subheadline.weight(.heavy)).foregroundColor(.dim).frame(width: 20)
                        Avatar(name: s.name, hex: PlayerColor.hex(s.id, in: g), size: 28)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(s.name).font(.subheadline.weight(.bold)).foregroundColor(.paper)
                            Text(g.result(for: s.id, round: round).map { Format.distance($0.distance) } ?? "No guess")
                                .font(.caption).foregroundColor(.dim)
                        }
                        Spacer()
                        Text(Format.number(s.total)).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundColor(.paper)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(height: min(CGFloat(rows.count) * 44, 150))
    }

    @ViewBuilder private func footer(_ g: Game) -> some View {
        let last = round == g.rounds - 1
        if let until = until {
            if model.needsSync {
                Button("Send my guess") { model.send(.guess(round: round)) }.buttonStyle(GoButton())
            }
            Ticking { now in
                Text("\(last ? "Final scores" : "Next round") in \(max(1, Int((until - now).rounded(.up))))")
                    .font(.headline).monospacedDigit().foregroundColor(.lilac)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
        } else {
            Button(last ? "Finish" : "Next round") { model.next() }.buttonStyle(GoButton())
        }
    }
}

struct ScoreBar: View {
    let points: Int
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.raised)
                Capsule().fill(Color.go).frame(width: geo.size.width * CGFloat(points) / CGFloat(Scoring.maxPoints))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

// MARK: Final scores

struct FinalView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let g = model.game {
            let rows = model.standings(through: g.rounds - 1)
            VStack(spacing: 14) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        headline(g, rows)
                        if g.mode != .solo {
                            Panel {
                                VStack(spacing: 14) { ForEach(rows) { row($0, g) } }
                            }
                        }
                        rounds(g, rows)
                    }
                }
                actions(g)
            }
            .padding(20)
        }
    }

    private func headline(_ g: Game, _ rows: [Game.Standing]) -> some View {
        let winners = rows.filter { $0.rank == 1 }
        let top = rows.first?.total ?? 0
        let title: String
        if g.mode == .solo { title = "Final score" }
        else if top == 0 { title = "Nobody scored" }
        else if winners.count > 1 { title = "It's a tie" }
        else { title = winners.first?.id == model.playerID ? "You win" : "\(winners.first?.name ?? "") wins" }
        return VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.largeTitle.weight(.black)).foregroundColor(.paper)
            Text(Format.number(top)).font(.system(size: 60, weight: .black)).monospacedDigit().foregroundColor(.go)
            Text("out of \(Format.number(g.rounds * Scoring.maxPoints))").font(.subheadline.weight(.semibold)).foregroundColor(.dim)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ s: Game.Standing, _ g: Game) -> some View {
        HStack(spacing: 12) {
            Text("\(s.rank)").font(.headline.weight(.black)).foregroundColor(s.rank == 1 ? .go : .dim).frame(width: 24)
            Avatar(name: s.name, hex: PlayerColor.hex(s.id, in: g))
            Text(s.id == model.playerID ? "\(s.name) (you)" : s.name).font(.headline).foregroundColor(.paper)
            Spacer()
            Text(Format.number(s.total)).font(.headline.weight(.heavy)).monospacedDigit().foregroundColor(.paper)
        }
        .accessibilityElement(children: .combine)
    }

    private func rounds(_ g: Game, _ rows: [Game.Standing]) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                Text(g.mode == .solo ? "Round by round" : "Your rounds").font(.subheadline.weight(.bold)).foregroundColor(.dim)
                ForEach(g.spots.indices, id: \.self) { i in
                    if let place = model.region(i) {
                        let points = rows.first { $0.id == model.playerID }?.perRound[i]
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(place.name), \(place.country)").font(.subheadline.weight(.semibold)).foregroundColor(.paper)
                                Spacer()
                                Text(points.map(Format.number) ?? "–").font(.subheadline.weight(.heavy)).monospacedDigit().foregroundColor(.paper)
                            }
                            ScoreBar(points: points ?? 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private func actions(_ g: Game) -> some View {
        if g.mode == .solo {
            CreateButton(finder: model.finder, title: "Play again", rounds: g.rounds, retry: { model.findSpots(g.rounds) }) {
                model.create(mode: .solo, rounds: g.rounds, seconds: 60, hours: 1)
            }
            .onAppear { model.findSpots(g.rounds) }
            Button("Done") { model.goHome() }.buttonStyle(QuietButton())
        } else {
            Button("Post results to chat") { model.send(.results) }.buttonStyle(GoButton())
            Button("Play again") {
                model.goHome()
                model.setupMode = g.mode
            }
            .buttonStyle(QuietButton())
        }
    }
}
