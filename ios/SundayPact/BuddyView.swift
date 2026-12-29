import SwiftUI

struct BuddyView: View {
    let state: PactState
    let openWeek: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var message = "Hey, no pressure, just checking in. How did this week go? Even “it didn’t” counts as posting."

    private var buddy: Person? { state.round?.people.first { $0.id == state.round?.buddy?.id } }
    private var sent: String? { state.round?.buddy?.nudge }

    var body: some View {
        ScrollView {
            Columns(spacing: 20) {
                if let buddy {
                    about(buddy)
                } else {
                    Text("Your buddy").font(.title(24)).accessibilityAddTraits(.isHeader)
                    Text(state.members.count < 2 ? "Buddies start once a friend joins the group." : "Buddies are picked each Sunday. Yours will be here on \(Day.long(state.next)).")
                        .foregroundStyle(Color.muted)
                }
            } aside: {
                #if os(macOS)
                TreeCard(state: state, paused: false)
                if !state.group.stake.isEmpty { StakeCard(stake: state.group.stake) }
                #endif
                if let watcher = state.round?.watcher {
                    Text("\(watcher.name) is checking on you. Buddies rotate every Sunday.").font(.body(13)).foregroundStyle(Color.muted)
                }
            }
            .padding(Device.isMac ? 28 : 20).frame(maxWidth: .infinity, alignment: .leading)
            .animation(calm ? nil : Motion.settle, value: sent)
        }
        .refreshable { await store.load() }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page)
    }

    private func pairStreak(_ buddy: Person) -> some View {
        let run = state.round?.buddy?.streak ?? 0
        return HStack(spacing: 14) {
            Text("\(run)").font(.title(18)).contentTransition(.numericText())
                .frame(width: 48, height: 48).foregroundStyle(run > 0 ? Color.onLeaf : .ink)
                .background(run > 0 ? Color.leaf : .pale, in: LeafShape()).pop(on: run)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your streak with \(buddy.name)").font(.strong(15))
                Text(run == 0 ? "Both post this week to start one." : run == 1 ? "You both posted. Keep it going." : "You both posted \(run) times in a row.")
                    .font(.body(13)).foregroundStyle(Color.muted)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your streak with \(buddy.name): \(run)")
    }

    @ViewBuilder private func about(_ buddy: Person) -> some View {
        HStack(spacing: 14) {
            Avatar(name: buddy.name, index: state.members.firstIndex { $0.id == buddy.id } ?? 0, size: 56)
            VStack(alignment: .leading) {
                Text(buddy.name).font(.strong(15))
                Text("Your buddy this week").font(.body(13)).foregroundStyle(Color.muted)
            }
            Spacer()
            if let member = state.members.first(where: { $0.id == buddy.id }) { PersonMenu(member: member).padding(.trailing, -12) }
        }
        .arrive()
        pairStreak(buddy).arrive(1)
        Text(buddy.posted ? "\(buddy.name) posted their week" : sent != nil ? "Sent. Your part is done." : "\(buddy.name) hasn’t posted yet").font(.title(21)).accessibilityAddTraits(.isHeader)
        VStack(spacing: 0) {
            ForEach(Array(buddy.promises.enumerated()), id: \.offset) { i, promise in
                Divider().overlay(Color.line)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(promise.text).font(.strong(15))
                        if !promise.weekly.isEmpty { Text(promise.weekly).font(.body(13)).foregroundStyle(Color.muted) }
                    }
                    Spacer()
                    Text(promise.kept == nil ? (buddy.posted ? "Hidden" : "No update") : promise.kept == true ? "Kept" : "Not this week")
                        .font(.body(14)).foregroundStyle(promise.kept == true ? Color.leaf : .muted)
                }
                .padding(.vertical, 12).arrive(i + 2)
            }
            Divider().overlay(Color.line)
        }
        if buddy.posted {
            if sent != nil {
                HStack(spacing: 14) {
                    Image(systemName: "bubble.left.fill").foregroundStyle(Color.onLeaf).frame(width: 46, height: 46).background(Color.leaf, in: LeafShape())
                    VStack(alignment: .leading) {
                        Text("You checked in, they showed up").font(.title(16))
                        Text("That’s what a buddy is for").font(.body(14)).foregroundStyle(Color.muted)
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.card, in: .rect(cornerRadius: Corner.block))
            }
            Button("See the group’s week", action: openWeek).buttonStyle(MainButton())
        } else if let sent {
            Text(sent).padding(14).background(Color.card, in: .rect(cornerRadius: Corner.block)).frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.offset(x: 24).combined(with: .opacity))
            Text("\(buddy.name) sees this when they open the app. A text gets there faster.").font(.body(14)).foregroundStyle(Color.muted)
            ShareLink(item: sent) { Text("Text it too") }.buttonStyle(MainButton())
        } else {
            Text("You’re their buddy, so this one is yours.").foregroundStyle(Color.muted)
            Field(label: "Your message", text: $message, limit: 280, lines: 4)
            Button("Send to \(buddy.name)") { Task { await store.change(.nudge(message.trimmed)) } }
                .buttonStyle(MainButton()).disabled(message.trimmed.isEmpty || store.busy)
        }
    }
}
