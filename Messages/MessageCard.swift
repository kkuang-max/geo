import SwiftUI
import UIKit

/// The words and picture on a chat bubble. Never gives away a score before it should be seen.
@MainActor
struct MessageCard {
    let game: Game
    let kind: MessageKind
    let name: String
    let standings: [Game.Standing]

    var caption: String {
        switch kind {
        case .invite: return game.mode == .live ? "Live Together" : "Play by Deadline"
        case .joined: return "\(name) joined"
        case .started: return "Match started"
        case .guess(let round): return "Round \(round + 1) of \(game.rounds)"
        case .finished: return "\(name) finished"
        case .results:
            let winners = standings.filter { $0.rank == 1 && $0.total > 0 }
            if winners.isEmpty { return "Final scores" }
            return winners.count == 1 ? "\(winners[0].name) wins" : "It's a tie"
        }
    }

    var subcaption: String {
        switch kind {
        case .invite where game.mode == .live: return "\(game.rounds) rounds. Tap to join."
        case .invite: return "\(game.rounds) rounds, \(Format.duration(game.roundSeconds)) each. Play by \(deadlineText)."
        case .joined: return "\(game.players.count) in the lobby. Tap to join."
        case .started, .guess: return "Tap to jump in."
        case .finished: return "Your turn. Play by \(deadlineText)."
        case .results: return "Tap for all scores or a rematch."
        }
    }

    /// Left in the chat when a later live update replaces this bubble. Guesses leave nothing behind.
    var summary: String? {
        switch kind {
        case .guess: return nil
        case .invite: return "\(name) started a match"
        default: return caption
        }
    }

    private var deadlineText: String {
        Date(timeIntervalSince1970: game.deadline ?? 0).formatted(.dateTime.weekday().hour().minute())
    }

    func image() -> UIImage? {
        let renderer = ImageRenderer(content: art.frame(width: 300, height: 190).environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage
    }

    @ViewBuilder private var art: some View {
        if kind == .results {
            VStack(alignment: .leading, spacing: 9) {
                Text("Final scores").font(.system(size: 15, weight: .heavy)).foregroundColor(.lilac)
                ForEach(standings.prefix(4)) { s in
                    HStack(spacing: 9) {
                        Text("\(s.rank)").font(.system(size: 16, weight: .black)).foregroundColor(s.rank == 1 ? .go : .dim).frame(width: 18)
                        Avatar(name: s.name, hex: PlayerColor.hex(s.id, in: game), size: 24)
                        Text(s.name).font(.system(size: 16, weight: .bold)).foregroundColor(.paper)
                        Spacer()
                        Text(Format.number(s.total)).font(.system(size: 16, weight: .heavy)).foregroundColor(.paper)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.navy)
        } else {
            ZStack {
                TileArt(art: game.mode == .live ? .live : .deadline)
                Text("Where am I?").font(.system(size: 34, weight: .black)).foregroundColor(.white)
            }
        }
    }
}
