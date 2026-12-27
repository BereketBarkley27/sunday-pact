import SwiftUI

/// A small picture, what it is, and a line about it.
struct IconLine: View {
    let icon, title, text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(Color.leaf)
                .frame(width: 42, height: 42).background(Color.card, in: LeafShape()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text).font(.body(13)).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How a tree grows, in three lines.
struct TreeLines: View {
    let state: PactState
    var arrives = false  // one after another, after a title

    var body: some View {
        line(1, IconLine(icon: "leaf.fill", title: "Every promise is a leaf", text: "It fills in when someone keeps theirs."))
        line(2, IconLine(icon: "eye.slash", title: "Results stay hidden", text: "You see everyone’s week once you post yours."))
        line(3, IconLine(icon: "camera.macro", title: "Enough leaves and it blooms",
                         text: state.round.map { "This week you need \($0.target) of \($0.total)." } ?? "Your first check in is \(Day.long(state.next))."))
    }

    @ViewBuilder private func line(_ order: Int, _ line: IconLine) -> some View {
        if arrives { line.arrive(order) } else { line }
    }
}

/// A place still open in the group.
struct OpenSeat: View {
    var size: CGFloat = 40

    var body: some View {
        Circle().strokeBorder(Color.wood, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            .overlay { Image(systemName: "plus").font(.system(size: size * 0.32)).foregroundStyle(Color.muted) }
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// What to do before the first check in. Each line ticks itself off, and the list goes once it is done.
struct FirstSteps: View {
    let state: PactState
    let addGoal: () -> Void
    @Environment(Store.self) private var store
    @AppStorage(DayMarks.place) private var saved = Data()
    @AppStorage(GoalPlans.place) private var stored = Data()
    @State private var reminding = false
    @State private var denied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let marked = DayMarks(saved).any(state.goals.map(\.id)), plans = GoalPlans(stored), why = state.goals.contains { !plans[$0.id].why.isEmpty }, friends = state.members.count > 1
        let done = [!state.goals.isEmpty, why, friends, marked, reminding].filter { $0 }.count
        Group {
            if done < 5 {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Before your first Sunday").font(.title(18)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(done) of 5").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    VStack(spacing: 0) {
                        Button(action: addGoal) { line("Make a promise", "One small thing, every week", !state.goals.isEmpty) }.allowsHitTesting(state.goals.isEmpty)
                        Divider().overlay(Color.line)
                        Button(action: addGoal) { line("Write down your why", "It helps on the hard days", why) }.allowsHitTesting(!why)
                        Divider().overlay(Color.line)
                        if let url = store.inviteURL, !friends {
                            ShareLink(item: url, message: InviteButton.message(state.group.name)) { line("Invite a friend", "Your tree has room for nine more", false) }
                        } else {
                            line("Invite a friend", "Your tree has room for nine more", friends)
                        }
                        Divider().overlay(Color.line)
                        line("Mark a day", "Tap today below when you’ve done something", marked, goes: false)
                        Divider().overlay(Color.line)
                        Button { remind() } label: { line("Set a Sunday reminder", "So the week doesn’t slip by", reminding) }.allowsHitTesting(!reminding)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.horizontal, 16).background(Color.card, in: .rect(cornerRadius: Corner.block))
                }
            }
        }
        .task { reminding = await Reminder.isOn() }
        .alert("Notifications are off", isPresented: $denied) {
            Button("Open Settings") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Turn them on for New Me, then try again.")
        }
    }

    private func remind() {
        Task {
            reminding = await Reminder.turnOn()
            denied = !reminding
        }
    }

    private func line(_ title: String, _ text: String, _ done: Bool, goes: Bool = true) -> some View {
        HStack(spacing: 14) {
            ZStack {
                LeafShape().fill(done ? Color.leaf : .well)
                if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.onLeaf) }
            }
            .frame(width: 26, height: 26).pop(on: done, by: done ? 1.25 : 1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(done ? Color.muted : .ink)
                if !done { Text(text).font(.body(13)).foregroundStyle(Color.muted) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if !done && goes { Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted).accessibilityHidden(true) }
        }
        .padding(.vertical, 12).frame(minHeight: 50).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityValue(done ? "Done" : "")
    }
}
