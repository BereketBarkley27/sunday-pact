import SwiftUI

/// My week as a small plant on a hill. It gains a leaf for each day I marked, and flowers once every promise is met.
struct WeekScene: View {
    let days: Int
    let flowering: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var awake = false  // on screen, so the plant sways and the sun breathes
    private static let canvas = CGSize(width: 320, height: 156)
    private var sways: Bool { awake && !calm }

    var body: some View {
        GeometryReader { space in
            let scale = space.size.width / Self.canvas.width
            ZStack {
                Circle().fill(Color.sun).opacity(0.35).frame(width: 66, height: 66)
                    .animation(sways ? Animation.easeInOut(duration: 4).repeatForever() : nil) { $0.scaleEffect(sways ? 1.12 : 1) }
                    .position(x: 256, y: 50)
                Circle().fill(Color.sun).frame(width: 42, height: 42).position(x: 256, y: 50)
                Ellipse().fill(Color.hill).opacity(0.55).frame(width: 330, height: 120).position(x: 270, y: 166)
                Ellipse().fill(Color.hill).frame(width: 420, height: 100).position(x: 120, y: 176)
                Plant(days: days, flowering: flowering, sways: sways).position(x: 160, y: 136 - Plant.size.height / 2)
            }
            .frame(width: Self.canvas.width, height: Self.canvas.height)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .aspectRatio(Self.canvas, contentMode: .fit)
        .background(Color.sky).clipped()
        .accessibilityHidden(true)
        .onAppear { awake = true }
        .onDisappear { awake = false }
    }
}

/// The top of Today: the week so far, said kindly, and the one thing to do next.
struct WeekHero<Content: View>: View {
    let title, text: String
    var tag = ""
    let days: Int
    var flowering = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WeekScene(days: days, flowering: flowering)
                .overlay(alignment: .topLeading) {
                    if !tag.isEmpty {
                        Text(tag).font(.body(13)).padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.page, in: .capsule).padding(14)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)  // leaves room for a tall plant
                    }
                }
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title(20)).accessibilityAddTraits(.isHeader)
                    Text(text).font(.body(14)).foregroundStyle(Color.muted)
                }
                content
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.card).clipShape(.rect(cornerRadius: Corner.block))
    }
}
