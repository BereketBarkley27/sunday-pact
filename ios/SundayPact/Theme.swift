import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    static let deep = Color(hex: 0x0A4A31)
    static let leaf = Color(hex: 0x0B6B43)
    static let fresh = Color(hex: 0x8CF0BC)
    static let branch = Color(hex: 0x2F8A60)
    static let mist = Color(hex: 0xE8F4ED)
    static let pale = Color(hex: 0xC4E3D2)
    static let ink = Color(hex: 0x0F1A14)
    static let muted = Color(hex: 0x56675D)
    static let line = Color(hex: 0xE2E9E4)
    static let edge = Color(hex: 0xC3D0C8)
}

extension Font {
    static func title(_ size: CGFloat) -> Font { .custom("Gabarito-SemiBold", size: size, relativeTo: .title) }
    static func body(_ size: CGFloat) -> Font { .custom("Figtree-Regular", size: size, relativeTo: .body) }
    static func strong(_ size: CGFloat) -> Font { .custom("Figtree-SemiBold", size: size, relativeTo: .body) }
}

struct MainButton: ButtonStyle {
    var onDark = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong(17))
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(onDark ? Color.white : Color.leaf, in: .rect(cornerRadius: 14))
            .foregroundStyle(onDark ? Color.deep : Color.white)
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// An outlined choice that fills in when picked.
struct ChoiceButton: ButtonStyle {
    var picked = false
    var soft = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong(15))
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(picked ? (soft ? Color(hex: 0xDDF0E5) : .leaf) : .white, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(picked ? Color.leaf : .edge) }
            .foregroundStyle(picked && !soft ? Color.white : .ink)
            .contentShape(.rect)
    }
}

struct TextLink: ButtonStyle {
    var color = Color.leaf

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.strong(14)).foregroundStyle(color)
            .frame(minHeight: 44).contentShape(.rect).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Field: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    var limit = 80
    var lines = 1
    var onDark = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.strong(14)).foregroundStyle(onDark ? Color.pale : .muted).accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Color(hex: 0x6C7D73)), axis: lines > 1 ? .vertical : .horizontal)
                .lineLimit(lines, reservesSpace: lines > 1)
                .font(.body(16))
                .foregroundStyle(Color.ink)
                .accessibilityLabel(label)
                .padding(14)
                .background(.white, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.edge) }
                .onChange(of: text) { _, new in if new.count > limit { text = String(new.prefix(limit)) } }
        }
    }
}

struct Avatar: View {
    let name: String
    let index: Int
    var size: CGFloat = 40

    private static let looks: [(Color, Color)] = [
        (.leaf, .white), (Color(hex: 0xCDEBDA), .deep), (Color(hex: 0x2F7F5B), .white), (.fresh, .deep), (Color(hex: 0xE3EFE8), .deep),
    ]

    var body: some View {
        let look = Self.looks[abs(index) % Self.looks.count]
        Text(name.prefix(1).uppercased())
            .font(.custom("Figtree-SemiBold", fixedSize: size * 0.4))
            .frame(width: size, height: size)
            .background(look.0, in: .circle)
            .foregroundStyle(look.1)
            .accessibilityHidden(true)
    }
}

/// The app's leaf: a circle with one sharp corner.
struct LeafShape: InsettableShape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), round = min(r.width, r.height) / 2
        return UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: round, bottomTrailingRadius: round,
                                      topTrailingRadius: round * 0.3).path(in: r)
    }

    func inset(by amount: CGFloat) -> LeafShape { LeafShape(inset: inset + amount) }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
