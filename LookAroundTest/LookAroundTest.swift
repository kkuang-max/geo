import MapKit
import SwiftUI

// A throwaway test: can the place name in Apple's street view be covered up?

struct Spot: Identifiable {
    let id: Int
    let name: String
    let lat: Double, lng: Double
}

let spots = [
    Spot(id: 1, name: "City street", lat: 37.7936, lng: -122.3965),
    Spot(id: 2, name: "Old town", lat: 53.3454, lng: -6.2643),
    Spot(id: 3, name: "Big crossing", lat: 35.6595, lng: 139.7005),
    Spot(id: 4, name: "Seaside", lat: -33.8908, lng: 151.2743),
    Spot(id: 5, name: "Small town", lat: 44.4759, lng: -73.2121),
]

@main
struct LookAroundTestApp: App {
    var body: some Scene { WindowGroup { TestList().preferredColorScheme(.dark) } }
}

struct TestList: View {
    @State private var status = "Pick a place."
    private let tester = Tester.shared

    var body: some View {
        NavigationStack {
            List {
                Section { Text(status).font(.headline) }
                ForEach(spots) { spot in
                    Section("\(spot.id). \(spot.name)") {
                        Button("Way A: preview first") { open(spot, direct: false) }
                        Button("Way B: straight in") { open(spot, direct: true) }
                    }
                }
            }
            .navigationTitle("Street view test")
        }
        .tint(Color(red: 0.39, green: 0.78, blue: 0.54))
        .onAppear {
            // For automated screenshots: -way A or -way B, and -cover NO to see what is underneath.
            guard let way = UserDefaults.standard.string(forKey: "way") else { return }
            open(spots[0], direct: way == "B")
        }
    }

    private func open(_ spot: Spot, direct: Bool) {
        status = "Loading \(spot.name)…"
        Task { @MainActor in
            do {
                let request = MKLookAroundSceneRequest(coordinate: .init(latitude: spot.lat, longitude: spot.lng))
                if let scene = try await request.scene {
                    status = "Pick a place."
                    tester.show(scene, direct: direct)
                } else {
                    status = "Apple has no street view for \(spot.name)."
                }
            } catch {
                status = "Couldn't load \(spot.name): \(error.localizedDescription)"
            }
        }
    }
}

@MainActor
final class Tester: NSObject {
    static let shared = Tester()

    func show(_ scene: MKLookAroundScene, direct: Bool) {
        let street = StreetViewController(scene: scene)
        street.isNavigationEnabled = true
        street.showsRoadLabels = false
        street.pointOfInterestFilter = .excludingAll
        street.badgePosition = .topTrailing
        let screen: UIViewController = direct ? street : PreviewScreen(street)
        street.coversItself = direct
        screen.modalPresentationStyle = .fullScreen
        Self.top?.present(screen, animated: true)
    }

    static var top: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var c = scenes.flatMap(\.windows).first { $0.isKeyWindow }?.rootViewController
        while let next = c?.presentedViewController, !next.isBeingDismissed { c = next }
        return c
    }
}

/// Way B: Apple's controller shown full screen by us, with our cover kept on top.
final class StreetViewController: MKLookAroundViewController {
    var coversItself = false
    private var cover: CoverView?

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard coversItself else { return }
        if let cover = cover { view.bringSubviewToFront(cover) } else {
            cover = CoverView.add(to: view) { [weak self] in self?.dismiss(animated: true) }
        }
    }
}

/// Way A: Apple's small preview, which opens its own full-screen view when tapped. The cover goes on that.
final class PreviewScreen: UIViewController, MKLookAroundViewControllerDelegate {
    private let street: StreetViewController

    init(_ street: StreetViewController) {
        self.street = street
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        street.delegate = self
        addChild(street)
        street.view.frame = view.bounds
        street.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(street.view)
        street.didMove(toParent: self)
        CoverView.add(to: view, title: "Tap the picture to step inside") { [weak self] in self?.dismiss(animated: true) }
    }

    func lookAroundViewControllerDidPresentFullScreen(_ viewController: MKLookAroundViewController) {
        guard let top = Tester.top, top !== self else { return }
        CoverView.add(to: top.view) { [weak self] in
            self?.dismiss(animated: true) { self?.dismiss(animated: true) }
        }
    }
}

/// Our bars over the places where Apple may show a name.
final class CoverView: UIView {
    private let bars = [UIView(), UIView()]
    private let label = UILabel()

    @discardableResult
    static func add(to parent: UIView, title: String = "Can you see the place name anywhere?", close: @escaping () -> Void) -> CoverView {
        let v = CoverView(frame: parent.bounds)
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.build(title: title, close: close)
        parent.addSubview(v)
        return v
    }

    private func build(title: String, close: @escaping () -> Void) {
        let navy = UIColor(red: 0.09, green: 0.08, blue: 0.16, alpha: 1)
        for bar in bars {
            bar.backgroundColor = navy
            bar.translatesAutoresizingMaskIntoConstraints = false
            addSubview(bar)
            bar.leadingAnchor.constraint(equalTo: leadingAnchor).isActive = true
            bar.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
        }
        bars[0].topAnchor.constraint(equalTo: topAnchor).isActive = true
        bars[0].bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 56).isActive = true
        bars[1].bottomAnchor.constraint(equalTo: bottomAnchor).isActive = true
        bars[1].topAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -150).isActive = true

        label.text = title
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .headline)

        let toggle = button("Hide bars", .init(red: 0.43, green: 0.29, blue: 0.91, alpha: 1)) { [weak self] b in
            guard let self = self else { return }
            let hide = !self.bars[0].isHidden
            self.bars.forEach { $0.isHidden = hide }
            self.label.isHidden = hide
            b.configuration?.title = hide ? "Show bars" : "Hide bars"
        }
        let done = button("Close", .init(red: 0.39, green: 0.78, blue: 0.54, alpha: 1)) { _ in close() }
        done.configuration?.baseForegroundColor = navy
        let row = UIStackView(arrangedSubviews: [toggle, done])
        row.spacing = 12
        row.distribution = .fillEqually
        let stack = UIStackView(arrangedSubviews: [label, row])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
        if UserDefaults.standard.string(forKey: "cover") == "NO" { toggle.sendActions(for: .primaryActionTriggered) }
    }

    private func button(_ title: String, _ color: UIColor, _ action: @escaping (UIButton) -> Void) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = color
        c.cornerStyle = .large
        c.buttonSize = .large
        let b = UIButton(configuration: c)
        b.addAction(UIAction { [unowned b] _ in action(b) }, for: .primaryActionTriggered)
        return b
    }

    // Let drags and taps through to the street view everywhere except our own controls and bars.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit is UIButton || bars.contains { $0 === hit } ? hit : nil
    }
}
