import SwiftUI

/// What to do now: this week's one next step, my promises, and anything a friend sent me.
struct TodayView: View {
    let state: PactState
    let open: (MainView.Tab) -> Void
    @Binding var covered: Bool  // the check-in sheet is up, or still sliding away
    @Environment(Store.self) private var store
    @State private var checkingIn = Launch.opens("checkin")
    @State private var reviewing = false
    @State private var resting = false
    @AppStorage("reviewed") private var reviewed = ""  // the last month looked back on

    private var owes: Bool { state.round?.isIn == true && state.round?.posted == false }
    private var friends: [Member] { state.members.filter { $0.id != state.me.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Day.long(state.today)).font(.body(13)).foregroundStyle(Color.muted)
                    Text("Hi, \(state.me.name)").font(.title(24)).accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 12) {
                    next
                    if owes && !state.onBreak && state.quiet >= 2 { restCard }
                    if let review = due { reviewCard(review) }
                }
                if !state.goals.contains(where: { !$0.paused }) {
                    if state.goals.isEmpty {
                        section("Your promises") {
                            row(icon: "plus", title: "Add your first resolution", text: "Up to three, each with one small promise a week") { open(.you) }
                        }
                    }
                } else {
                    section(marking == nil ? "Next week" : "Your promises", note: marking == nil ? "" : "Tap the days you did something. Only you see this.") {
                        ForEach(state.goals.filter { !$0.paused }) { PromiseDays(goal: $0, sunday: marking, today: state.today) }
                    }
                }
                if hasNews { section("From your friends") { news } }
            }
            .padding(20)
        }
        .refreshable { await store.load() }
        .background(Color.page)
        .sheet(isPresented: $reviewing) {
            if let review = state.review { ReviewView(review: review, state: state, change: { open(.you) }) }
        }
        .confirmationDialog("Take a break?", isPresented: $resting, titleVisibility: .visible) {
            Button("Pause my resolutions") { Task { await store.change(.rest(true)) } }
        } message: {
            Text("New Sundays won’t count you in until you start again. Your year stays as it is.")
        }
        .fullScreenCover(isPresented: $checkingIn, onDismiss: { covered = false; if store.state?.round?.posted == true { open(.tree) } }) {
            if let mine = state.round?.mine { CheckInView(promises: mine.promises, others: state.members.count > 1) }
        }
    }

    // The next step

    @ViewBuilder private var next: some View {
        if state.onBreak {
            step("You’re on a break", "Your resolutions are right where you left them.") {
                Button("Start again") { Task { await store.change(.rest(false)) } }.buttonStyle(MainButton()).disabled(store.busy)
            }
        } else if owes, let round = state.round {
            let done = round.people.filter(\.posted).count
            step("How did your week go?", done == 0 ? "Be the first to post." : "\(done) \(done == 1 ? "friend has" : "friends have") posted. You’ll see how they did once you post.") {
                Button("Post my week") { covered = true; checkingIn = true }.buttonStyle(MainButton())
            }
        } else if state.today == state.round?.sunday, state.round?.posted == true {
            step("Your week is in", state.round?.bloomed == true ? "And your tree is in full bloom." : "See how the tree is growing.") {
                Button("See the tree") { open(.tree) }.buttonStyle(ChoiceButton())
            }
        } else {
            HStack(spacing: 16) {
                let days = Day.between(state.today, state.next)
                Text("\(days)").font(.title(22)).foregroundStyle(Color.onLeaf).frame(width: 56, height: 56).background(Color.leaf, in: LeafShape())
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.round == nil ? "\(days == 1 ? "day" : "days") until your first check in" : "\(days == 1 ? "day" : "days") until Sunday").font(.title(18))
                    Text(state.round == nil ? "\(Day.long(state.next))." : "Then everyone says how it really went.").font(.body(14)).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(18).background(Color.card, in: .rect(cornerRadius: 24)).accessibilityElement(children: .combine)
            if friends.isEmpty, let url = store.inviteURL { InviteButton(url: url, group: state.group.name) }
        }
    }

    /// The Sunday that ends the week to mark. Once I have posted on a Sunday, nothing is left to mark until tomorrow.
    private var marking: String? {
        if owes { return state.round?.sunday }
        if state.today == state.round?.sunday { return nil }
        return (0..<7).lazy.map { Pact.shift(state.next, by: -7 * ($0 + 1)) }.last { $0 >= state.today } ?? state.next
    }

    private func step<Content: View>(_ title: String, _ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title(20)).accessibilityAddTraits(.isHeader)
                Text(text).font(.body(14)).foregroundStyle(Color.muted)
            }
            content()
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 24))
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Good to see you").font(.title(16)).accessibilityAddTraits(.isHeader)
            Text("It’s been a few Sundays. Pick it back up today, or take a break until you’re ready.").font(.body(14)).foregroundStyle(Color.muted)
            Button("Take a break") { resting = true }.buttonStyle(TextLink())
        }
        .padding(16).padding(.bottom, -8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 18))
    }

    /// Last month, after this week's post, until it has been opened.
    private var due: Review? {
        guard let review = state.review, reviewed != "\(state.me.id) \(review.month)" else { return nil }
        return owes ? nil : review
    }

    private func reviewCard(_ review: Review) -> some View {
        row(icon: "calendar", title: "Your \(Day.month(review.month))", text: "Look back, then set up this month") {
            reviewing = true
            reviewed = "\(state.me.id) \(review.month)"
        }
    }

    // Friends

    private var buddy: Person? { state.round?.people.first { $0.id == state.round?.buddy?.id } }
    private var nudge: (name: String, text: String)? {
        guard owes, let watcher = state.round?.watcher, let text = watcher.nudge, !text.isEmpty else { return nil }
        return (watcher.name, text)
    }
    private var checkOn: Person? { state.round?.unlocked == true && buddy?.posted == false && state.round?.buddy?.nudge == nil ? buddy : nil }
    private var hasNews: Bool { nudge != nil || checkOn != nil || !state.boosts.from.isEmpty || state.dares.contains(where: \.mine) }

    @ViewBuilder private var news: some View {
        if let nudge { note("\(nudge.name) is checking in", nudge.text) }
        if let checkOn { row(icon: "bubble.left", title: "Check in on \(checkOn.name)", text: "Your buddy hasn’t posted yet") { open(.friends) } }
        ForEach(state.dares.filter(\.mine)) { DareCard(dare: $0) }
        if !state.boosts.from.isEmpty {
            note("\(state.boosts.from.formatted()) \(state.boosts.from.count == 1 ? "is" : "are") rooting for you", "Go grow a leaf this week.")
        }
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title(16))
            Text(text).font(.body(14)).foregroundStyle(Color.muted)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 18)).accessibilityElement(children: .combine)
    }

    private func row(icon: String, title: String, text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(Color.onLeaf)
                    .frame(width: 42, height: 42).background(Color.leaf, in: LeafShape()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(text).font(.body(13)).foregroundStyle(Color.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: 18)).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func section<Content: View>(_ title: String, note: String = "", @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title(18)).accessibilityAddTraits(.isHeader)
                if !note.isEmpty { Text(note).font(.body(13)).foregroundStyle(Color.muted) }
            }
            content()
        }
    }
}

/// One promise and the days I worked on it. The marks stay on this phone.
private struct PromiseDays: View {
    let goal: Goal
    let sunday: String?  // nil when there is nothing to mark
    let today: String
    @AppStorage(DayMarks.place) private var saved = Data()

    var body: some View {
        let marks = DayMarks(saved), days = sunday.map(Day.week) ?? [], done = days.filter { marks.has(goal.id, $0) }.count
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.weekly)
                    Text(goal.text).font(.body(13)).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 12)
                if done > 0 { Text(done == 1 ? "1 day" : "\(done) days").font(.body(13)).foregroundStyle(Color.leaf) }
            }
            if !days.isEmpty { HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let on = marks.has(goal.id, day)
                    Button { saved = marks.toggled(goal.id, day) } label: {
                        Text(Day.letter(day)).font(.custom("Figtree-Regular", fixedSize: 13)).foregroundStyle(on ? Color.onLeaf : .muted)
                            .frame(width: 34, height: 34).background(on ? Color.leaf : day > today ? .clear : .well, in: LeafShape())
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).disabled(day > today)
                    .accessibilityLabel(Day.long(day)).accessibilityValue(on ? "Done" : "Not marked")
                }
            }
            .sensoryFeedback(.selection, trigger: done) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 18))
    }
}

/// The days I marked, by resolution. Private, so they never leave the phone.
struct DayMarks {
    static let place = "dayMarks"
    private var days: [String: Set<String>]

    init(_ saved: Data) { days = (try? JSONDecoder().decode([String: Set<String>].self, from: saved)) ?? [:] }

    func has(_ goal: String, _ day: String) -> Bool { days[goal]?.contains(day) == true }

    /// How many days of the week ending on this Sunday.
    func count(_ goal: String, week sunday: String) -> Int { Day.week(ending: sunday).filter { has(goal, $0) }.count }

    func toggled(_ goal: String, _ day: String) -> Data {
        var copy = days
        if copy[goal, default: []].remove(day) == nil { copy[goal, default: []].insert(day) }
        let old = Pact.shift(day, by: -60)
        for key in copy.keys { copy[key] = copy[key]!.filter { $0 > old } }
        return (try? JSONEncoder().encode(copy)) ?? Data()
    }
}

struct InviteButton: View {
    let url: URL
    let group: String

    var body: some View {
        ShareLink(item: url, message: Text("Join \(group) on Sunday Pact. Get the app first, then open this link.")) { Text("Invite friends") }.buttonStyle(MainButton())
    }
}

struct DareCard: View {
    let dare: Dare
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title(16)).accessibilityAddTraits(.isHeader)
                Text(dare.text).font(.body(14)).foregroundStyle(Color.muted)
            }
            if dare.mine {
                HStack(spacing: 8) {
                    if dare.status == "open" {
                        Button("I’m in") { answer("accepted") }.buttonStyle(ChoiceButton(picked: true))
                        Button("Not today") { answer("passed") }.buttonStyle(ChoiceButton())
                    } else {
                        Button("Done it") { answer("done") }.buttonStyle(ChoiceButton(picked: true))
                    }
                }
                .disabled(store.busy)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 18))
    }

    private var title: String {
        if dare.mine { return dare.status == "open" ? "\(dare.from) dares you" : "Dare accepted" }
        return dare.status == "open" ? "You dared \(dare.to)" : "\(dare.to) took your dare"
    }

    private func answer(_ status: String) {
        Task { await store.change(.answerDare(dare.id, status: status)) }
    }
}
