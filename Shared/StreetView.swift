import Combine
import MapKit
import SwiftUI

/// What the street view and the bars around it share during a round.
@MainActor
final class RoundUI: ObservableObject {
    @Published var mapOpen = false
    var backToStart: (() -> Void)?

    static let topBar: CGFloat = 56
    static func bottomBar(open: Bool, height: CGFloat) -> CGFloat { open ? min(height * 0.62, 560) : 160 }
}

/// Apple Look Around, full screen, with our bars on top.
///
/// Apple only lets you look and walk around when its controller fills the screen, and it always writes the place name
/// there, along the bottom. There's no setting to hide it, so the game's solid top and bottom bars sit over it.
struct StreetView<Top: View, Bottom: View>: UIViewControllerRepresentable {
    let scene: MKLookAroundScene
    let ui: RoundUI
    /// Fires when the round is over.
    let ended: AnyPublisher<Void, Never>
    @ViewBuilder var top: Top
    @ViewBuilder var bottom: Bottom

    func makeUIViewController(context: Context) -> StreetAnchor {
        let street = StreetViewController(scene: scene, ui: ui, top: AnyView(top), bottom: AnyView(bottom))
        return StreetAnchor(street, ended: ended)
    }

    func updateUIViewController(_ anchor: StreetAnchor, context: Context) {}

    static func dismantleUIViewController(_ anchor: StreetAnchor, coordinator: ()) { anchor.close() }
}

/// Sits invisibly in the round screen and presents the street view over it for as long as the round lasts.
final class StreetAnchor: UIViewController {
    let street: StreetViewController
    private var closed = false
    private var watching: AnyCancellable?

    init(_ street: StreetViewController, ended: AnyPublisher<Void, Never>) {
        self.street = street
        super.init(nibName: nil, bundle: nil)
        // SwiftUI may pause this screen while it's fully covered, so don't rely on it to say the round is over.
        watching = ended.receive(on: DispatchQueue.main).sink { [weak self] in self?.close() }
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        open(tries: 10)
    }

    private func open(tries: Int) {
        guard !closed, street.presentingViewController == nil, view.window != nil else { return }
        // Something else, like a sheet or the last round, may still be on its way out.
        if (view.window?.rootViewController?.presentedViewController ?? presentedViewController) != nil {
            guard tries > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.open(tries: tries - 1) }
            return
        }
        street.modalPresentationStyle = .fullScreen
        present(street, animated: false)
    }

    func close() {
        guard !closed else { return }
        closed = true
        street.presentingViewController?.dismiss(animated: false)
    }
}

final class StreetViewController: MKLookAroundViewController, MKLookAroundViewControllerDelegate {
    private let start: MKLookAroundScene
    private let ui: RoundUI
    private let topBar: UIHostingController<AnyView>
    private let bottomBar: UIHostingController<AnyView>
    private var bottomHeight: NSLayoutConstraint?
    private weak var barsOwner: UIViewController?
    private var watching: AnyCancellable?

    init(scene: MKLookAroundScene, ui: RoundUI, top: AnyView, bottom: AnyView) {
        start = scene
        self.ui = ui
        topBar = UIHostingController(rootView: top)
        bottomBar = UIHostingController(rootView: bottom)
        super.init(nibName: nil, bundle: nil)
        self.scene = scene
        delegate = self
        isNavigationEnabled = true
        showsRoadLabels = false
        pointOfInterestFilter = .excludingAll
        badgePosition = .topTrailing
        overrideUserInterfaceStyle = .dark
        watching = ui.$mapOpen.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.resizeMap() }
        ui.backToStart = { [weak self] in self?.scene = self?.start }
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        putBars(on: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Apple adds its own views late. Ours have to stay on top or the name shows.
        if barsOwner === self, view.subviews.last !== bottomBar.view {
            view.bringSubviewToFront(topBar.view)
            view.bringSubviewToFront(bottomBar.view)
        }
        if let owner = barsOwner { bottomHeight?.constant = height(in: owner.view) }
    }

    private func resizeMap() {
        guard let owner = barsOwner, let bottomHeight = bottomHeight, bottomHeight.constant != height(in: owner.view) else { return }
        bottomHeight.constant = height(in: owner.view)
        guard !UIAccessibility.isReduceMotionEnabled, owner.view.window != nil else { return }
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0) {
            owner.view.layoutIfNeeded()
        }
    }

    private func height(in view: UIView) -> CGFloat {
        RoundUI.bottomBar(open: ui.mapOpen, height: view.bounds.height) + view.safeAreaInsets.bottom
    }

    private func putBars(on owner: UIViewController) {
        barsOwner = owner
        for bar in [topBar, bottomBar] {
            bar.willMove(toParent: nil)
            bar.view.removeFromSuperview()
            bar.removeFromParent()
            owner.addChild(bar)
            bar.view.backgroundColor = UIColor(Color.navy)
            bar.view.translatesAutoresizingMaskIntoConstraints = false
            owner.view.addSubview(bar.view)
            bar.didMove(toParent: owner)
            bar.view.leadingAnchor.constraint(equalTo: owner.view.leadingAnchor).isActive = true
            bar.view.trailingAnchor.constraint(equalTo: owner.view.trailingAnchor).isActive = true
        }
        let height = bottomBar.view.heightAnchor.constraint(equalToConstant: height(in: owner.view))
        bottomHeight = height
        NSLayoutConstraint.activate([
            topBar.view.topAnchor.constraint(equalTo: owner.view.topAnchor),
            topBar.view.bottomAnchor.constraint(equalTo: owner.view.safeAreaLayoutGuide.topAnchor, constant: RoundUI.topBar),
            bottomBar.view.bottomAnchor.constraint(equalTo: owner.view.bottomAnchor),
            height,
        ])
    }

    // If Apple opens its own full-screen view on top of this one, the bars go with it.
    func lookAroundViewControllerDidPresentFullScreen(_ viewController: MKLookAroundViewController) {
        if let theirs = presentedViewController { putBars(on: theirs) }
    }

    func lookAroundViewControllerDidDismissFullScreen(_ viewController: MKLookAroundViewController) {
        if barsOwner !== self { putBars(on: self) }
    }
}
