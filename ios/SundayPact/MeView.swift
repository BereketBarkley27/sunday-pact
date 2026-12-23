import SwiftUI

struct MeView: View {
    let state: PactState
    @Environment(Store.self) private var store
    @State private var reminding = false
    @State private var remindAt = Reminder.time
    @State private var midweek = Reminder.midweek
    @State private var denied = false
    @State private var leaving = false

    private var badges: [Badge] { state.badges.all }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your resolutions").font(.title(30))
                    GoalList(state: state)
                }
                if !state.goals.isEmpty { YearView(state: state) }
                badgeGrid
                reminders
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

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reminders").font(.title(22))
            Toggle(reminding ? "Remind me on Sundays" : "Remind me Sundays at \(remindAt.formatted(date: .omitted, time: .shortened))", isOn: Binding(get: { reminding }, set: setReminder)).tint(.leaf)
            if reminding {
                DatePicker("Reminder time", selection: $remindAt, displayedComponents: .hourAndMinute)
                    .onChange(of: remindAt) { _, new in
                        Reminder.time = new
                    }
                Toggle("A nudge on Wednesdays too", isOn: $midweek).tint(.leaf)
                    .onChange(of: midweek) { _, new in Reminder.midweek = new }
                Text("If you haven’t posted by Monday, you get one more. If you go quiet, so do we.").font(.body(14)).foregroundStyle(Color.muted)
            }
        }
    }

    private var group: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(state.group.name).font(.title(22))
            ForEach(state.members) { member in
                Divider().overlay(Color.line)
                HStack(spacing: 12) {
                    Avatar(name: member.name, index: state.members.firstIndex { $0.id == member.id } ?? 0, size: 36)
                    Text(member.id == state.me.id ? "\(member.name) (you)" : member.name)
                    Spacer()
                    if member.blocked { Text("Blocked").font(.body(14)).foregroundStyle(Color.muted) }
                    if member.id != state.me.id { PersonMenu(member: member, canRemove: state.me.creator).padding(.trailing, -12) }
                }
                .frame(minHeight: 44)
            }
            if !state.group.full, let url = store.inviteURL {
                ShareLink(item: url, message: Text("Join \(state.group.name) on Sunday Pact")) { Text("Invite friends") }.buttonStyle(MainButton())
            }
            Button("Leave group and delete my data") { leaving = true }.buttonStyle(TextLink(color: .muted)).frame(maxWidth: .infinity)
            PolicyLinks().frame(maxWidth: .infinity)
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
