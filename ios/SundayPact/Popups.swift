import SwiftUI

/// A small card that slides up, only as tall as what is in it.
struct Popup<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 300

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(.horizontal, 24).padding(.top, 32).padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                    Task { height = new }  // a change made while the sheet is still arriving is ignored
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .font(.body(15)).foregroundStyle(Color.ink)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(Color.page)
    }
}

/// Lets pictures and tests open a pop-up at launch: `-open tree`
enum Launch {
    static func opens(_ name: String) -> Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "open") == name
        #else
        false
        #endif
    }
}

/// What the tree means, for anyone who taps it.
struct TreePopup: View {
    let state: PactState

    var body: some View {
        Popup {
            Text("How your tree grows").font(.title(21)).accessibilityAddTraits(.isHeader)
            line("leaf.fill", "Every promise is a leaf", "It fills in when someone keeps theirs.")
            line("eye.slash", "Results stay hidden", "You see everyone’s week once you post yours.")
            line("camera.macro", "Enough leaves and it blooms", target)
        }
    }

    private var target: String {
        guard let round = state.round else { return "Your first check in is \(Day.long(state.next))." }
        return "This week you need \(round.target) of \(round.total)."
    }

    private func line(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(Color.leaf)
                .frame(width: 42, height: 42).background(Color.card, in: LeafShape()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text).font(.body(13)).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BadgePopup: View {
    let badge: Badge
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Popup {
            VStack(spacing: 6) {
                BadgeIcon(badge: badge, size: 84).padding(.bottom, 10)
                Text(badge.name).font(.title(21))
                Text(badge.earned ? badge.done : "\(badge.how) to earn this one.").foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            Button("Done") { dismiss() }.buttonStyle(ChoiceButton())
        }
    }
}

struct BadgeIcon: View {
    let badge: Badge
    var size: CGFloat = 48

    var body: some View {
        Image(systemName: badge.icon).font(.system(size: size * 0.38)).frame(width: size, height: size)
            .foregroundStyle(badge.earned ? Color.onLeaf : .muted)
            .background(badge.earned ? Color.leaf : .well, in: LeafShape())
            .accessibilityHidden(true)
    }
}

/// One friend: how their week stands, and ways to cheer them on.
struct FriendPopup: View {
    let id: Int
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var daring = false

    var body: some View {
        Popup {
            if let state = store.state, let member = state.members.first(where: { $0.id == id }) {
                let person = state.round?.people.first { $0.id == id }, mine = id == state.me.id
                HStack(spacing: 14) {
                    Avatar(name: member.name, index: state.index(of: id), size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.name).font(.title(21)).accessibilityAddTraits(.isHeader)
                        Text(member.goals == 1 ? "1 resolution" : "\(member.goals) resolutions").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    if !mine { PersonMenu(member: member, canRemove: state.me.creator).padding(.trailing, -12) }
                }
                VStack(alignment: .leading, spacing: 10) {
                    if member.blocked {
                        Text("Blocked. You won’t see each other’s words.").foregroundStyle(Color.muted)
                    } else if let person, person.open {
                        Text("This week").font(.body(13)).foregroundStyle(Color.muted)
                        PromiseLines(promises: person.promises)
                    } else {
                        Text(status(person, mine: mine)).foregroundStyle(Color.muted)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 18))
                if !mine && !member.blocked { actions(state, member) }
            }
        }
        .onChange(of: store.state?.members.contains { $0.id == id }) { _, here in if here != true { dismiss() } }
        .sheet(isPresented: $daring) { DarePopup(id: id) }
    }

    private func status(_ person: Person?, mine: Bool) -> String {
        guard let person else { return "Their first check in is still to come." }
        if mine { return "You haven’t posted yet." }
        return person.posted ? "Posted. Share your week to see how it went." : "Hasn’t posted yet."
    }

    @ViewBuilder private func actions(_ state: PactState, _ member: Member) -> some View {
        let sent = state.boosts.sent.contains(id)
        if state.boosts.open || state.canDare(id) {
            HStack(spacing: 8) {
                if state.boosts.open {
                    Button { Task { await store.change("POST", "/api/boost", ["to": id]) } } label: {
                        Label(sent ? "Sent" : "Root for \(member.name)", systemImage: sent ? "heart.fill" : "heart").lineLimit(1)
                    }
                    .buttonStyle(ChoiceButton(picked: !sent)).disabled(sent || store.busy)
                    .sensoryFeedback(.impact(weight: .light), trigger: sent)
                }
                if state.canDare(id) { Button("Send a dare") { daring = true }.buttonStyle(ChoiceButton()) }
            }
        }
    }
}

struct PromiseLines: View {
    let promises: [Promise]

    var body: some View {
        ForEach(Array(promises.enumerated()), id: \.offset) { _, promise in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                LeafShape().fill(promise.kept == true ? Color.leaf : .pale).frame(width: 11, height: 11)
                Text(promise.text).font(.body(14))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(promise.text), \(promise.kept == true ? "kept" : promise.kept == false ? "missed" : "hidden")")
        }
    }
}

struct DarePopup: View {
    let id: Int
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    private static let ideas = ["Finish one promise before Wednesday", "Do it first thing tomorrow", "Send the group a photo of it done"]

    var body: some View {
        let name = store.state?.members.first { $0.id == id }?.name ?? "your friend"
        Popup {
            Text("Dare \(name)").font(.title(21)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 8) {
                ForEach(Self.ideas, id: \.self) { idea in
                    Button { text = idea } label: {
                        HStack {
                            Text(idea).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            if text == idea { Image(systemName: "checkmark").font(.system(size: 13)).foregroundStyle(Color.leaf) }
                        }
                        .font(.body(14)).padding(.horizontal, 14).frame(minHeight: 46)
                        .background(Color.card, in: .rect(cornerRadius: 12)).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(text == idea ? .isSelected : [])
                }
            }
            Field(label: "Or write your own", text: $text, limit: 120, lines: 2)
            Button("Send the dare") {
                Task { if await store.change("POST", "/api/dares", ["to": id, "text": text.trimmed]) { dismiss() } }
            }
            .buttonStyle(MainButton()).disabled(text.trimmed.isEmpty || store.busy)
        }
    }
}

struct ReplyPopup: View {
    let post: Int
    let name: String?  // nil when it is my own post
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var writing: Bool

    var body: some View {
        Popup {
            Text(name.map { "Reply to \($0)" } ?? "Add a reply").font(.title(21)).accessibilityAddTraits(.isHeader)
            Field(label: "Everyone in the group can read this", text: $text, limit: 200, lines: 3).focused($writing)
            Button("Send") {
                Task { if await store.change("POST", "/api/reply", ["post": post, "text": text.trimmed]) { dismiss() } }
            }
            .buttonStyle(MainButton()).disabled(text.trimmed.isEmpty || store.busy)
        }
        .onAppear { writing = true }
    }
}

struct NewGoalPopup: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var weekly = ""

    var body: some View {
        Popup {
            Text("New resolution").font(.title(21)).accessibilityAddTraits(.isHeader)
            Field(label: "This year I want to", prompt: "Stop scrolling in bed", text: $text)
            Field(label: "Each week I promise", prompt: "Leave my phone in the kitchen", text: $weekly)
            Button("Add it") {
                var body = ["text": text.trimmed]
                if !weekly.trimmed.isEmpty { body["weekly"] = weekly.trimmed }
                Task { if await store.change("POST", "/api/goals", body) { dismiss() } }
            }
            .buttonStyle(MainButton()).disabled(text.trimmed.isEmpty || store.busy)
        }
    }
}

/// Everyone in the group, what is at stake, and the invite.
struct GroupPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var friend: Member?

    var body: some View {
        ScrollView {
            if let state = store.state {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        Text(state.group.name).font(.title(24)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        CloseButton { dismiss() }
                    }
                    if !state.group.stake.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("If you miss your target").font(.body(13)).foregroundStyle(Color.muted)
                            Text(state.group.stake)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 18))
                    }
                    VStack(spacing: 0) {
                        ForEach(state.members) { member in
                            Button { friend = member } label: { row(member, state) }.buttonStyle(.plain)
                        }
                    }
                    if !state.group.full, let url = store.inviteURL {
                        ShareLink(item: url, message: Text("Join \(state.group.name) on Sunday Pact")) { Text("Invite friends") }.buttonStyle(MainButton())
                    }
                }
                .padding(20)
            }
        }
        .font(.body(15)).foregroundStyle(Color.ink)
        .background(Color.page)
        .presentationCornerRadius(28)
        .sheet(item: $friend) { FriendPopup(id: $0.id) }
    }

    private func row(_ member: Member, _ state: PactState) -> some View {
        let person = state.round?.people.first { $0.id == member.id }
        return HStack(spacing: 12) {
            Avatar(name: member.name, index: state.index(of: member.id))
            Text(member.id == state.me.id ? "\(member.name) (you)" : member.name)
            Spacer()
            Text(member.blocked ? "Blocked" : person.map { $0.posted ? "Posted" : "Not yet" } ?? "").font(.body(13)).foregroundStyle(Color.muted)
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
        }
        .frame(minHeight: 60).contentShape(.rect)
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.muted)
                .frame(width: 32, height: 32).background(Color.well, in: .circle).frame(width: 44, height: 44).contentShape(.rect)
        }
        .padding(.trailing, -6).accessibilityLabel("Close")
    }
}
