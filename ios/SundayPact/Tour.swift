import SwiftUI

/// The parts of the Mac window the tour stops at, in order.
enum TourStop: Int, CaseIterable, Hashable {
    case sidebar, days, tree, friends, menuBar

    var screen: Screen { switch self { case .sidebar, .days, .menuBar: .today; case .tree: .tree; case .friends: .friends } }
}

#if os(macOS)
/// Where each stop is on screen right now.
private struct TourSpots: PreferenceKey {
    static let defaultValue: [TourStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TourStop: Anchor<CGRect>], nextValue: () -> [TourStop: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

extension View {
    /// Marks what a stop of the tour points at. Only one thing on a screen should carry each stop.
    func tourSpot(_ stop: TourStop) -> some View { anchorPreference(key: TourSpots.self, value: .bounds) { [stop: $0] }.id(stop) }

    /// Puts the tour on top of the window while it is on.
    func tour(_ state: PactState) -> some View { modifier(TourLayer(state: state)) }
}

private struct TourLayer: ViewModifier {
    let state: PactState
    @AppStorage("toured") private var toured = false
    @Environment(\.accessibilityReduceMotion) private var calm
    private var place: MacPlace { .shared }

    func body(content: Content) -> some View {
        ScrollViewReader { scroll in
            content
                .overlayPreferenceValue(TourSpots.self) { spots in
                    GeometryReader { space in
                        if let stop = place.touring {
                            Tour(stop: stop, state: state, target: spots[stop].map { space[$0] }, size: space.size, move: move).transition(.opacity)
                        }
                    }
                }
                .animation(calm ? nil : .easeOut(duration: 0.2), value: place.touring == nil)
                .task(id: place.touring) {
                    guard let stop = place.touring else { return }
                    try? await Task.sleep(for: .seconds(0.05))  // the stop's screen has to be there first
                    withAnimation(calm ? nil : .smooth(duration: 0.35)) { scroll.scrollTo(stop) }
                }
        }
        .task {  // once by itself, the first time the window has something to show
            guard !toured else { return }
            try? await Task.sleep(for: .seconds(0.9))
            if !Task.isCancelled, place.touring == nil { place.tour() }
        }
        .onChange(of: place.screen) { _, now in  // the menus went somewhere else
            if let stop = place.touring, stop != .sidebar, stop.screen != now { end() }
        }
    }

    private func move(_ by: Int) {
        guard let stop = place.touring else { return }
        if by != 0, let next = TourStop(rawValue: stop.rawValue + by) { place.tour(from: next) } else { end() }
    }

    private func end() { (place.touring, toured) = (nil, true) }
}

/// One stop: everything else steps back, and a card says what this part is for. What it points at can still be clicked.
private struct Tour: View {
    let stop: TourStop
    let state: PactState
    let target: CGRect?
    let size: CGSize
    let move: (Int) -> Void  // 1 for the next stop, -1 for the one before, 0 to stop

    @AppStorage("menuBar") private var menuBar = true
    @State private var card = CGSize(width: Self.width, height: 210)
    @State private var menu = CGSize(width: 330, height: 420)
    @State private var menuHeight: CGFloat = 400
    @AccessibilityFocusState private var reading: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    private static let width: CGFloat = 316, gap: CGFloat = 20, edge: CGFloat = 16

    var body: some View {
        let room: CGFloat = stop == .friends && state.members.count > 1 ? -14 : -6  // the list of friends has no card around it
        let hole = target.map { $0.insetBy(dx: room, dy: room).intersection(CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)) }
        let showsMenu = stop == .menuBar && menuBar
        let aim = showsMenu ? CGRect(x: size.width - menu.width - 24, y: 24, width: menu.width, height: menu.height) : hole
        let spot = spot(aim)
        ZStack(alignment: .topLeading) {
            Veil(hole: hole ?? CGRect(x: size.width / 2, y: size.height / 2, width: 0, height: 0)).fill(Color.page.opacity(0.76), style: FillStyle(eoFill: true))
                .contentShape(Veil(hole: hole ?? .zero), eoFill: true).onTapGesture {}
                .accessibilityHidden(true)
            if let hole {
                RoundedRectangle(cornerRadius: Corner.sheet).strokeBorder(Color.leaf, lineWidth: 2)
                    .frame(width: hole.width, height: hole.height).offset(x: hole.minX, y: hole.minY).allowsHitTesting(false).accessibilityHidden(true)
            }
            if showsMenu {
                menuPicture.onGeometryChange(for: CGSize.self) { $0.size } action: { menu = $0 }
                    .offset(x: size.width - menu.width - 24, y: 24).transition(.opacity)
            }
            words
                .background { bubble(spot) }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { card = $0 }
                .offset(x: spot.origin.x, y: spot.origin.y)
        }
        .animation(calm ? nil : .smooth(duration: 0.35), value: stop)
        .animation(calm ? nil : .smooth(duration: 0.35), value: target)
        .animation(calm ? nil : .smooth(duration: 0.35), value: card)
        .onAppear { reading = true }
        .onChange(of: stop) { reading = true }
    }

    // The card

    private var words: some View {
        let last = stop == TourStop.allCases.last, copy = copy
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(stop.rawValue + 1) of \(TourStop.allCases.count)").font(.body(13)).foregroundStyle(Color.leaf).contentTransition(.numericText())
                Spacer()
                if !last { Button("Skip") { move(0) }.buttonStyle(TextLink(color: .muted)).keyboardShortcut(.cancelAction) }
            }
            .frame(height: 32)
            VStack(alignment: .leading, spacing: 6) {
                Text(copy.title).font(.title(19)).accessibilityAddTraits(.isHeader).accessibilityFocused($reading)
                Text(copy.text).font(.body(14)).foregroundStyle(Color.muted).lineSpacing(2)
            }
            .fixedSize(horizontal: false, vertical: true).id(stop).transition(.opacity)
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(TourStop.allCases, id: \.self) { one in
                        Capsule().fill(one.rawValue <= stop.rawValue ? Color.leaf : .pale).frame(width: 16, height: 5)
                    }
                }
                .accessibilityHidden(true)
                Spacer()
                if stop.rawValue > 0 { Button("Back") { move(-1) }.buttonStyle(TextLink(color: .muted)).padding(.trailing, 10) }
                Button(last ? "Done" : "Next") { move(1) }.buttonStyle(MainButton(height: 40)).frame(width: 84).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 18).frame(width: Self.width)
        .accessibilityElement(children: .contain)
    }

    private var copy: (title: String, text: String) {
        let week = WeekSoFar(state: state, marks: DayMarks(Data())), alone = state.members.count < 2
        switch stop {
        case .sidebar:
            return ("Find your way around", "Today is your own week. Tree is how the group is doing, and You has your goals and your year. Press ⌘1 to ⌘4 to jump between them.")
        case .days where week.goals.isEmpty:
            return ("Your promises go here", "Add a resolution under You, and its days show up on this page. Then you click a day to mark it.")
        case .days where week.marking == nil:
            return ("Your days start on Monday", "You’ve posted this week. From tomorrow, click a day under a promise whenever you did something for it.")
        case .days:
            return ("Click a day to mark it", "Did something for this promise today? Click today’s leaf and your plant grows. It shows up on your iPhone too.")
        case .tree:
            return ("Every kept promise is a leaf", "On Sunday you each post how your week went, and only then see how the others did. Keep enough between you and the tree blooms.")
        case .friends where alone:
            return ("Better with friends", "Invite someone from here. You’ll check on each other, and grow the same tree.")
        case .friends:
            return ("Root for your friends", "Click the heart by a name before Sunday to cheer them on. Click the name to see their week or send a dare.")
        case .menuBar where !menuBar:
            return ("Mark a day from the menu bar", "New Me can sit at the top of your screen as a small leaf. Turn it on in Settings. This tour is in the Help menu if you want it again.")
        case .menuBar:
            return ("A leaf at the top of your screen", "Click it any time to mark a day without opening this window. This tour is in the Help menu if you want it again.")
        }
    }

    /// What the menu bar's leaf opens, as it is right now. Only a picture: the real one is outside the window.
    private var menuPicture: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Image(systemName: "leaf.fill").font(.system(size: 14)).foregroundStyle(Color.onLeaf)
                .frame(width: 38, height: 26).background(Color.leaf, in: .rect(cornerRadius: Corner.control)).padding(.trailing, 24)
            MenuCard().fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { menuHeight = $0 }
                .frame(height: min(menuHeight, size.height - 82), alignment: .top).clipShape(.rect(cornerRadius: Corner.sheet))
                .overlay { RoundedRectangle(cornerRadius: Corner.sheet).strokeBorder(Color.line) }
                .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // Where the card goes

    private struct Spot { var origin: CGPoint; var side: Edge?; var tip: CGFloat }  // the side its point is on, and how far along

    /// Beside what it points at, wherever there is room. In the middle when there is nothing to point at.
    private func spot(_ aim: CGRect?) -> Spot {
        let middle = Spot(origin: CGPoint(x: (size.width - card.width) / 2, y: (size.height - card.height) / 2), side: nil, tip: 0)
        guard let aim, aim.width > 0, aim.height > 0 else { return middle }
        let x = min(max(aim.midX - card.width / 2, Self.edge), size.width - card.width - Self.edge)
        let y = min(max(aim.midY - card.height / 2, Self.edge), size.height - card.height - Self.edge)
        let across = min(max(aim.midX - x, 28), card.width - 28), down = min(max(aim.midY - y, 28), card.height - 28)
        if aim.maxX + Self.gap + card.width + Self.edge <= size.width { return Spot(origin: CGPoint(x: aim.maxX + Self.gap, y: y), side: .leading, tip: down) }
        if aim.minX - Self.gap - card.width >= Self.edge { return Spot(origin: CGPoint(x: aim.minX - Self.gap - card.width, y: y), side: .trailing, tip: down) }
        if aim.maxY + Self.gap + card.height + Self.edge <= size.height { return Spot(origin: CGPoint(x: x, y: aim.maxY + Self.gap), side: .top, tip: across) }
        if aim.minY - Self.gap - card.height >= Self.edge { return Spot(origin: CGPoint(x: x, y: aim.minY - Self.gap - card.height), side: .bottom, tip: across) }
        return middle
    }

    private func bubble(_ spot: Spot) -> some View {
        Bubble(side: spot.side, tip: spot.tip).fill(Color.page).shadow(color: .black.opacity(0.14), radius: 18, y: 8)
            .overlay { Bubble(side: spot.side, tip: spot.tip).stroke(Color.line) }
    }
}

/// The whole window, except for a rounded opening.
private struct Veil: Shape {
    var hole: CGRect

    var animatableData: CGRect.AnimatableData {
        get { hole.animatableData }
        set { hole.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if hole.width > 0, hole.height > 0 { path.addRoundedRect(in: hole, cornerSize: CGSize(width: Corner.sheet, height: Corner.sheet), style: .continuous) }
        return path
    }
}

/// A card with a small point on one side.
private struct Bubble: Shape {
    let side: Edge?
    var tip: CGFloat

    var animatableData: CGFloat {
        get { tip }
        set { tip = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let card = Path(roundedRect: rect, cornerRadius: Corner.sheet, style: .continuous)
        guard let side else { return card }
        let out: CGFloat = 9, half: CGFloat = 10
        var point = Path()
        switch side {
        case .leading: point.addLines([CGPoint(x: 1, y: tip - half), CGPoint(x: -out, y: tip), CGPoint(x: 1, y: tip + half)])
        case .trailing: point.addLines([CGPoint(x: rect.maxX - 1, y: tip - half), CGPoint(x: rect.maxX + out, y: tip), CGPoint(x: rect.maxX - 1, y: tip + half)])
        case .top: point.addLines([CGPoint(x: tip - half, y: 1), CGPoint(x: tip, y: -out), CGPoint(x: tip + half, y: 1)])
        case .bottom: point.addLines([CGPoint(x: tip - half, y: rect.maxY - 1), CGPoint(x: tip, y: rect.maxY + out), CGPoint(x: tip + half, y: rect.maxY - 1)])
        }
        point.closeSubpath()
        return card.union(point)
    }
}
#else
extension View {
    func tourSpot(_ stop: TourStop) -> some View { self }
}
#endif
