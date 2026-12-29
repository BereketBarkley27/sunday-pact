import SwiftUI

/// The group's tree, how everyone's week went, and every Sunday before it.
struct TreeScreen: View {
    enum Part: String, CaseIterable { case week = "This week", past = "Past Sundays" }
    let state: PactState
    let covered: Bool  // the check-in sheet is up, or still sliding away
    @Environment(Store.self) private var store
    @State private var part = Launch.opens("past") ? Part.past : .week
    @State private var explaining = Launch.opens("tree")
    @State private var showingGroup = Launch.opens("group")
    @State private var friend: Member?
    @State private var turns = 0  // switches between the two parts, so each one makes its entrance once
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Button { showingGroup = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Day.long(state.round?.sunday ?? state.next)).font(.body(13)).foregroundStyle(Color.muted)
                            Text(state.group.name).font(.title(24)).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Faces(state: state, behind: .page)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(PressStyle()).accessibilityHint("Shows everyone in the group")
                Columns(spacing: 20) {
                    Button { explaining = true } label: { TreeCard(state: state, paused: covered) }.buttonStyle(PressStyle()).accessibilityHint("Explains how the tree grows").tourSpot(.tree)
                #if os(macOS)
                    if !state.group.stake.isEmpty { StakeCard(stake: state.group.stake) }
                    if state.round != nil { VStack(alignment: .leading, spacing: 14) { TreeLines(state: state) }.padding(.top, 4) }  // before that, the list has them
                #endif
                } aside: {
                    HStack(spacing: 8) {
                        ForEach(Part.allCases, id: \.self) { one in
                            Button(one.rawValue) { show(one) }.buttonStyle(ChoiceButton(picked: part == one, soft: true))
                                .accessibilityAddTraits(part == one ? .isSelected : [])
                        }
                    }
                    if part == .week { week } else { past }
                }
            }
            .padding(Device.isMac ? 28 : 20)
        }
        .refreshable { await store.load() }
        .background(Color.page)
        .sheet(isPresented: $explaining) { TreePopup(state: state) }
        .sheet(isPresented: $showingGroup) { GroupPage() }
        .sheet(item: $friend) { FriendPopup(id: $0.id) }
        .sensoryFeedback(.success, trigger: state.round?.bloomed == true) { _, bloomed in bloomed }
    }

    private func show(_ one: Part) {
        guard one != part else { return }
        withAnimation(calm ? nil : .easeInOut(duration: 0.25)) { (part, turns) = (one, turns + 1) }
    }

    // Under the tree

    /// Rows follow each other in the first time. Switching back only fades.
    @ViewBuilder private func enter<Row: View>(_ order: Int, @ViewBuilder _ row: () -> Row) -> some View {
        if turns == 0 { VStack(spacing: 0, content: row).arrive(order) } else { VStack(spacing: 0, content: row) }
    }

    @ViewBuilder private var week: some View {
        VStack(spacing: 0) {
            if let round = state.round, !round.people.isEmpty {
                ForEach(Array(ordered(round).enumerated()), id: \.element.id) { i, person in
                    enter(i) {
                        Divider().overlay(Color.line)
                        FeedRow(person: person, member: person.mine ? nil : state.members.first { $0.id == person.id },
                                index: state.index(of: person.id), canDare: state.canDare(person.id),
                                openFriend: { friend = state.members.first { $0.id == person.id } })
                    }
                }
            } else {
                ForEach(Array(state.members.enumerated()), id: \.element.id) { i, member in
                    enter(i) {
                        Divider().overlay(Color.line)
                        HStack(spacing: 12) {
                            Avatar(name: member.name, index: state.index(of: member.id))
                            Text(member.id == state.me.id ? "You" : member.name)
                            Spacer()
                            Text(member.goals == 0 ? "Still choosing" : member.goals == 1 ? "1 resolution" : "\(member.goals) resolutions")
                                .font(.body(13)).foregroundStyle(Color.muted)
                        }
                        .padding(.vertical, 12)
                    }
                }
                if !state.group.full, let url = store.inviteURL {
                    enter(state.members.count) {
                        Divider().overlay(Color.line)
                        ShareLink(item: url, message: InviteButton.message(state.group.name)) {
                            HStack(spacing: 12) {
                                OpenSeat()
                                Text("Invite a friend")
                                Spacer()
                                Text("Room for \(Pact.mostMembers - state.members.count) more").font(.body(13)).foregroundStyle(Color.muted)
                            }
                            .padding(.vertical, 12).contentShape(.rect)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                VStack(alignment: .leading, spacing: 16) {
                    Text("How it grows").font(.title(18)).accessibilityAddTraits(.isHeader)
                    TreeLines(state: state)
                }
                .padding(.top, 20)
            }
        }
    }

    private func ordered(_ round: Round) -> [Person] {
        round.people.filter(\.mine) + round.people.filter { !$0.mine && $0.posted } + round.people.filter { !$0.mine && !$0.posted }
    }

    private var days: String {
        let left = Day.between(state.today, state.round?.sunday ?? state.next)
        return left <= 0 ? "Today" : left == 1 ? "Tomorrow" : "In \(left) days"
    }

    @ViewBuilder private var past: some View {
        let run = state.streak.reversed().prefix { $0.bloom }.count, blooms = state.streak.filter(\.bloom).count
        if state.streak.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your story starts \(Day.short(state.round?.sunday ?? state.next))").font(.title(18)).accessibilityAddTraits(.isHeader)
                    Text("Every Sunday lands here once it’s decided, with how many promises you all kept and whether the tree bloomed.").font(.body(14)).foregroundStyle(Color.muted)
                }
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        Divider().overlay(Color.line)
                        HStack(spacing: 14) {
                            LeafShape().fill(Color.well).frame(width: 36, height: 36)
                            Text(Day.short(Pact.shift(state.round?.sunday ?? state.next, by: 7 * i))).foregroundStyle(Color.muted)
                            Spacer()
                            if i == 0 { Text(days).font(.body(13)).foregroundStyle(Color.muted) }
                        }
                        .padding(.vertical, 12).opacity(1 - Double(i) * 0.3).accessibilityElement(children: .combine)
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                Stat(value: "\(blooms)", label: blooms == 1 ? "bloom" : "blooms", counts: turns < 2)
                Stat(value: "\(run)", label: "in a row now", counts: turns < 2)
                Stat(value: "\(state.streak.map(\.kept).reduce(0, +))", label: "leaves grown", counts: turns < 2)
            }
            VStack(spacing: 0) {
                ForEach(state.streak.reversed(), id: \.sunday) { one in
                    Divider().overlay(Color.line)
                    HStack(spacing: 14) {
                        Image(systemName: one.bloom ? "camera.macro" : "leaf").font(.system(size: 14)).foregroundStyle(one.bloom ? Color.onLeaf : .muted)
                            .frame(width: 36, height: 36).background(one.bloom ? Color.leaf : .well, in: LeafShape()).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Day.short(one.sunday))
                            Text(one.bloom ? "In bloom" : "Not this time").font(.body(13)).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Text("\(one.kept) of \(one.total)").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    .padding(.vertical, 12).accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// How far the tree is from blooming. The notch is the target.
private struct TargetBar: View {
    let kept, target, total: Int
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        GeometryReader { space in
            let unit = space.size.width / CGFloat(max(total, 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.pale)
                Capsule().fill(Color.leaf).frame(width: unit * CGFloat(calm ? kept : shown))
                Rectangle().fill(Color.card).frame(width: 3).offset(x: unit * CGFloat(target) - 1.5)
            }
        }
        .frame(height: 8).accessibilityHidden(true)
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { shown = kept } }
        .onChange(of: kept) { _, new in withAnimation(.easeOut(duration: 0.4)) { shown = new } }
    }
}

/// One number and what it counts.
struct Stat: View {
    let value, label: String
    var counts = true  // counts up to a whole number when it first shows

    var body: some View {
        VStack(spacing: 2) {
            Group {
                if counts, let number = Int(value) { CountUp(value: number) } else { Text(value).monospacedDigit() }
            }
            .font(.title(20)).foregroundStyle(Color.leaf)
            Text(label).font(.body(12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 44).padding(.vertical, 12).padding(.horizontal, 6)
        .background(Color.card, in: .rect(cornerRadius: Corner.block)).accessibilityElement(children: .combine)
    }
}

struct FeedRow: View {
    let person: Person
    let member: Member?  // nil for me, and for people who left
    let index: Int
    let canDare: Bool
    let openFriend: () -> Void
    @Environment(Store.self) private var store
    @State private var replying = false
    @State private var daring = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar(name: person.name, index: index).onTapGesture { if known { openFriend() } }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button(action: openFriend) {
                        HStack {
                            Text(person.mine ? "You" : person.name).font(.body(15))
                            Spacer()
                            Text(status).font(.body(13)).foregroundStyle(person.posted ? Color.leaf : .muted)
                        }
                        .frame(minHeight: person.open ? 24 : 40).contentShape(.rect)
                    }
                    .buttonStyle(.plain).disabled(!known).accessibilityHint("Shows more about \(person.mine ? "you" : person.name)")
                    if let member, person.open { PersonMenu(member: member).frame(height: 24).padding(.trailing, -12) }
                }
                .frame(minHeight: person.open ? 24 : 40)  // a closed row lines up with the middle of the avatar
                if person.open { opened }
            }
        }
        .padding(.vertical, 14)
        .sheet(isPresented: $replying) { ReplyPopup(post: person.post, name: person.mine ? nil : person.name) }
        .sheet(isPresented: $daring) { DarePopup(id: person.id) }
    }

    private var known: Bool { member != nil || person.mine }  // people who left have no page

    private var status: String {
        guard person.open else { return person.posted ? "Posted" : "Not posted yet" }
        return "\(person.promises.filter { $0.kept == true }.count) of \(person.promises.count) kept"
    }

    @ViewBuilder private var opened: some View {
        PromiseLines(promises: person.promises)
        if let note = person.note, !note.isEmpty { Text(note).font(.body(14)).foregroundStyle(Color.muted) }
        ForEach(Array((person.replies ?? []).enumerated()), id: \.offset) { _, reply in
            (Text(reply.who).font(.strong(13)) + Text("  " + reply.text).font(.body(13)))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.card, in: .rect(cornerRadius: Corner.block))
        }
        if member?.blocked == true {
            Text("Blocked. You won’t see each other’s words.").font(.body(13)).foregroundStyle(Color.muted)
        } else {
            actions
        }
    }

    private var actions: some View {
        HStack(spacing: 20) {
            if person.mine {
                if let cheers = person.cheers, !cheers.isEmpty {
                    Label("\(cheers.formatted()) cheered you", systemImage: "heart.fill").font(.strong(13)).foregroundStyle(Color.leaf)
                }
            } else {
                Button { Task { await store.change(.cheer(post: person.post, on: person.cheered != true)) } } label: {
                    Label(cheerText, systemImage: person.cheered == true ? "heart.fill" : "heart")
                        .symbolEffect(.bounce, value: person.cheered)
                }
                .buttonStyle(TextLink(color: person.cheered == true ? .leaf : .muted))
                .sensoryFeedback(.impact(weight: .light), trigger: person.cheered == true)
            }
            Button("Reply") { replying = true }.buttonStyle(TextLink(color: .muted))
            if canDare { Button("Dare") { daring = true }.buttonStyle(TextLink(color: .muted)) }
        }
    }

    private var cheerText: String {
        let n = person.cheers?.count ?? 0
        return n == 0 ? "Cheer" : n == 1 ? "1 cheer" : "\(n) cheers"
    }
}

/// The tree this week, and how close it is to blooming.
struct TreeCard: View {
    let state: PactState
    let paused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TreeView(leaves: leaves, bloomed: state.round?.bloomed ?? false, paused: paused,
                     bloomID: state.round.map { "\(state.me.id) \($0.sunday)" }).padding(.bottom, 8)
            Text(headline).font(.title(20))
            Text(detail).font(.body(14)).foregroundStyle(Color.muted)
            if let round = state.round, round.unlocked { TargetBar(kept: round.kept ?? 0, target: round.target, total: round.total).padding(.top, 10) }
        }
        .multilineTextAlignment(.leading)
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block))
    }

    private var leaves: [Leaf] {
        if let round = state.round {
            return round.people.flatMap { p in p.promises.map { Leaf(letter: letter(p.id, p.name), kept: $0.kept == true) } }
        }
        return state.members.flatMap { m in (0..<m.goals).map { _ in Leaf(letter: letter(m.id, m.name), kept: false) } }
    }

    private func letter(_ id: String, _ name: String) -> String {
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
}
