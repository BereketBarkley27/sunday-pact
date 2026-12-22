import SwiftUI

struct MeView: View {
    let state: PactState
    @Environment(Store.self) private var store
    @State private var reminding = false
    @State private var remindAt = Reminder.time
    @State private var denied = false
    @State private var leaving = false
    @State private var removing: Member?

    private struct Badge: Identifiable {
        let name, how, icon: String
        let earned: Bool
        var id: String { name }
    }

    private var badges: [Badge] {
        let b = state.badges
        return [
            Badge(name: "First leaf", how: "Keep a promise", icon: "leaf", earned: b.leaf),
            Badge(name: "Honest miss", how: "Own up to a miss", icon: "checkmark", earned: b.honest),
            Badge(name: "Good buddy", how: "Bring a friend back", icon: "bubble.left", earned: b.buddy),
            Badge(name: "Daredevil", how: "Finish a dare", icon: "bolt", earned: b.dare),
            Badge(name: "Comeback", how: "Return after a quiet week", icon: "arrow.counterclockwise", earned: b.back),
            Badge(name: "Steady", how: "Post four Sundays in a row", icon: "calendar", earned: b.steady),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your resolutions").font(.title(30))
                    GoalList(state: state)
                }
                badgeGrid
                group
            }
            .padding(20)
        }
        .refreshable { await store.load() }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .task { reminding = await Reminder.isOn() }
        .alert("Notifications are off", isPresented: $denied) { Button("OK") {} } message: {
            Text("Turn them on for Sunday Pact in the Settings app, then try again.")
        }
        .confirmationDialog("Leave \(state.group.name)?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave and delete my data", role: .destructive) { Task { await store.leave() } }
        } message: {
            Text("This deletes your resolutions, notes and replies. It can’t be undone.")
        }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { member in
            Button("Remove and delete their data", role: .destructive) {
                Task { await store.change("DELETE", "/api/members/\(member.id)") }
            }
        }
    }

    private var badgeGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Badges").font(.title(22))
                Spacer()
                Text("\(badges.filter(\.earned).count) of \(badges.count) earned").font(.body(14)).foregroundStyle(Color.muted)
            }
            LazyVGrid(columns: [GridItem(spacing: 10), GridItem()], spacing: 10) {
                ForEach(badges) { badge in
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: badge.icon).font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                            .foregroundStyle(badge.earned ? Color.white : Color(hex: 0x6C7D73))
                            .background(badge.earned ? Color.leaf : .clear, in: LeafShape())
                            .overlay { LeafShape().strokeBorder(badge.earned ? Color.leaf : Color(hex: 0xA9B9B0), lineWidth: 2) }
                        Text(badge.name).font(.strong(16))
                        Text(badge.how).font(.body(14)).foregroundStyle(Color.muted)
                        Spacer(minLength: 0)
                    }
                    .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(badge.earned ? Color.mist : Color(hex: 0xF6F8F7), in: .rect(cornerRadius: 18))
                    .accessibilityElement(children: .combine).accessibilityValue(badge.earned ? "Earned" : "Not earned yet")
                }
            }
        }
    }

    private var group: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(state.group.name).font(.title(22))
            Toggle(reminding ? "Remind me on Sundays" : "Remind me Sundays at \(remindAt.formatted(date: .omitted, time: .shortened))", isOn: Binding(get: { reminding }, set: setReminder)).tint(.leaf)
            if reminding {
                DatePicker("Reminder time", selection: $remindAt, displayedComponents: .hourAndMinute)
                    .onChange(of: remindAt) { _, new in
                        Reminder.time = new
                        setReminder(true)
                    }
            }
            ForEach(state.members) { member in
                Divider().overlay(Color.line)
                HStack(spacing: 12) {
                    Avatar(name: member.name, index: state.members.firstIndex { $0.id == member.id } ?? 0, size: 36)
                    Text(member.id == state.me.id ? "\(member.name) (you)" : member.name)
                    Spacer()
                    if state.me.creator && member.id != state.me.id {
                        Button("Remove") { removing = member }.buttonStyle(TextLink(color: .muted)).accessibilityLabel("Remove \(member.name)")
                    }
                }
                .frame(minHeight: 44)
            }
            if !state.group.full, let url = store.inviteURL {
                ShareLink(item: url, message: Text("Join \(state.group.name) on Sunday Pact")) { Text("Invite friends") }.buttonStyle(MainButton())
            }
            Button("Leave group and delete my data") { leaving = true }.buttonStyle(TextLink(color: .muted)).frame(maxWidth: .infinity)
        }
    }

    private func setReminder(_ on: Bool) {
        guard on else { reminding = false; return Reminder.turnOff() }
        Task {
            reminding = await Reminder.turnOn()
            denied = !reminding
        }
    }
}
