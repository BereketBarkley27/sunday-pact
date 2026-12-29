import SwiftUI

/// The app's small movements. Every screen uses these, so things move alike, and all of them hold still for people who reduce motion.
enum Motion {
    static let settle = Animation.spring(duration: 0.45, bounce: 0.22)
}

extension Animation {
    /// Back and forth for as long as it shows. On the Mac only a few times: a window can stay open all day, and there every frame costs power.
    var breathing: Animation { Device.isMac ? repeatCount(3, autoreverses: true) : repeatForever() }
}

/// A card or row that gives a little under the finger. For anything tappable that isn't a MainButton or ChoiceButton.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var calm

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !calm ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension View {
    /// Fades in and rises into place the first time it shows. Give things in a row 0, 1, 2 so they follow each other.
    func arrive(_ order: Int = 0) -> some View { modifier(Arrive(order: order)) }

    /// One small bounce each time the value changes.
    func pop(on value: some Equatable, by most: CGFloat = 1.16) -> some View { modifier(Pop(value: value, most: most)) }
}

private struct Arrive: ViewModifier {
    let order: Int
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var calm

    func body(content: Content) -> some View {
        content
            .opacity(here || calm ? 1 : 0)
            .offset(y: here || calm ? 0 : 10)
            .onAppear { withAnimation(Motion.settle.delay(Double(min(order, 8)) * 0.05)) { here = true } }
    }
}

private struct Pop<Value: Equatable>: ViewModifier {
    let value: Value
    let most: CGFloat
    @Environment(\.accessibilityReduceMotion) private var calm

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat(1), trigger: value) { [calm] view, scale in
            view.scaleEffect(calm ? 1 : scale)
        } keyframes: { _ in
            SpringKeyframe(most, duration: 0.14)
            SpringKeyframe(1, duration: 0.36, spring: .bouncy)
        }
    }
}

/// A whole number that counts up to its value when it first shows, and rolls when it changes.
struct CountUp: View {
    let value: Int
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Text("\(calm ? value : shown)").monospacedDigit().contentTransition(.numericText(value: Double(shown)))
            .onAppear { withAnimation(.snappy(duration: 0.7)) { shown = value } }
            .onChange(of: value) { _, new in withAnimation(.snappy) { shown = new } }
            .accessibilityLabel("\(value)")
    }
}
