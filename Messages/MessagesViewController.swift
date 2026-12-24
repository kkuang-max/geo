import Messages
import SwiftUI

final class MessagesViewController: MSMessagesAppViewController {
    private let model = GameModel()
    /// Live matches keep updating one bubble instead of filling the chat.
    private var sessions: [String: MSSession] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Color.navy)
        model.requestExpand = { [weak self] in
            guard let self = self, self.presentationStyle == .compact else { return }
            self.requestPresentationStyle(.expanded)
        }
        model.participantCount = { [weak self] in
            (self?.activeConversation?.remoteParticipantIdentifiers.count ?? 0) + 1
        }
        model.transport = { [weak self] game, kind, done in self?.post(game, kind, done) }

        let host = UIHostingController(rootView: RootView(model: model))
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        model.identify(as: Self.shortID(conversation.localParticipantIdentifier))
        model.isCompact = presentationStyle == .compact
        if let message = conversation.selectedMessage { open(message) }
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        open(message)
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        super.didReceive(message, conversation: conversation)
        guard let game = message.url.flatMap(GameCodec.game) else { return }
        if game.mode == .live, let session = message.session { sessions[game.id] = session }
        model.receive(game)
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        model.isCompact = presentationStyle == .compact
    }

    /// Enough of the id to tell a chat's players apart while keeping messages short.
    private static func shortID(_ id: UUID) -> String {
        String(id.uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).lowercased()
    }

    private func open(_ message: MSMessage) {
        guard let game = message.url.flatMap(GameCodec.game) else { return }
        if game.mode == .live, let session = message.session { sessions[game.id] = session }
        model.open(game)
    }

    // MARK: Sending

    private func post(_ game: Game, _ kind: MessageKind, _ done: @escaping @MainActor (Bool) -> Void) {
        guard let conversation = activeConversation, let url = GameCodec.url(for: game),
              url.absoluteString.count <= GameCodec.maxLength else { return done(false) }
        let session: MSSession
        if game.mode == .live {
            session = sessions[game.id] ?? MSSession()
            sessions[game.id] = session
        } else {
            // Separate bubbles, so two friends finishing at once can't overwrite each other.
            session = MSSession()
        }
        let message = MSMessage(session: session)
        let card = MessageCard(game: game, kind: kind, name: model.me?.name ?? model.cleanName,
                               standings: kind == .results ? model.standings(through: game.rounds - 1) : [])
        let layout = MSMessageTemplateLayout()
        layout.image = card.image()
        layout.caption = card.caption
        layout.subcaption = card.subcaption
        message.layout = layout
        message.summaryText = card.summary
        message.url = url

        // Sends straight away after a tap. If Messages refuses, an invite or result goes in the text box to send by hand.
        conversation.send(message) { error in
            Task { @MainActor [weak self] in
                guard error != nil else { return done(true) }
                switch kind {
                case .guess: done(false)
                default:
                    conversation.insert(message) { insertError in
                        Task { @MainActor in
                            done(insertError == nil)
                            if insertError == nil { self?.requestPresentationStyle(.compact) }
                        }
                    }
                }
            }
        }
    }
}
