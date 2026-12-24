import SwiftUI

// MARK: Home

struct HomeView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let mode = model.setupMode {
            SetupView(model: model, mode: mode)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Where will you land?")
                    .font(.title3.weight(.heavy)).foregroundColor(.paper)
                HStack(spacing: 12) {
                    ModeTile(title: "Live Together", text: "Same place, same clock", art: .live) { choose(.live) }
                    ModeTile(title: "Play by Deadline", text: "Everyone plays when they can", art: .deadline) { choose(.deadline) }
                }
                if let g = model.resumable {
                    Button("Finish your match · round \((g.nextRound(for: model.playerID) ?? 0) + 1) of \(g.rounds)") { model.open(g) }
                        .buttonStyle(QuietButton())
                }
                if !model.isCompact { Spacer() }
            }
            .padding(16)
        }
    }

    private func choose(_ mode: Mode) {
        model.setupMode = mode
        model.requestExpand()
    }
}

struct ModeTile: View {
    enum Art { case live, deadline }
    let title: String, text: String, art: Art
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Spacer(minLength: 0)
                Text(title).font(.headline.weight(.heavy)).foregroundColor(.white)
                Text(text).font(.caption.weight(.medium)).foregroundColor(.white.opacity(0.85))
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: 190, alignment: .leading)
            .background { TileArt(art: art) }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Roads running to the horizon: noon for live play, dusk for deadline play.
struct TileArt: View {
    let art: ModeTile.Art
    var body: some View {
        let live = art == .live
        Canvas { ctx, size in
            let w = size.width, h = size.height, horizon = h * 0.42
            func fill(_ points: [(CGFloat, CGFloat)], _ hex: UInt32) {
                var p = Path()
                p.addLines(points.map { CGPoint(x: $0.0 * w, y: $0.1) })
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: hex)))
            }
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: live ? 0x6D4AE8 : 0x3B2A78)))
            let sun = CGSize(width: h * 0.24, height: h * 0.24)
            ctx.fill(Path(ellipseIn: CGRect(origin: CGPoint(x: w * 0.68, y: live ? h * 0.08 : horizon - sun.height * 0.6), size: sun)),
                     with: .color(Color(hex: live ? 0xFFE39A : 0xF08A5D)))
            fill([(0, horizon), (0.22, h * 0.2), (0.45, horizon)], live ? 0x5636C4 : 0x2C1F5E)
            fill([(0.3, horizon), (0.55, h * 0.27), (0.85, horizon)], live ? 0x4A2EAE : 0x251A50)
            ctx.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .color(Color(hex: live ? 0x2F8F63 : 0x1F4F4A)))
            fill([(0.48, horizon), (0.52, horizon), (0.95, h), (0.05, h)], 0x221F38)
            ctx.fill(Path(CGRect(x: 0, y: h * 0.55, width: w, height: h * 0.45)),
                     with: .linearGradient(Gradient(colors: [.clear, .navy.opacity(0.8)]),
                                           startPoint: CGPoint(x: 0, y: h * 0.55), endPoint: CGPoint(x: 0, y: h)))
        }
        .accessibilityHidden(true)
    }
}

// MARK: Setup

struct NameField: View {
    @ObservedObject var model: GameModel
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your nickname").font(.subheadline.weight(.bold)).foregroundColor(.dim)
            TextField("", text: $model.name, prompt: Text("Shown on the scoreboard").foregroundColor(.dim))
                .font(.headline).foregroundColor(.paper)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(Color.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Your nickname")
        }
    }
}

struct SetupView: View {
    @ObservedObject var model: GameModel
    let mode: Mode
    @AppStorage("setup.rounds") private var rounds = 5
    @AppStorage("setup.seconds") private var seconds = 60
    @AppStorage("setup.hours") private var hours = 24

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Button { model.setupMode = nil } label: {
                    Label("Back", systemImage: "chevron.left").font(.subheadline.weight(.bold)).foregroundColor(.lilac)
                        .frame(minHeight: 44)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(mode == .live ? "Live Together" : "Play by Deadline").font(.title.weight(.heavy)).foregroundColor(.paper)
                    Text(mode == .live
                         ? "Everyone keeps Messages open and plays each round at the same time. Once someone guesses, everyone else has 10 seconds."
                         : "Friends play when they like, and each round is timed. Scores stay hidden until everyone has played or the deadline passes.")
                        .font(.subheadline).foregroundColor(.dim)
                }
                NameField(model: model)
                Chips(title: "Rounds", options: [(3, "3"), (5, "5"), (8, "8")], selection: $rounds)
                Chips(title: "Time per round", options: [(30, "30 sec"), (60, "1 min"), (120, "2 min"), (180, "3 min")], selection: $seconds)
                if mode == .deadline {
                    Chips(title: "Deadline", options: [(1, "1 hour"), (6, "6 hours"), (24, "1 day"), (72, "3 days")], selection: $hours)
                }
                CreateButton(finder: model.finder, title: "Send invite", rounds: rounds, retry: { model.findSpots(rounds) }) {
                    model.create(mode: mode, rounds: rounds, seconds: seconds, hours: hours)
                }
                .disabled(model.cleanName.isEmpty)
            }
            .padding(20)
        }
        .task(id: rounds) { model.findSpots(rounds) }
    }
}

/// Starts a match once enough places with street view have been found.
struct CreateButton: View {
    @ObservedObject var finder: SpotFinder
    let title: String
    let rounds: Int
    let retry: () -> Void
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if finder.failed {
                Text("Couldn't reach Apple's street view. Check your connection and try again.")
                    .font(.subheadline).foregroundColor(.dim).multilineTextAlignment(.center)
                Button("Try again", action: retry).buttonStyle(QuietButton())
            } else {
                let found = finder.spots.count
                Button(found >= rounds ? title : "Finding places \(found)/\(rounds)", action: action)
                    .buttonStyle(GoButton()).disabled(found < rounds)
            }
        }
    }
}

// MARK: Join and lobby

struct JoinView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let g = model.game {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ModeBanner(game: g)
                    if g.mode == .live, g.startAt != nil {
                        Text("This match has already started. You can jump in, and any rounds you missed score zero.")
                            .font(.subheadline).foregroundColor(.dim)
                    }
                    PlayerList(model: model, title: g.mode == .live ? "In the lobby" : "Playing so far") { _ in nil }
                    NameField(model: model)
                    Button(g.mode == .live ? "Join match" : "Start playing") { model.join() }
                        .buttonStyle(GoButton())
                        .disabled(model.cleanName.isEmpty)
                }
                .padding(20)
            }
        }
    }
}

struct ModeBanner: View {
    let game: Game
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer()
            Text(game.mode == .live ? "Live Together" : "Play by Deadline").font(.title.weight(.heavy)).foregroundColor(.white)
            Ticking { now in
                Text(detail(now)).font(.subheadline.weight(.semibold)).foregroundColor(.white.opacity(0.9))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
        .background { TileArt(art: game.mode == .live ? .live : .deadline) }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func detail(_ now: Double) -> String {
        let rounds = "\(game.rounds) rounds"
        if game.mode == .live { return "\(rounds) · \(Format.clock(Double(game.roundSeconds))) each" }
        return "\(rounds) · \(Format.remaining((game.deadline ?? now) - now))"
    }
}

struct PlayerList: View {
    @ObservedObject var model: GameModel
    let title: String
    let status: (Player) -> String?

    var body: some View {
        let players = (model.game?.players.values.map { $0 } ?? []).sorted { ($0.joinedAt, $0.id) < ($1.joinedAt, $1.id) }
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.subheadline.weight(.bold)).foregroundColor(.dim)
                ForEach(players) { p in
                    HStack(spacing: 12) {
                        Avatar(name: p.name, hex: PlayerColor.hex(p.id, in: model.game))
                        Text(p.id == model.playerID ? "\(p.name) (you)" : p.name).font(.headline).foregroundColor(.paper)
                        Spacer()
                        if let s = status(p) { Text(s).font(.subheadline.weight(.semibold)).foregroundColor(.dim) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

struct LobbyView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let g = model.game {
            VStack(spacing: 16) {
                ScrollView {
                    VStack(spacing: 16) {
                        ModeBanner(game: g)
                        PlayerList(model: model, title: "In the lobby") { $0.id == g.hostID ? "Host" : nil }
                        if model.needsSync {
                            Button("Send to chat again") { model.send(.joined) }.buttonStyle(QuietButton())
                        }
                    }
                }
                if g.hostID == model.playerID {
                    Text(g.players.count < 2 ? "Friends join by tapping the bubble in the chat." : "Start when everyone's here.")
                        .font(.subheadline).foregroundColor(.dim)
                    Button("Start match") { model.startLive() }
                        .buttonStyle(GoButton())
                        .disabled(g.players.count < 2)
                } else {
                    Text("Waiting for \(g.players[g.hostID]?.name ?? "the host") to start. Keep this open.")
                        .font(.subheadline).foregroundColor(.dim)
                        .padding(.bottom, 8)
                }
            }
            .padding(20)
            .onAppear { model.prefetch(0) }
        }
    }
}

struct CountdownView: View {
    let until: Double
    var body: some View {
        VStack(spacing: 8) {
            Text("Dropping in").font(.title2.weight(.heavy)).foregroundColor(.lilac)
            Ticking { now in
                Text("\(max(1, Int((until - now).rounded(.up))))")
                    .font(.system(size: 120, weight: .black)).monospacedDigit().foregroundColor(.paper)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Deadline play

/// Holds a timed round until the player is ready, so opening a bubble never costs them time.
struct ReadyView: View {
    @ObservedObject var model: GameModel
    let round: Int

    var body: some View {
        if let g = model.game {
            VStack(spacing: 14) {
                Spacer()
                Text("Round \(round + 1) of \(g.rounds)").font(.largeTitle.weight(.black)).foregroundColor(.paper)
                Text("You get \(Format.duration(g.roundSeconds)) once the street appears. The clock keeps going if you leave.")
                    .font(.headline).foregroundColor(.lilac).multilineTextAlignment(.center)
                Spacer()
                Button("Start round") { model.startRound() }.buttonStyle(GoButton())
                Button("Later") { model.goHome() }.buttonStyle(QuietButton())
            }
            .padding(20)
            .onAppear { model.prefetch(round) }
        }
    }
}

struct WaitingView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        if let g = model.game {
            VStack(spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("You're done").font(.largeTitle.weight(.heavy)).foregroundColor(.paper)
                            Ticking { now in
                                Text("Scores open when everyone has played. \(Format.remaining((g.deadline ?? now) - now)).")
                                    .font(.subheadline).foregroundColor(.dim)
                            }
                        }
                        Panel {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Your score").font(.subheadline.weight(.bold)).foregroundColor(.dim)
                                Text(Format.number(model.total(before: g.rounds)))
                                    .font(.system(size: 44, weight: .black)).foregroundColor(.go)
                            }
                        }
                        PlayerList(model: model, title: "Players") { g.hasFinished($0.id) ? "Finished" : "Playing" }
                        Text("Someone missing? Tap their bubble in the chat to add their score.")
                            .font(.footnote).foregroundColor(.dim)
                    }
                }
                if model.needsSync {
                    Button("Send my score") { model.send(.finished) }.buttonStyle(GoButton())
                }
            }
            .padding(20)
        }
    }
}
