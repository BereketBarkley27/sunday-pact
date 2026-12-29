import SwiftUI

/// Your buddy, everyone in the group, and the dares between you.
struct FriendsView: View {
    let state: PactState
    let openTree: () -> Void
    @Environment(Store.self) private var store
    @State private var path: [String] = Launch.opens("buddy") ? ["buddy"] : []
    @State private var friend: Member?

    private var buddy: Person? { state.round?.people.first { $0.id == state.round?.buddy?.id } }
    private var others: [Member] { state.members.filter { $0.id != state.me.id } }

    var body: some View {
        Pages(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack {
                        Text("Friends").font(.title(24)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(state.members.count) of \(Pact.mostMembers)").font(.body(13)).foregroundStyle(Color.muted)
                            .accessibilityLabel("\(state.members.count) people, room for \(Pact.mostMembers)")
                    }
                    Columns {
                        if others.isEmpty { buddyCard.tourSpot(.friends) } else { buddyCard }
                        if !others.isEmpty { everyone.tourSpot(.friends) }
                        #if os(macOS)
                        if others.isEmpty { TreeCard(state: state, paused: false) }
                        #endif
                    } aside: {
                        #if os(macOS)
                        if others.isEmpty { together } else { TreeCard(state: state, paused: false) }
                        #endif
                        if !sent.isEmpty { dares }
                        if !state.group.stake.isEmpty { StakeCard(stake: state.group.stake) }
                        if !others.isEmpty, !state.group.full, let url = store.inviteURL { InviteButton(url: url, group: state.group.name) }
                    }
                }
                .padding(Device.isMac ? 28 : 20)
            }
            .refreshable { await store.load() }
            .background(Color.page)
        } page: { _ in
            BuddyView(state: state, openWeek: openTree).smallTitle().font(.body(15)).foregroundStyle(Color.ink)
        }
        .sheet(item: $friend) { FriendPopup(id: $0.id) }
        .onAppear { if Launch.opens("friend"), friend == nil { friend = others.first } }
    }

    @ViewBuilder private var buddyCard: some View {
        if let buddy {
            let run = state.round?.buddy?.streak ?? 0
            Button { path = ["buddy"] } label: {
                HStack(spacing: 14) {
                    Avatar(name: buddy.name, index: state.index(of: buddy.id), size: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Your buddy this week").font(.body(13)).foregroundStyle(Color.muted)
                        Text(buddy.name).font(.title(18))
                        Text(status(buddy)).font(.body(13)).foregroundStyle(buddy.posted ? Color.leaf : .muted)
                    }
                    Spacer(minLength: 0)
                    if run > 0 {
                        VStack(spacing: 2) {
                            Text("\(run)").font(.title(16)).foregroundStyle(Color.onLeaf).frame(width: 38, height: 38).background(Color.leaf, in: LeafShape()).pop(on: run)
                            Text("streak").font(.body(12)).foregroundStyle(Color.muted)
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel("Streak of \(run)")
                    }
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
                }
                .padding(18).background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
            }
            .buttonStyle(PressStyle()).arrive()
        } else if others.isEmpty {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    OpenSeat(size: 44)
                    OpenSeat(size: 52)
                    Avatar(name: state.me.name, index: 0, size: 64)
                    OpenSeat(size: 52)
                    OpenSeat(size: 44)
                }
                VStack(spacing: 4) {
                    Text("It’s better with friends").font(.title(18)).accessibilityAddTraits(.isHeader)
                    Text("You keep a promise more easily when someone is going to ask. Even one friend is enough to start.").font(.body(14)).foregroundStyle(Color.muted)
                }
                .multilineTextAlignment(.center)
                if let url = store.inviteURL { InviteButton(url: url, group: state.group.name) }
            }
            .padding(20).padding(.top, 6).frame(maxWidth: .infinity).background(Color.card, in: .rect(cornerRadius: Corner.block)).arrive()
            if !Device.isMac { together }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Buddies start on Sunday").font(.title(18))
                Text("Each Sunday you get one friend to check on, and one checks on you.").font(.body(14)).foregroundStyle(Color.muted)
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block)).arrive()
        }
    }

    private var together: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What you do together").font(.title(18)).accessibilityAddTraits(.isHeader)
            IconLine(icon: "person.2", title: "Get a buddy", text: "A new one each Sunday. You check on each other.").arrive(1)
            IconLine(icon: "heart", title: "Root for each other", text: "One \(Device.tapped) before Sunday, a cheer after.").arrive(2)
            IconLine(icon: "bolt", title: "Send a dare", text: "Something small and fun. They can say no.").arrive(3)
        }
    }

    private func status(_ buddy: Person) -> String {
        buddy.posted ? "Posted their week" : state.round?.buddy?.nudge != nil ? "You checked in" : "Hasn’t posted. Say hello?"
    }

    private var everyone: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Everyone").font(.title(18)).accessibilityAddTraits(.isHeader)
            if state.boosts.open { Text("\(Device.tap) a heart to root for someone before Sunday.").font(.body(13)).foregroundStyle(Color.muted) }
            VStack(spacing: 0) {
                ForEach(Array(others.enumerated()), id: \.element.id) { i, member in
                    VStack(spacing: 0) {
                        if i > 0 { Divider().overlay(Color.line) }
                        FriendRow(state: state, member: member) { friend = member }
                    }
                    .arrive(i + 1)
                }
            }
        }
    }

    private var sent: [Dare] { state.dares.filter { !$0.mine } }

    private var dares: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dares you sent").font(.title(18)).accessibilityAddTraits(.isHeader)
            ForEach(sent) { DareCard(dare: $0).arrive(others.count + 1) }
        }
    }
}

/// What everyone has to do when the tree doesn't bloom.
struct StakeCard: View {
    let stake: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("If the tree doesn’t bloom, you all have to").font(.body(13)).foregroundStyle(Color.muted)
            Text(stake)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
    }
}

/// One friend: how they did, and a heart to root for them.
struct FriendRow: View {
    let state: PactState
    let member: Member
    let open: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let person = state.round?.people.first { $0.id == member.id }, rooted = state.boosts.sent.contains(member.id)
        return HStack(spacing: 4) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Avatar(name: member.name, index: state.index(of: member.id), size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.name)
                        Text(member.blocked ? "Blocked" : line(member, person)).font(.body(13)).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle()).accessibilityHint("Shows more about \(member.name)")
            if state.boosts.open && !member.blocked {
                Button { Task { await store.change(.boost(member.id)) } } label: {
                    Image(systemName: rooted ? "heart.fill" : "heart").font(.system(size: 18)).foregroundStyle(rooted ? Color.leaf : .muted)
                        .symbolEffect(.bounce, value: rooted).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(rooted || store.busy).sensoryFeedback(.impact(weight: .light), trigger: rooted)
                .accessibilityLabel(rooted ? "You rooted for \(member.name)" : "Root for \(member.name)")
            } else {
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 66)
    }

    private func line(_ member: Member, _ person: Person?) -> String {
        guard let person else { return member.goals == 0 ? "Still choosing" : member.goals == 1 ? "1 resolution" : "\(member.goals) resolutions" }
        guard person.open else { return person.posted ? "Posted. Share yours to see it" : "Hasn’t posted yet" }
        return "Kept \(person.promises.filter { $0.kept == true }.count) of \(person.promises.count) \(state.boosts.open ? "last Sunday" : "this week")"
    }
}
