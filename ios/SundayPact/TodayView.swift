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
    @AppStorage(DayMarks.place) private var saved = Data()
    @AppStorage("reviewed") private var reviewed = ""  // the last month looked back on
    @Environment(\.accessibilityReduceMotion) private var calm

    private var owes: Bool { state.round?.isIn == true && state.round?.posted == false }
    private var friends: [Member] { state.members.filter { $0.id != state.me.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Day.long(state.today)).font(.body(13)).foregroundStyle(Color.muted)
                    Text("\(greeting), \(state.me.name)").font(.title(24)).accessibilityAddTraits(.isHeader)
                }
                .arrive()
                VStack(spacing: 12) {
                    next
                    if rests { restCard.transition(soft) }
                    if let review = due { reviewCard(review).transition(soft) }
                }
                .arrive(1)
                if state.round == nil { FirstSteps(state: state) { open(.you) }.arrive(2) }
                if !state.goals.contains(where: { !$0.paused }) {
                    if state.goals.isEmpty && state.round != nil {
                        section("Your promises") {
                            row(icon: "plus", title: "Add your first resolution", text: "Up to three, each with one small promise a week") { open(.you) }
                        }
                        .arrive(3)
                    }
                } else {
                    section(marking == nil ? "Next week" : "Your promises", note: marking == nil ? "" : "Tap the days you did something. Only you see this.") {
                        ForEach(state.goals.filter { !$0.paused }) { PromiseDays(goal: $0, sunday: marking, today: state.today) }
                    }
                    .arrive(3)
                }
                if hasNews { section("From your friends") { news }.arrive(4).transition(.asymmetric(insertion: .identity, removal: .opacity)) }
            }
            .padding(20)
            .animation(calm ? nil : .snappy, value: cards)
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

    /// The cards that come and go. The page eases when one does.
    private var cards: [String] {
        let dares = state.dares.filter(\.mine).map(\.id)
        return [rests ? "rest" : "", due?.month ?? "", nudge?.name ?? "", checkOn?.id ?? "", state.boosts.from.isEmpty ? "" : "boosts"] + dares
    }
    private var rests: Bool { owes && !state.onBreak && state.quiet >= 2 }
    private var soft: AnyTransition { .scale(scale: 0.97).combined(with: .opacity) }

    // The next step

    @ViewBuilder private var next: some View {
        if state.onBreak {
            WeekHero(title: "Rest is part of it", text: "Your resolutions are right where you left them.", days: 0) {
                Button("Start again") { Task { await store.change(.rest(false)) } }.buttonStyle(MainButton()).disabled(store.busy)
            }
        } else if owes, let round = state.round {
            let done = round.people.filter(\.posted).count
            WeekHero(title: active == 0 ? "How did your week go?" : "You showed up \(active) \(active == 1 ? "day" : "days")",
                     text: done == 0 ? "Tell your group how it went. You’d be the first." : "\(done) \(done == 1 ? "friend has" : "friends have") posted. You’ll see how they did once you post.",
                     days: active, flowering: met) {
                Button("Post my week") { covered = true; checkingIn = true }.buttonStyle(MainButton())
            }
        } else if state.today == state.round?.sunday, state.round?.posted == true {
            WeekHero(title: "Your week is in", text: state.round?.bloomed == true ? "And your tree is in full bloom." : "Thanks for being honest. See how the tree is growing.",
                     days: active, flowering: met || state.round?.bloomed == true) {
                Button("See the tree") { open(.tree) }.buttonStyle(ChoiceButton())
            }
        } else {
            let left = Day.between(state.today, state.next)
            WeekHero(title: cheer.title, text: cheer.text, tag: left <= 0 ? "Sunday is here" : left == 1 ? "Sunday is tomorrow" : "\(left) days to Sunday",
                     days: active, flowering: met) {
                if friends.isEmpty, state.round != nil, let url = store.inviteURL { InviteButton(url: url, group: state.group.name) }
            }
        }
    }

    // The week so far

    private var goals: [Goal] { state.goals.filter { !$0.paused } }
    private var week: String { marking ?? state.round?.sunday ?? state.next }

    /// Days this week with something done for any promise.
    private var active: Int {
        let marks = DayMarks(saved), ids = goals.map(\.id)
        return Day.week(ending: week).filter { marks.count(on: $0, ids) > 0 }.count
    }

    /// Every promise has the days it asks for, or one day when it doesn't say.
    private var met: Bool {
        let marks = DayMarks(saved)
        return !goals.isEmpty && goals.allSatisfy { marks.count($0.id, week: week) >= DayMarks.target(of: $0.weekly) ?? 1 }
    }

    /// Something true and kind about the week. It never counts what is missing.
    private var cheer: (title: String, text: String) {
        if goals.isEmpty { return ("A fresh start", "Add a resolution and this starts to grow.") }
        if met { return ("You did what you promised", "Every promise got its days this week. Enjoy it.") }
        switch active {
        case 0:
            let kept = state.round?.mine?.promises.filter { $0.kept == true }.count ?? 0
            if state.round == nil { return ("A fresh start", "Your first check in is \(Day.long(state.next)). Mark a day and watch this grow.") }
            return ("A new week to grow", kept > 0 ? "You kept \(kept) \(kept == 1 ? "promise" : "promises") last Sunday. Keep it going." : "Mark a day and watch this grow.")
        case 1: return ("Off to a good start", "One day in, and it’s already growing.")
        case 2, 3: return ("You’re growing", "\(active) days of showing up this week.")
        default: return ("What a week", "\(active) days of showing up. Look at it go.")
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Clock.now)
        return hour < 4 ? "Hi" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    }

    /// The Sunday that ends the week to mark. Once I have posted on a Sunday, nothing is left to mark until tomorrow.
    private var marking: String? {
        if owes { return state.round?.sunday }
        if state.today == state.round?.sunday { return nil }
        return (0..<7).lazy.map { Pact.shift(state.next, by: -7 * ($0 + 1)) }.last { $0 >= state.today } ?? state.next
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Good to see you").font(.title(16)).accessibilityAddTraits(.isHeader)
            Text("It’s been a few Sundays. Pick it back up today, or take a break until you’re ready.").font(.body(14)).foregroundStyle(Color.muted)
            Button("Take a break") { resting = true }.buttonStyle(TextLink())
        }
        .padding(16).padding(.bottom, -8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block))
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
        if let nudge { note("\(nudge.name) is checking in", nudge.text).transition(soft) }
        if let checkOn { row(icon: "bubble.left", title: "Check in on \(checkOn.name)", text: "Your buddy hasn’t posted yet") { open(.friends) }.transition(soft) }
        ForEach(state.dares.filter(\.mine)) { DareCard(dare: $0).transition(soft) }
        if !state.boosts.from.isEmpty {
            note("\(state.boosts.from.formatted()) \(state.boosts.from.count == 1 ? "is" : "are") rooting for you", "Go grow a leaf this week.").transition(soft)
        }
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title(16))
            Text(text).font(.body(14)).foregroundStyle(Color.muted)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block)).accessibilityElement(children: .combine)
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
            .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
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

struct InviteButton: View {
    let url: URL
    let group: String

    static func message(_ group: String) -> Text { Text("Join \(group) on New Year, New Me. Get the app first, then open this link.") }

    var body: some View {
        ShareLink(item: url, message: Self.message(group)) { Text("Invite friends") }.buttonStyle(MainButton())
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
        .background(Color.card, in: .rect(cornerRadius: Corner.block))
    }

    private var title: String {
        if dare.mine { return dare.status == "open" ? "\(dare.from) dares you" : "Dare accepted" }
        return dare.status == "open" ? "You dared \(dare.to)" : "\(dare.to) took your dare"
    }

    private func answer(_ status: String) {
        Task { await store.change(.answerDare(dare.id, status: status)) }
    }
}
