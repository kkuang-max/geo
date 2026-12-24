import SwiftUI

@main
struct GeodropApp: App {
    @StateObject private var model = GameModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if model.game == nil { AppHome(model: model) } else { RootView(model: model) }
            }
            .preferredColorScheme(.dark)
            #if DEBUG
            .onAppear { Demo.apply(to: model) }
            #endif
        }
    }
}

struct AppHome: View {
    @ObservedObject var model: GameModel
    @State private var showingCredits = false

    var body: some View {
        ZStack {
            Color.navy.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 20) {
                ZStack(alignment: .bottomLeading) {
                    TileArt(art: .live)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Geodrop").font(.system(size: 44, weight: .black)).foregroundColor(.white)
                        Text("Look around. Drop a pin. Beat your friends.")
                            .font(.headline).foregroundColor(.white.opacity(0.9))
                    }
                    .padding(22)
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                Panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Play in Messages").font(.headline.weight(.heavy)).foregroundColor(.paper)
                        Text("Open a chat, tap the plus button and choose Geodrop. Friends need the app on their iPhone too.")
                            .font(.subheadline).foregroundColor(.dim)
                    }
                }
                Button("Play solo") { model.create(mode: .solo, rounds: 5, seconds: 60, hours: 1) }.buttonStyle(GoButton())
                Button("Photo credits") { showingCredits = true }.buttonStyle(QuietButton())
            }
            .padding(20)
        }
        .sheet(isPresented: $showingCredits) { CreditsView() }
    }
}

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(PlaceStore.all.sorted { ($0.country, $0.name) < ($1.country, $1.name) }) { p in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(p.name), \(p.country)").font(.subheadline.weight(.bold))
                    Text("\(p.author), \(p.license). Resized.").font(.caption).foregroundColor(.secondary)
                    if let url = URL(string: p.source) { Link("View original", destination: url).font(.caption) }
                }
            }
            .navigationTitle("Photo credits")
            .toolbar { Button("Done") { dismiss() } }
        }
        .tint(.go)
    }
}

#if DEBUG
/// Opens a prepared screen, for checking layouts: launch with `-demo play`, `reveal`, `final` and so on.
@MainActor
enum Demo {
    static func apply(to model: GameModel) {
        guard let screen = UserDefaults.standard.string(forKey: "demo"), PlaceStore.all.count >= 3 else { return }
        let now = GameModel.now
        let places = Array(PlaceStore.all.prefix(3))
        var g = Game(id: "demo", mode: .live, places: places.map(\.id), roundSeconds: 60, hostID: "me")
        for (i, p) in [("me", "Kat"), ("b", "Jo"), ("c", "Sam")].enumerated() { g.join(id: p.0, name: p.1, at: now - 500 + Double(i)) }
        func guess(_ round: Int, at: Double) {
            for (i, id) in ["me", "b", "c"].enumerated() {
                let a = places[round].coordinate
                let c = Coordinate(lat: max(-80, a.lat - Double(i * 9 + 2)), lng: max(-179, a.lng - Double(i * 14 + 3)))
                g.submit(Guess(coordinate: GameCodec.rounded(c), at: at), round: round, playerID: id)
            }
        }
        switch screen {
        case "lobby": model.preview(g)
        case "play":
            g.startAt = now
            model.preview(g, pin: Coordinate(lat: 41, lng: 12))
        case "reveal":
            g.startAt = now - 5
            guess(0, at: now + 1)
            model.preview(g)
        case "final":
            g.startAt = now - 400
            guess(0, at: now - 390); guess(1, at: now - 370); guess(2, at: now - 350)
            model.preview(g)
        case "waiting":
            g.mode = .deadline; g.deadline = now + 7300; g.expected = 3
            guess(0, at: now); guess(1, at: now); guess(2, at: now)
            g.players["c"]?.guesses = [:]
            model.preview(g)
        case "join":
            g.mode = .deadline; g.deadline = now + 7300; g.expected = 3
            g.players["me"] = nil
            model.preview(g)
        default: break
        }
    }
}
#endif
