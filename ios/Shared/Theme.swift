import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    /// Light and dark are two separate looks. Every color in the app comes from this list, so neither shows up inside the other.
    init(_ light: UInt32, _ dark: UInt32) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { NSColor(Color(hex: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)) })
        #else
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
        #endif
    }

    static let page = Color(0xF8FAF8, 0x131916)
    static let card = Color(0xE7F0EA, 0x1F2A24)
    static let well = Color(0xD6E3DB, 0x2E3C34)  // fields and quiet buttons, on a page or a card
    static let leaf = Color(0x27704D, 0x82C6A1)
    static let onLeaf = Color(0xF8FAF8, 0x14251C)
    static let band = Color(0x27704D, 0x345042)  // the top of a goal card, softer in the dark
    static let onBand = Color(0xF8FAF8, 0xE3ECE6)
    static let pale = Color(0xBCD4C6, 0x3A5044)
    static let wood = Color(0x97BCA7, 0x4D6F5C)
    static let petal = Color(0x9AD6B5, 0xD5EBDD)
    static let sky = Color(0xD5EADD, 0x24352C)  // the scene on Today
    static let sun = Color(0x9AD6B5, 0x9CC4AD)
    static let hill = Color(0xB3D6C1, 0x345042)
    static let ink = Color(0x1F2D25, 0xE3ECE6)
    static let muted = Color(0x4C5C53, 0xA3B4AA)
    static let line = Color(0xD8E2DB, 0x2D3A33)
}

/// Every square-edged shape takes its corners from here, so blocks line up. Pills, avatars and leaves stay round.
enum Corner {
    static let control: CGFloat = 8  // buttons, choices and fields
    static let block: CGFloat = 10  // cards, rows and the scene
    static let sheet: CGFloat = 16  // pop-ups
}

extension Font {
    static func title(_ size: CGFloat) -> Font { .custom("Gabarito-SemiBold", size: size, relativeTo: .title) }
    static func body(_ size: CGFloat) -> Font { .custom("Figtree-Regular", size: size, relativeTo: .body) }
    static func strong(_ size: CGFloat) -> Font { .custom("Figtree-SemiBold", size: size, relativeTo: .body) }
}

struct MainButton: ButtonStyle {
    var height: CGFloat = 50
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong(15))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(enabled ? Color.leaf : .well, in: .rect(cornerRadius: Corner.control))
            .foregroundStyle(enabled ? Color.onLeaf : .muted)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A quiet choice that fills in when picked.
struct ChoiceButton: ButtonStyle {
    var picked = false
    var soft = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(picked ? .strong(14) : .body(14))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(picked ? (soft ? Color.pale : .leaf) : .well, in: .rect(cornerRadius: Corner.control))
            .foregroundStyle(picked && !soft ? Color.onLeaf : .ink)
            .contentShape(.rect)
    }
}

struct TextLink: ButtonStyle {
    var color = Color.leaf

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.strong(13)).foregroundStyle(color)
            .frame(minHeight: 44).contentShape(.rect).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Field: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    var limit = 80
    var lines = 1
    var grows = false  // from one line; more than one always grows

    private var left: Int { limit - text.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).accessibilityHidden(true)
                Spacer(minLength: 8)
                if left <= min(40, limit / 4) { Text("\(max(left, 0)) left").monospacedDigit().accessibilityLabel("\(max(left, 0)) letters left") }
            }
            .font(.body(13)).foregroundStyle(Color.muted)
            TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Color.muted), axis: lines > 1 || grows ? .vertical : .horizontal)
                .lineLimit(lines...(lines > 1 || grows ? 12 : 1))
                .textFieldStyle(.plain)
                .font(.body(15))
                .foregroundStyle(Color.ink)
                .accessibilityLabel(label)
                .padding(14)
                .background(Color.well, in: .rect(cornerRadius: Corner.control))
                .onChange(of: text) { _, new in if new.count > limit { text = String(new.prefix(limit)) } }
        }
    }
}

struct Avatar: View {
    let name: String
    let index: Int
    var size: CGFloat = 40

    private static let looks: [(Color, Color)] = [
        (.leaf, .onLeaf), (.pale, .ink), (.wood, .ink), (.well, .ink),
    ]

    var body: some View {
        let look = Self.looks[abs(index) % Self.looks.count]
        Text(name.prefix(1).uppercased())
            .font(.custom("Figtree-Regular", fixedSize: size * 0.4))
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
