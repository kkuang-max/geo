import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let navy = Color(hex: 0x17152A)
    static let panel = Color(hex: 0x26223F)
    static let raised = Color(hex: 0x38325A)
    static let violet = Color(hex: 0x6D4AE8)
    static let lilac = Color(hex: 0xB9A8FF)
    static let go = Color(hex: 0x63C78A)
    static let paper = Color(hex: 0xF5F4F1)
    static let dim = Color(hex: 0xABA6C4)
}

/// One colour per player, by join order. The first is the violet accent.
enum PlayerColor {
    static let all: [UInt32] = [0x6D4AE8, 0xE8784A, 0x2E9BD6, 0xD94A8C, 0xD1A11F, 0x2FA58A, 0xA35BD6, 0xC74A4A]
    static func hex(_ id: String, in game: Game?) -> UInt32 {
        let order = (game?.players.values.map { $0 } ?? []).sorted { ($0.joinedAt, $0.id) < ($1.joinedAt, $1.id) }
        return all[(order.firstIndex { $0.id == id } ?? 0) % all.count]
    }
}

/// The one main action on a screen.
struct GoButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .foregroundColor(enabled ? .navy : .dim)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(enabled ? Color.go : Color.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundColor(.paper)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct Chips<Value: Hashable>: View {
    let title: String
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.bold)).foregroundColor(.dim)
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { value, label in
                    Button { selection = value } label: {
                        Text(label)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.paper)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selection == value ? Color.violet : Color.raised,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }
        }
    }
}

struct Avatar: View {
    let name: String
    let hex: UInt32
    var size: CGFloat = 34
    var body: some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: size * 0.45, weight: .heavy))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(Color(hex: hex), in: Circle())
            .accessibilityHidden(true)
    }
}

enum Format {
    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) seconds" }
        return seconds == 60 ? "1 minute" : "\(seconds / 60) minutes"
    }

    static func distance(_ km: Double) -> String {
        let useMiles = Locale.current.measurementSystem == .us
        let value = useMiles ? km * 0.621371 : km
        let unit = useMiles ? "mi" : "km"
        if value < 1 { return "Under 1 \(unit)" }
        return "\(number(Int(value.rounded()))) \(unit)"
    }

    static func number(_ n: Int) -> String { n.formatted(.number) }

    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func remaining(_ seconds: Double) -> String {
        let minutes = max(0, Int(seconds / 60))
        if minutes >= 48 * 60 { return "\(minutes / 1440) days left" }
        if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m left" }
        return minutes < 1 ? "Under a minute left" : "\(minutes) min left"
    }
}
