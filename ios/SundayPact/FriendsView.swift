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
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack {
                        Text("Friends").font(.title(24)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(state.members.count) of \(Pact.mostMembers)").font(.body(13)).foregroundStyle(Color.muted)
                            .accessibilityLabel("\(state.members.count) people, room for \(Pact.mostMembers)")
                    }
                    buddyCard
                    if !others.isEmpty { everyone }
                    if !sent.isEmpty { dares }
                    if !state.group.stake.isEmpty { stake }
                    if !state.group.full, let url = store.inviteURL { InviteButton(url: url, group: state.group.name) }
                }
                .padding(20)
            }
            .refreshable { await store.load() }
            .background(Color.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { _ in
                BuddyView(state: state, openWeek: openTree).navigationBarTitleDisplayMode(.inline).font(.body(15)).foregroundStyle(Color.ink)
            }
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
                            Text("\(run)").font(.title(16)).foregroundStyle(Color.onLeaf).frame(width: 38, height: 38).background(Color.leaf, in: LeafShape())
                            Text("streak").font(.body(12)).foregroundStyle(Color.muted)
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel("Streak of \(run)")
                    }
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
                }
                .padding(18).background(Color.card, in: .rect(cornerRadius: 24)).contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(others.isEmpty ? "It’s better with friends" : "Buddies start on Sunday").font(.title(18))
                Text(others.isEmpty ? "Invite up to nine. Each Sunday, everyone gets one person to check on."
                     : "Each Sunday you get one friend to check on, and one checks on you.").font(.body(14)).foregroundStyle(Color.muted)
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 24))
        }
    }

    private func status(_ buddy: Person) -> String {
        buddy.posted ? "Posted their week" : state.round?.buddy?.nudge != nil ? "You checked in" : "Hasn’t posted. Say hello?"
    }

    private var everyone: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Everyone").font(.title(18)).accessibilityAddTraits(.isHeader)
            if state.boosts.open { Text("Tap a heart to root for someone before Sunday.").font(.body(13)).foregroundStyle(Color.muted) }
            VStack(spacing: 0) {
                ForEach(Array(others.enumerated()), id: \.element.id) { i, member in
                    if i > 0 { Divider().overlay(Color.line) }
                    row(member)
                }
            }
        }
    }

    private func row(_ member: Member) -> some View {
        let person = state.round?.people.first { $0.id == member.id }, rooted = state.boosts.sent.contains(member.id)
        return HStack(spacing: 4) {
            Button { friend = member } label: {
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
            .buttonStyle(.plain).accessibilityHint("Shows more about \(member.name)")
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

    private var sent: [Dare] { state.dares.filter { !$0.mine } }

    private var dares: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dares you sent").font(.title(18)).accessibilityAddTraits(.isHeader)
            ForEach(sent) { DareCard(dare: $0) }
        }
    }

    private var stake: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("If the tree doesn’t bloom, you all have to").font(.body(13)).foregroundStyle(Color.muted)
            Text(state.group.stake)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: 18))
    }
}
