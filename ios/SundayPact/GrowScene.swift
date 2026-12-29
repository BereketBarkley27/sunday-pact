import SwiftUI

/// The app's plant: a leaf for each day, a flower when a promise is met, and a seed before there is anything. It stands on the bottom of its frame.
struct Plant: View {
    let days: Int  // -1 is a seed, 0 a seedling
    var flowering = false
    var sways = false
    @Environment(\.accessibilityReduceMotion) private var calm
    static let size = CGSize(width: 60, height: 140)

    var body: some View {
        let base = CGPoint(x: Self.size.width / 2, y: Self.size.height), height = days < 0 ? 4 : 30 + CGFloat(days) * 11.5
        ZStack {
            if days < 0 { LeafShape().fill(Color.leaf).frame(width: 13, height: 13).rotationEffect(.degrees(-45)).position(x: base.x, y: base.y - 6).transition(grows) }
            Capsule().fill(Color.leaf).frame(width: 4, height: height).position(x: base.x, y: base.y - height / 2)
            if days == 0 {  // a seedling, so a new week starts with something alive
                leaf(right: true, size: 20, at: CGPoint(x: base.x + 10, y: base.y - height)).transition(grows)
                leaf(right: false, size: 20, at: CGPoint(x: base.x - 10, y: base.y - height)).transition(grows)
            }
            ForEach(0..<max(days, 0), id: \.self) { i in
                let right = i.isMultiple(of: 2)
                leaf(right: right, size: 21, at: CGPoint(x: base.x + (right ? 12 : -12), y: base.y - 26 - CGFloat(i) * 12)).transition(grows)
            }
            if flowering {
                ZStack {
                    ForEach(0..<6, id: \.self) { i in
                        Circle().fill(Color.petal).frame(width: 13, height: 13).offset(y: -9).rotationEffect(.degrees(Double(i) * 60))
                    }
                    Circle().fill(Color.leaf).frame(width: 10, height: 10)
                }
                .position(x: base.x, y: base.y - height - 8).transition(grows)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .animation(calm ? nil : .spring(duration: 0.6, bounce: 0.35), value: days)
        .animation(calm ? nil : .spring(duration: 0.6, bounce: 0.45), value: flowering)
        .animation(sways ? Animation.easeInOut(duration: 3).repeatForever() : nil) {
            $0.rotationEffect(.degrees(calm ? 0 : sways ? 1.5 : -1.5), anchor: .bottom)
        }
    }

    private var grows: AnyTransition { calm ? .opacity : .scale(scale: 0.1).combined(with: .opacity) }

    private func leaf(right: Bool, size: CGFloat, at spot: CGPoint) -> some View {
        LeafShape().fill(Color.leaf).frame(width: size, height: size).scaleEffect(x: right ? 1 : -1).position(spot)
    }
}

/// The plant on its hill, at any height. Getting started and the practice week happen in front of it.
struct GrowScene: View {
    var days: Int
    var from: Int?  // what it showed a page ago, so it grows from there
    var flowering = false
    var full: CGFloat = 84  // how tall the plant gets here, so it fills the scene by the end
    var friends = 0  // smaller plants, for the people who share the tree
    var sun = GrowScene.day  // across, and up from the ground
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var awake = false
    @State private var grown = false
    static let day = CGPoint(x: 0.8, y: 0.72)
    private static let places: [CGFloat] = [66, 254, 30, 292, 102, 220, 48, 274, 84]

    /// Where the sun is at a time of day: up at six, highest at one, down at eight.
    static func sun(at time: Date) -> CGPoint {
        let now = Calendar.current.dateComponents([.hour, .minute], from: time)
        let part = (Double(now.hour ?? 0) + Double(now.minute ?? 0) / 60 - 6) / 14
        return CGPoint(x: 0.1 + 0.8 * min(max(part, 0), 1), y: (0...1).contains(part) ? 0.3 + 0.48 * sin(part * .pi) : -0.2)
    }

    var body: some View {
        GeometryReader { space in
            let u = space.size.width / 320, h = space.size.height
            let v = Device.isMac ? min(u, h / 150) : u  // a wide window spreads the hills without raising them
            ZStack {
                sunlight(min(u, h / 140)).position(x: space.size.width * sun.x, y: h * (1 - sun.y))
                    .animation(calm ? nil : .smooth(duration: 1.1), value: sun)
                Ellipse().fill(Color.hill).opacity(0.55).frame(width: 330 * u, height: 120 * v).position(x: 270 * u, y: h + 10 * v)
                Ellipse().fill(Color.hill).frame(width: 420 * u, height: 100 * v).position(x: 120 * u, y: h + 20 * v)
                ForEach(0..<min(friends, Self.places.count), id: \.self) { i in
                    let x = Self.places[i], out = grown || calm
                    standing(Plant(days: i % 2, sways: awake && !calm), tall: h * 0.4, at: CGPoint(x: x * u, y: h - (x > 200 ? 12 : 16) * v))
                        .scaleEffect(out ? 1 : 0.1, anchor: UnitPoint(x: x / 320, y: 1)).opacity(out ? 1 : 0)
                        .animation(calm ? nil : .spring(duration: 0.6, bounce: 0.35).delay(0.45 + Double(i) * 0.16), value: grown)
                }
                standing(Plant(days: grown || calm ? days : from ?? days, flowering: flowering, sways: awake && !calm), tall: h * 0.74, at: CGPoint(x: 160 * u, y: h - 20 * v))
            }
            .frame(width: space.size.width, height: h)
        }
        .background(Color.sky).clipped().accessibilityHidden(true)
        .task {
            awake = true
            try? await Task.sleep(for: .seconds(0.3))  // the page has arrived
            grown = true
        }
        .onDisappear { awake = false }
    }

    /// `tall` is the room a grown plant may take up.
    private func standing(_ plant: Plant, tall: CGFloat, at base: CGPoint) -> some View {
        plant.scaleEffect(min(tall / full, 2.6), anchor: .bottom).position(x: base.x, y: base.y - Plant.size.height / 2)
    }

    private func sunlight(_ u: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color.sun).opacity(0.35).frame(width: 66 * u, height: 66 * u)
                .animation(awake && !calm ? Animation.easeInOut(duration: 4).repeatForever() : nil) { $0.scaleEffect(awake && !calm ? 1.12 : 1) }
            Circle().fill(Color.sun).frame(width: 42 * u, height: 42 * u)
        }
    }
}

extension View {
    /// Part of the screen's height, and less of it when the words are very large.
    func scenic(_ share: CGFloat) -> some View { modifier(Scenic(share: share)) }
}

private struct Scenic: ViewModifier {
    let share: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content.containerRelativeFrame(.vertical) { height, _ in max(90, height * share * (type.isAccessibilitySize ? 0.6 : 1)) }
    }
}
