import SwiftUI

struct RootView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        ZStack {
            Color.navy.ignoresSafeArea()
            switch model.stage {
            case .home: HomeView(model: model)
            case .join: JoinView(model: model)
            case .tooLate:
                NoticeView(icon: "clock.badge.xmark", title: "This match has ended",
                           text: "Nobody's score reached your phone. If a friend posted one, tap their bubble.",
                           button: "Start a new match", action: model.goHome)
            case .needsUpdate:
                NoticeView(icon: "arrow.down.app", title: "Update Geodrop to play",
                           text: "This match uses places your copy doesn't have yet. Install the latest version from Xcode, then tap the bubble again.",
                           button: "Close match", action: model.goHome)
            case .lobby: LobbyView(model: model)
            case .countdown(let until): CountdownView(until: until)
            case .ready(let round): ReadyView(model: model, round: round)
            case .playing(let round, let until): PlayView(model: model, round: round, until: until).id(round)
            case .reveal(let round, let until): RevealView(model: model, round: round, until: until).id(round)
            case .waiting: WaitingView(model: model)
            case .final: FinalView(model: model)
            }
        }
        .preferredColorScheme(.dark)
        .tint(.go)
    }
}

struct NoticeView: View {
    let icon: String, title: String, text: String, button: String
    let action: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 44, weight: .bold)).foregroundColor(.lilac)
            Text(title).font(.title2.weight(.heavy))
            Text(text).font(.subheadline).foregroundColor(.dim).multilineTextAlignment(.center)
            Button(button, action: action).buttonStyle(GoButton()).padding(.top, 8)
        }
        .foregroundColor(.paper)
        .padding(24)
    }
}

/// Redraws its content twice a second, for clocks.
struct Ticking<Content: View>: View {
    @ViewBuilder var content: (Double) -> Content
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { content($0.date.timeIntervalSince1970) }
    }
}
