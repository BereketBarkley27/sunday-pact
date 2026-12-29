import SwiftUI

/// The tutorial: one quick week with made-up friends, done by hand. New people play it before writing their own resolution,
/// and it is always in Settings. Nothing in it is saved or sent.
struct PracticeWeek: View {
    private enum Part: Int { case day, post, friends, bloom }

    var again = false  // opened from Settings
    var back: (() -> Void)?
    let done: () -> Void

    @State private var part = Part(rawValue: Launch.number("practicePart")) ?? .day
    @State private var ran = Launch.number("practicePart") > 0
    @State private var kept: Bool? = Launch.number("practicePart") > 1 ? true : nil
    @State private var turned = 0  // friends' cards that are face up
    @State private var bloomed = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    picture.id("top")
                    words.padding(.horizontal, 24).padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading).column()
                        .id(part).transition(calm ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity))
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: part) { scroll.scrollTo("top", anchor: .top) }
        }
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .safeAreaInset(edge: .bottom, spacing: 0) { button.padding(.horizontal, 24).padding(.vertical, 12).column().background(Color.page) }
        .font(.body(15)).foregroundStyle(Color.ink).background(Color.page)
        .animation(calm ? .easeOut(duration: 0.2) : .snappy(duration: 0.4), value: part)
        .animation(calm ? nil : .snappy, value: ran)
        .animation(calm ? nil : .snappy, value: kept)
        .sensoryFeedback(.success, trigger: ran)
        .sensoryFeedback(.selection, trigger: kept)
        .sensoryFeedback(.impact(weight: .light), trigger: turned) { $1 > $0 }
        .sensoryFeedback(.success, trigger: bloomed) { $1 }
        .task(id: part) { await play() }
    }

    /// What moves by itself: the cards turn over one at a time, and the tree blooms once it is up.
    private func play() async {
        if part == .friends {
            for i in 1...crew.count {
                try? await Task.sleep(for: .seconds(i == 1 ? 0.8 : 0.55))
                guard !Task.isCancelled else { return }
                turned = i
            }
        } else if part == .bloom {
            turned = crew.count
            try? await Task.sleep(for: .seconds(calm ? 0 : 1.5))
            guard !Task.isCancelled else { return }
            bloomed = true
        }
    }

    // The top

    private var bar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                if part == .day ? back != nil : part == .post {
                    Button { if part == .post { part = .day } else { back?() } } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .foregroundStyle(Color.ink).accessibilityLabel("Back").padding(.leading, -14)
                }
                Text("Practice week").font(.strong(15)).foregroundStyle(Color.leaf).accessibilityAddTraits(.isHeader)
                Spacer()
                if part != .bloom { Button(again ? "Close" : "Skip", action: done).buttonStyle(TextLink(color: .muted)) }
            }
            .frame(minHeight: 44)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let on = i < (part == .day ? 2 : 7)
                    Capsule().fill(Color.card).frame(height: 6)
                        .overlay { Capsule().fill(Color.leaf).scaleEffect(x: on ? 1 : 0.001, anchor: .leading) }.clipShape(.capsule)
                        .animation(calm ? nil : .easeOut(duration: 0.22).delay(Double(max(i - 2, 0)) * 0.09), value: on)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(part == .day ? "Tuesday" : "Sunday")
        }
        .padding(.horizontal, 24).padding(.top, Device.isMac ? 12 : 0).padding(.bottom, 12).column().background(Color.page)
    }

    @ViewBuilder private var picture: some View {
        switch part {
        case .day, .post:
            GrowScene(days: ran ? 2 : 1, flowering: ran).scenic(part == .day ? 0.44 : 0.36).transition(.opacity)
        case .friends, .bloom:
            TreeView(leaves: leaves, bloomed: bloomed)
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 8)
                .scenic(part == .friends ? 0.32 : 0.66).frame(maxWidth: .infinity).transition(.opacity)
        }
    }

    private struct Friend { let name: String; let kept: Int }

    /// Made up, and the page says so. They bring three promises each and keep six, which is just enough of ten to bloom without you.
    private let crew = [Friend(name: "Maya", kept: 3), Friend(name: "Theo", kept: 1), Friend(name: "Priya", kept: 2)]

    /// Mine is in already, and a friend's fill in as their card turns.
    private var leaves: [Leaf] {
        [Leaf(letter: "Y", kept: kept == true)] + (0..<3).flatMap { n in
            crew.enumerated().map { Leaf(letter: String($1.name.prefix(1)), kept: n < $1.kept && $0 < turned) }
        }
    }

    private var total: (kept: Int, needed: Int) {
        (crew.map(\.kept).reduce(0, +) + (kept == true ? 1 : 0), Int((Double(leaves.count) * Pact.targetShare).rounded(.up)))
    }

    // The words

    @ViewBuilder private var words: some View {
        switch part {
        case .day: dayWords
        case .post: postWords
        case .friends: friendWords
        case .bloom:
            heading("Enough leaves, and it blooms",
                    "You all kept \(total.kept) of \(leaves.count) promises, and \(total.needed) was enough.\(again ? "" : " That’s a week. Now make it yours.")")
        }
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title(25)).accessibilityAddTraits(.isHeader)
            Text(text).foregroundStyle(Color.muted)
        }
    }

    private var dayWords: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("It’s Tuesday, and you went for a run", "\(Device.tap) Tuesday to mark it.")
            VStack(alignment: .leading, spacing: 12) {
                promise(ran ? "Done" : "1 of 2")
                HStack(spacing: 0) {
                    ForEach(Array(Day.week(ending: "2027-01-03").enumerated()), id: \.offset) { i, day in
                        DayLeaf(day: day, label: Day.letter(day), on: i == 0 || i == 1 && ran, today: "2026-12-29") { if i == 1 { ran = true } }
                            .background { if i == 1 && !ran { Beckon() } }
                    }
                }
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block))
            Text("You did what you promised, so it flowered. Only you see the days you mark.").foregroundStyle(Color.leaf)
                .opacity(ran ? 1 : 0).offset(y: ran || calm ? 0 : 8).accessibilityHidden(!ran)
        }
    }

    private func promise(_ note: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Run twice")
                Text("Get back into running").font(.body(13)).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 12)
            Text(note).font(.body(13)).foregroundStyle(Color.leaf).contentTransition(.opacity)
        }
    }

    private var postWords: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Now it’s Sunday. How did it really go?", "Everyone answers for themselves. Nobody sees yours until they post.")
            VStack(alignment: .leading, spacing: 12) {
                promise("You marked 2 days")
                HStack(spacing: 8) {
                    choice("Kept it", true)
                    choice("Not this week", false)
                }
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block))
            if let kept {
                VStack(alignment: .leading, spacing: 2) {
                    Text("One honest sentence").font(.body(13)).foregroundStyle(Color.muted)
                    Text(kept ? "Legs hurt. Worth it." : "Walked most of it. Trying again Monday.").contentTransition(.opacity)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
    }

    private func choice(_ title: String, _ answer: Bool) -> some View {
        Button(title) { kept = answer }.buttonStyle(ChoiceButton(picked: kept == answer)).accessibilityAddTraits(kept == answer ? .isSelected : [])
    }

    private var friendWords: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("You posted, so now you see theirs", "These three are made up. Yours will be real.")
            VStack(spacing: 8) {
                ForEach(Array(crew.enumerated()), id: \.offset) { i, friend in card(friend, i) }
            }
        }
    }

    private func card(_ friend: Friend, _ i: Int) -> some View {
        let up = i < turned
        return Turning(angle: up ? 0 : 180, calm: calm) {
            row(friend.name, "Kept \(friend.kept) of 3") { Avatar(name: friend.name, index: i, size: 42) } end: {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { LeafShape().fill($0 < friend.kept ? Color.leaf : .pale).frame(width: 16, height: 16) }
                }
            }
        } back: {
            row(friend.name, "Hidden until you post") { Circle().fill(Color.well).frame(width: 42, height: 42) } end: {
                Image(systemName: "eye.slash").font(.system(size: 14)).foregroundStyle(Color.muted)
            }
        }
        .animation(calm ? .easeOut(duration: 0.2) : .smooth(duration: 0.55), value: up)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(up ? "\(friend.name), kept \(friend.kept) of 3" : "\(friend.name), hidden")
    }

    private func row(_ name: String, _ text: String, @ViewBuilder start: () -> some View, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 14) {
            start()
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(text).font(.body(13)).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            end()
        }
        .padding(14).background(Color.card, in: .rect(cornerRadius: Corner.block))
    }

    // The one thing to do next

    @ViewBuilder private var button: some View {
        switch part {
        case .day: Button("Go to Sunday") { part = .post }.buttonStyle(MainButton()).disabled(!ran)
        case .post: Button("Post to the group") { part = .friends }.buttonStyle(MainButton()).disabled(kept == nil)
        case .friends: Button("See the tree") { part = .bloom }.buttonStyle(MainButton())
        case .bloom: Button(again ? "Done" : "Write my resolution", action: done).buttonStyle(MainButton())
        }
    }
}

/// A soft ring that says "tap here".
private struct Beckon: View {
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        if !calm {
            LeafShape().stroke(Color.leaf, lineWidth: 2).frame(width: 34, height: 34)
                .phaseAnimator([false, true]) { ring, out in
                    ring.scaleEffect(out ? 1.5 : 1).opacity(out ? 0 : 0.7)
                } animation: { $0 ? .easeOut(duration: 1.2) : .linear(duration: 0.01).delay(0.3) }
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// A card that turns over. Its two sides swap at the halfway point.
private struct Turning<Front: View, Back: View>: View, Animatable {
    nonisolated(unsafe) var angle: Double
    let calm: Bool
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            front.opacity(calm ? 1 - angle / 180 : angle < 90 ? 1 : 0)
            back.rotation3DEffect(.degrees(calm ? 0 : 180), axis: (1, 0, 0)).opacity(calm ? angle / 180 : angle < 90 ? 0 : 1)
        }
        .rotation3DEffect(.degrees(calm ? 0 : angle), axis: (1, 0, 0), perspective: 0.4)
    }
}
