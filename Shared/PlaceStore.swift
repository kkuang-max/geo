import UIKit

/// The bundled 360° photos. They ship once, inside the Messages extension; the containing app reads them from there.
enum PlaceStore {
    static let bundle: Bundle = {
        guard let plugIns = Bundle.main.builtInPlugInsURL,
              let ext = Bundle(url: plugIns.appendingPathComponent("GeodropMessages.appex")) else { return .main }
        return ext
    }()

    static let all: [Place] = {
        guard let url = bundle.url(forResource: "Places", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Place].self, from: data)) ?? []
    }()

    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    static func place(_ id: Int) -> Place? { byID[id] }

    /// Loads and decodes off the main thread, so a round never opens with a stutter.
    static func image(_ id: Int) async -> UIImage? {
        guard let file = byID[id]?.file else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let url = bundle.url(forResource: file, withExtension: "jpg", subdirectory: "Panoramas"),
                  let image = UIImage(contentsOfFile: url.path) else { return nil }
            return image.preparingForDisplay() ?? image
        }.value
    }
}
