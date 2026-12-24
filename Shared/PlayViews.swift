import SwiftUI

// MARK: Playing a round

struct PlayView: View {
    @ObservedObject var model: GameModel
    let round: Int
    let until: Double?
    @State private var image: UIImage?
    @State private var failed = false
    @State private var mapOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var locked: Bool { model.me?.guesses[round] != nil }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                scene.ignoresSafeArea()
                VStack {
                    header
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.top, 8)
                map(in: geo.size)
            }
        }
        .task {
            guard let id = model.game?.places[round] else { return }
            image = await PlaceStore.image(id)
            failed = image == nil
        }
    }

    @ViewBuilder private var scene: some View {
        if let image = image {
            PanoramaView(image: image).transition(.opacity)
        } else if failed {
            Text("This photo couldn't be loaded. Drop a pin anyway, or wait for the next round.")
                .font(.headline).foregroundColor(.dim).multilineTextAlignment(.center)
                .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView().tint(.paper).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let g = model.game {
                pill("Round", "\(round + 1)/\(g.rounds)")
                pill("Score", Format.number(model.total(before: round)))
                Spacer()
                if let until = until {
                    Ticking { now in
                        let left = until - now
                        Text(Format.clock(left))
                            .font(.title3.weight(.black)).monospacedDigit()
                            .foregroundColor(.white)
                            .padding(.horizontal, 14).frame(height: 44)
                            .background(left <= 10 ? Color(hex: 0xC23B4E) : Color.violet, in: Capsule())
                            .accessibilityLabel("\(Int(max(0, left))) seconds left")
                    }
                } else if let deadline = g.deadline {
                    Ticking { now in pill("Deadline", Format.remaining(deadline - now)) }
                }
            }
        }
    }

    private func pill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2.weight(.bold)).foregroundColor(.lilac)
            Text(value).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundColor(.paper)
        }
        .padding(.horizontal, 14).frame(height: 44)
        .background(Color.navy.opacity(0.88), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    // The map is one view that grows, so its position and pin survive opening and closing.
    private func map(in size: CGSize) -> some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                GuessMap(pin: $model.pin, color: PlayerColor.hex(model.playerID, in: model.game), isLocked: locked)
                    .allowsHitTesting(mapOpen)
                    .accessibilityHidden(!mapOpen)
                if mapOpen {
                    iconButton("arrow.down.right.and.arrow.up.left", label: "Shrink map") { toggle(false) }
                } else {
                    Button { toggle(true) } label: { Color.clear.contentShape(Rectangle()) }
                        .accessibilityLabel(model.pin == nil ? "Open map to guess" : "Open map to change your guess")
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.footnote.weight(.heavy)).foregroundColor(.white)
                        .frame(width: 32, height: 32).background(Color.navy, in: Circle()).padding(6)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.navy, lineWidth: 3))
            .frame(width: mapOpen ? nil : 150, height: mapOpen ? min(size.height * 0.52, 480) : 110)
            footer
        }
        .frame(maxWidth: mapOpen ? .infinity : 150)
        .padding(12)
    }

    @ViewBuilder private var footer: some View {
        if locked {
            VStack(spacing: 8) {
                Text(waitingText)
                    .font(.subheadline.weight(.heavy)).foregroundColor(.paper).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 52).padding(.horizontal, 8)
                    .background(Color.navy.opacity(0.9), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if model.needsSync, model.transport != nil {
                    Button("Send guess again") { model.send(.guess(round: round)) }.buttonStyle(QuietButton())
                }
            }
        } else if mapOpen {
            Button(model.pin == nil ? "Tap the map to drop a pin" : "Submit Guess") { model.submit() }
                .buttonStyle(GoButton()).disabled(model.pin == nil)
        } else {
            Button(model.pin == nil ? "Guess" : "Submit Guess") {
                if model.pin == nil { toggle(true) } else { model.submit() }
            }
            .buttonStyle(GoButton())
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

    private func toggle(_ open: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86)) { mapOpen = open }
    }

    private func iconButton(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.subheadline.weight(.heavy)).foregroundColor(.white)
                .frame(width: 44, height: 44).background(Color.navy, in: Circle())
        }
        .padding(8)
        .accessibilityLabel(label)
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
        if let g = model.game, let place = model.answer(round) {
            let mine = g.result(for: model.playerID, round: round, answer: place.coordinate)
            VStack(spacing: 0) {
                RevealMap(answer: place.coordinate, pins: pins(g, place))
                    .ignoresSafeArea(edges: .top)
                    .accessibilityLabel("Map showing \(place.name) and the guesses")
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(.title2.weight(.heavy)).foregroundColor(.paper)
                        Text(place.country).font(.subheadline.weight(.semibold)).foregroundColor(.lilac)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        if let r = mine {
                            Text("+\(Format.number(shown ? r.points : 0))")
                                .font(.system(size: 40, weight: .black)).monospacedDigit().foregroundColor(.go)
                            Spacer()
                            Text("\(Format.distance(r.distance)) away").font(.headline).foregroundColor(.paper)
                        } else {
                            Text("No guess this round").font(.title3.weight(.heavy)).foregroundColor(.dim)
                        }
                    }
                    ScoreBar(points: shown ? mine?.points ?? 0 : 0)
                    if g.mode == .live { standings(g, place) }
                    footer(g)
                    Text("Photo: \(place.author), \(place.license)")
                        .font(.caption2).foregroundColor(.dim).lineLimit(2)
                }
                .padding(20)
                .background(Color.navy)
            }
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9).delay(0.2)) { shown = true }
                if (mine?.points ?? 0) > 4000 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            }
        }
    }

    private func pins(_ g: Game, _ place: Place) -> [RevealMap.Pin] {
        model.visiblePlayers().compactMap { p in
            g.result(for: p.id, round: round, answer: place.coordinate).map {
                RevealMap.Pin(name: p.name, color: PlayerColor.hex(p.id, in: g), coordinate: $0.guess)
            }
        }
    }

    private func standings(_ g: Game, _ place: Place) -> some View {
        let rows = model.standings(through: round)
        return ScrollView {
            VStack(spacing: 10) {
                ForEach(rows) { s in
                    HStack(spacing: 10) {
                        Text("\(s.rank)").font(.subheadline.weight(.heavy)).foregroundColor(.dim).frame(width: 20)
                        Avatar(name: s.name, hex: PlayerColor.hex(s.id, in: g), size: 28)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(s.name).font(.subheadline.weight(.bold)).foregroundColor(.paper)
                            Text(g.result(for: s.id, round: round, answer: place.coordinate).map { Format.distance($0.distance) } ?? "No guess")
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
                ForEach(g.places.indices, id: \.self) { i in
                    if let place = model.answer(i) {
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
            Button("Play again") { model.create(mode: .solo, rounds: g.rounds, seconds: 60, hours: 1) }.buttonStyle(GoButton())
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
