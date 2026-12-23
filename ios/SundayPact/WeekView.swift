import SwiftUI

struct WeekView: View {
    let state: PactState
    let openBuddy: () -> Void
    let openMe: () -> Void
    @Binding var covered: Bool  // the check-in sheet is up, or still sliding away
    @Environment(Store.self) private var store
    @State private var checkingIn = false
    @State private var reviewing = false
    @State private var resting = false
    @AppStorage("reviewed") private var reviewed = ""  // the last month looked back on

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text(state.group.name).font(.title(30)).lineLimit(2)
                    Spacer()
                    Text(Day.long(state.round?.sunday ?? state.next)).font(.body(14)).foregroundStyle(Color.muted)
                }
                hero
                if state.round?.isIn == true && state.round?.posted == false && !state.onBreak {
                    Button("Post my week") { covered = true; checkingIn = true }.buttonStyle(MainButton())
                    if state.quiet >= 2 { restCard }
                }
                if state.onBreak { breakCard }
                if let review = due { reviewCard(review) }
                if state.streak.contains(where: \.bloom) { streak }
                if !state.boosts.from.isEmpty {
                    card(title: "\(state.boosts.from.formatted()) \(state.boosts.from.count == 1 ? "is" : "are") rooting for you", text: "Go grow a leaf this week.")
                }
                if state.boosts.open && state.members.count > 1 { EncourageRow(state: state) }
                if let round = state.round {
                    if let watcher = round.watcher, let nudge = watcher.nudge, !round.posted {
                        card(title: "\(watcher.name) is checking in", text: nudge)
                    }
                    if round.unlocked, let buddy = round.people.first(where: { $0.id == round.buddy?.id }), !buddy.posted {
                        nudgeRow(buddy)
                    }
                    ForEach(state.dares) { DareCard(dare: $0) }
                    VStack(spacing: 0) {
                        ForEach(ordered(round)) { person in
                            Divider().overlay(Color.line)
                            FeedRow(person: person, member: person.mine ? nil : state.members.first { $0.id == person.id },
                                    index: index(of: person.id), canDare: canDare(person))
                        }
                    }
                } else {
                    waiting
                }
            }
            .padding(20)
        }
        .refreshable { await store.load() }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .sheet(isPresented: $reviewing) {
            if let review = state.review { ReviewView(review: review, state: state, change: openMe) }
        }
        .confirmationDialog("Take a break?", isPresented: $resting, titleVisibility: .visible) {
            Button("Pause my resolutions") { Task { await store.change("POST", "/api/break", ["on": true]) } }
        } message: {
            Text("New Sundays won’t count you in until you start again. Your year stays as it is.")
        }
        .sensoryFeedback(.success, trigger: state.round?.bloomed == true) { _, bloomed in bloomed }
        .fullScreenCover(isPresented: $checkingIn, onDismiss: { covered = false }) {
            if let mine = state.round?.mine { CheckInView(promises: mine.promises, others: state.members.count > 1) }
        }
    }

    // The tree

    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            TreeView(leaves: leaves, bloomed: state.round?.bloomed ?? false, paused: covered,
                     bloomID: state.round.map { "\(state.me.id) \($0.sunday)" }).padding(.bottom, 8)
            Text(headline).font(.title(26))
            Text(detail).font(.body(15)).foregroundStyle(Color.pale)
        }
        .padding(20).foregroundStyle(.white)
        .background(Color.deep, in: .rect(cornerRadius: 24))
    }

    private var leaves: [Leaf] {
        if let round = state.round {
            return round.people.flatMap { p in p.promises.map { Leaf(letter: letter(p.id, p.name), kept: $0.kept == true) } }
        }
        return state.members.flatMap { m in (0..<m.goals).map { _ in Leaf(letter: letter(m.id, m.name), kept: false) } }
    }

    private func letter(_ id: Int, _ name: String) -> String {
        let first = name.prefix(1).uppercased()
        let shared = state.members.contains { $0.id != id && $0.name.prefix(1).uppercased() == first }
        return shared ? String(name.prefix(2)).capitalized : first
    }

    private var headline: String {
        guard let round = state.round else { return "Your tree is planted" }
        guard round.unlocked else { return "Grow your leaves" }
        return round.bloomed ? "In full bloom" : "\(round.kept ?? 0) of \(round.total) promises kept"
    }

    private var detail: String {
        guard let round = state.round else { return "Every promise you keep fills in a leaf. First check-in is \(Day.long(state.next))." }
        let done = round.people.count - round.waiting.count
        guard round.unlocked else {
            return done == 0 ? "Be the first to post this week." : "\(done) \(done == 1 ? "friend has" : "friends have") posted. Share your week to see how they did."
        }
        if round.bloomed { return "\(round.kept ?? 0) of \(round.total) kept. You needed \(round.target)." }
        let gap = round.target - (round.kept ?? 0), more = "\(gap) more \(gap == 1 ? "leaf" : "leaves") to bloom"
        if !round.waiting.isEmpty { return "\(more). Still waiting on \(round.waiting.map(\.name).formatted())." }
        return state.group.stake.isEmpty ? "\(gap) short of blooming. New week, new leaves." : "\(gap) short of blooming. You all agreed: \(state.group.stake)."
    }

    private var streak: some View {
        let run = state.streak.reversed().prefix { $0.bloom }.count
        return HStack {
            Text("Bloom streak").font(.strong(15))
            Text(run == 0 ? "Bloom to restart it" : run == 1 ? "1 Sunday" : "\(run) Sundays").font(.body(15)).foregroundStyle(Color.muted)
            Spacer()
            HStack(spacing: 6) {
                ForEach(state.streak.suffix(5), id: \.sunday) { week in
                    LeafShape().fill(week.bloom ? Color.leaf : .white)
                        .overlay { LeafShape().strokeBorder(week.bloom ? Color.leaf : Color(hex: 0xA9B9B0), lineWidth: 1.5) }
                        .frame(width: 18, height: 18)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    // Below the tree

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !state.group.full, let url = store.inviteURL {
                ShareLink(item: url, message: Text("Join \(state.group.name) on Sunday Pact")) { Text("Invite friends") }
                    .buttonStyle(MainButton())
            }
            VStack(spacing: 0) {
                ForEach(state.members) { member in
                    Divider().overlay(Color.line)
                    HStack(spacing: 12) {
                        Avatar(name: member.name, index: index(of: member.id))
                        Text(member.id == state.me.id ? "You" : member.name).font(.strong(16))
                        Spacer()
                        Text(member.goals == 0 ? "Still choosing" : member.goals == 1 ? "1 resolution" : "\(member.goals) resolutions")
                            .font(.body(14)).foregroundStyle(Color.muted)
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }

    /// Last month, after this week's post, until it has been opened.
    private var due: Review? {
        guard let review = state.review, reviewed != "\(state.me.id) \(review.month)" else { return nil }
        return state.round?.isIn == true && state.round?.posted == false ? nil : review
    }

    private func reviewCard(_ review: Review) -> some View {
        Button {
            reviewing = true
            reviewed = "\(state.me.id) \(review.month)"
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "calendar").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color.leaf, in: LeafShape())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your \(Day.month(review.month))").font(.title(19))
                    Text("Look back, then set up this month").font(.body(15)).foregroundStyle(Color(hex: 0x3F5548))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.leaf)
            }
            .padding(16).background(Color.mist, in: .rect(cornerRadius: 18)).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var restCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Good to see you").font(.title(19))
            Text("It’s been a few Sundays. Pick it back up today, or take a break until you’re ready.").font(.body(15)).foregroundStyle(Color(hex: 0x3F5548))
            Button("Take a break") { resting = true }.buttonStyle(TextLink())
        }
        .padding(16).padding(.bottom, -8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mist, in: .rect(cornerRadius: 18))
    }

    private var breakCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("You’re on a break").font(.title(19))
                Text("Your resolutions are right where you left them.").font(.body(15)).foregroundStyle(Color(hex: 0x3F5548))
            }
            Button("Start again") { Task { await store.change("POST", "/api/break", ["on": false]) } }
                .buttonStyle(ChoiceButton(picked: true)).disabled(store.busy)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mist, in: .rect(cornerRadius: 18))
    }

    private func card(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title(19))
            Text(text).font(.body(15)).foregroundStyle(Color(hex: 0x3F5548))
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mist, in: .rect(cornerRadius: 18))
    }

    private func nudgeRow(_ buddy: Person) -> some View {
        Button(action: openBuddy) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check in on \(buddy.name)").font(.strong(16))
                    Text("Your buddy hasn’t posted yet").font(.body(14)).foregroundStyle(Color(hex: 0x3F5548))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.leaf)
            }
            .padding(16).background(Color.mist, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private func ordered(_ round: Round) -> [Person] {
        round.people.filter(\.mine) + round.people.filter { !$0.mine && $0.posted } + round.people.filter { !$0.mine && !$0.posted }
    }

    private func index(of id: Int) -> Int { state.members.firstIndex { $0.id == id } ?? 0 }

    private func canDare(_ person: Person) -> Bool {
        !person.mine && state.members.contains { $0.id == person.id } && !state.dares.contains { !$0.mine && $0.to == person.name }
    }
}

private struct FeedRow: View {
    enum Writing: Equatable { case reply, dare }
    let person: Person
    let member: Member?  // nil for me, and for people who left
    let index: Int
    let canDare: Bool
    @Environment(Store.self) private var store
    @State private var writing: Writing?
    @State private var text = ""

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar(name: person.name, index: index)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(person.mine ? "You" : person.name).font(.strong(16))
                    Spacer()
                    Text(status).font(.strong(14)).foregroundStyle(person.posted ? Color.leaf : .muted)
                    if let member, person.open { PersonMenu(member: member).frame(height: 24).padding(.trailing, -12) }
                }
                .frame(minHeight: person.open ? 24 : 40)  // a closed row lines up with the middle of the avatar
                if person.open { opened }
            }
        }
        .padding(.vertical, 14)
        .animation(.snappy, value: writing)
    }

    private var status: String {
        guard person.open else { return person.posted ? "Posted" : "Not posted yet" }
        return "\(person.promises.filter { $0.kept == true }.count) of \(person.promises.count) kept"
    }

    @ViewBuilder private var opened: some View {
        ForEach(Array(person.promises.enumerated()), id: \.offset) { _, promise in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                LeafShape().fill(promise.kept == true ? Color.leaf : .white)
                    .overlay { LeafShape().strokeBorder(promise.kept == true ? Color.leaf : Color(hex: 0x7F9488), lineWidth: 1.5) }
                    .frame(width: 11, height: 11)
                Text(promise.text).font(.body(15))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(promise.text), \(promise.kept == true ? "kept" : "missed")")
        }
        if let note = person.note, !note.isEmpty { Text(note).font(.body(15)).foregroundStyle(Color(hex: 0x3F5548)) }
        ForEach(Array((person.replies ?? []).enumerated()), id: \.offset) { _, reply in
            (Text(reply.who).font(.strong(14)) + Text("  " + reply.text).font(.body(14)))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color(hex: 0xF1F6F3), in: .rect(cornerRadius: 14))
        }
        if member?.blocked == true {
            Text("Blocked. You won’t see each other’s words.").font(.body(14)).foregroundStyle(Color.muted)
        } else {
            actions
        }
        if let writing {
            VStack(alignment: .leading, spacing: 8) {
                Field(label: writing == .dare ? "I dare \(person.name) to" : "Your reply", text: $text, limit: writing == .dare ? 120 : 200, lines: 2)
                Button(writing == .dare ? "Send dare" : "Send reply") { send(writing) }
                    .buttonStyle(ChoiceButton(picked: true)).disabled(text.trimmed.isEmpty || store.busy)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 20) {
            if person.mine {
                if let cheers = person.cheers, !cheers.isEmpty {
                    Label("\(cheers.formatted()) cheered you", systemImage: "heart.fill").font(.strong(14)).foregroundStyle(Color.leaf)
                }
            } else {
                Button { Task { await store.change("POST", "/api/cheer", ["post": person.post, "on": person.cheered != true]) } } label: {
                    Label(cheerText, systemImage: person.cheered == true ? "heart.fill" : "heart")
                        .symbolEffect(.bounce, value: person.cheered)
                }
                .buttonStyle(TextLink(color: person.cheered == true ? .leaf : .muted))
                .sensoryFeedback(.impact(weight: .light), trigger: person.cheered == true)
            }
            Button("Reply") { start(.reply) }.buttonStyle(TextLink(color: .muted))
            if canDare { Button("Dare") { start(.dare) }.buttonStyle(TextLink(color: .muted)) }
        }
    }

    private var cheerText: String {
        let n = person.cheers?.count ?? 0
        return n == 0 ? "Cheer" : n == 1 ? "1 cheer" : "\(n) cheers"
    }

    private func start(_ what: Writing) {
        text = ""
        writing = writing == what ? nil : what
    }

    private func send(_ what: Writing) {
        Task {
            let sent = what == .dare
                ? await store.change("POST", "/api/dares", ["to": person.id, "text": text.trimmed])
                : await store.change("POST", "/api/reply", ["post": person.post, "text": text.trimmed])
            if sent { writing = nil }
        }
    }
}

/// Friends to root for between Sundays. One tap sends it.
private struct EncourageRow: View {
    let state: PactState
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Root for a friend").font(.title(19))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(Array(state.members.enumerated()), id: \.element.id) { i, member in
                        if member.id != state.me.id && !member.blocked { friend(member, index: i) }
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private func friend(_ member: Member, index: Int) -> some View {
        let sent = state.boosts.sent.contains(member.id)
        return Button { Task { await store.change("POST", "/api/boost", ["to": member.id]) } } label: {
            VStack(spacing: 6) {
                Avatar(name: member.name, index: index, size: 52)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: sent ? "heart.fill" : "heart").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(sent ? Color.white : .leaf).frame(width: 24, height: 24)
                            .background(sent ? Color.leaf : .mist, in: .circle)
                            .padding(2).background(.white, in: .circle).offset(x: 5, y: 5)
                            .symbolEffect(.bounce, value: sent)
                    }
                Text(sent ? "Sent" : member.name).font(.strong(13)).foregroundStyle(sent ? Color.leaf : .ink).lineLimit(1)
            }
            .frame(minWidth: 60).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(sent || store.busy)
        .sensoryFeedback(.impact(weight: .light), trigger: sent)
        .accessibilityLabel(sent ? "You rooted for \(member.name)" : "Root for \(member.name)")
    }
}

private struct DareCard: View {
    let dare: Dare
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title(19))
                Text(dare.text).font(.body(15)).foregroundStyle(Color(hex: 0x3F5548))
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
        .background(Color.mist, in: .rect(cornerRadius: 18))
    }

    private var title: String {
        if dare.mine { return dare.status == "open" ? "\(dare.from) dares you" : "Dare accepted" }
        return dare.status == "open" ? "You dared \(dare.to)" : "\(dare.to) took your dare"
    }

    private func answer(_ status: String) {
        Task { await store.change("POST", "/api/dares/\(dare.id)", ["status": status]) }
    }
}
