import SwiftUI

/// One resolution at a glance: the promise, and the last few Sundays.
struct GoalCard: View {
    @AppStorage(GoalPlans.place) private var stored = Data()
    let goal: Goal
    let year: Int
    let today: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.text)
                    Text(goal.paused ? "Paused" : goal.weekly).font(.body(13)).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted).padding(.top, 5)
            }
            .multilineTextAlignment(.leading)
            if why.isEmpty {
                Text("Fill in your goal card").font(.body(13)).foregroundStyle(Color.leaf)
            } else {
                Text("Why: \(why)").font(.body(13)).multilineTextAlignment(.leading)
            }
            HStack(spacing: 5) {
                ForEach(goal.year.suffix(8), id: \.sunday) { WeekLeaf(week: $0, size: 14) }
                Text(goal.summary).font(.body(13)).foregroundStyle(goal.kept > 0 ? Color.leaf : .muted).padding(.leading, goal.year.isEmpty ? 0 : 5)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.text). \(goal.paused ? "Paused" : goal.weekly). \(why.isEmpty ? "Your goal card is empty" : "Why: \(why)"). \(goal.summary)")
    }

    private var why: String { GoalPlans(stored)[goal.id].why }
}

/// Everything about one resolution: its card, the steps from the year to today, how it has gone, and what to do with it.
struct GoalPage: View {
    let id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.leavePage) private var leavePage
    @State private var confirming = false
    @AppStorage(GoalPlans.place) private var stored = Data()

    private var goal: Goal? { store.state?.goals.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let goal, let state = store.state {
                Columns {
                    PlanStem(goal: goal, year: state.year, today: state.today)
                } aside: {
                    VStack(alignment: .leading, spacing: 12) {
                        YearCard(goal: goal, year: state.year)
                        MonthCard(goal: goal, today: state.today)
                        PrivateToggle(isOn: Binding(get: { goal.hidden }, set: { edit(.editGoal(id, hidden: $0)) }))
                        HStack(spacing: 12) {
                            Button(goal.paused ? "Start again" : "Pause") { edit(.editGoal(id, status: goal.paused ? "active" : "paused")) }.buttonStyle(ChoiceButton())
                            Button("Remove") { confirming = true }.buttonStyle(ChoiceButton())
                        }
                    }
                }
                .padding(Device.isMac ? 28 : 20)
            }
        }
        .background(Color.page)
        .smallTitle()
        .onChange(of: goal == nil) { _, gone in if gone { leavePage?() ?? dismiss() } }
        .confirmationDialog("Remove “\(goal?.text ?? "")”?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task { if await store.change(.editGoal(id, status: "dropped")) { stored = GoalPlans(stored).without(id) } }  // the reasons go with it
            }
        }
    }

    private func edit(_ change: PactChange) {
        Task { await store.change(change) }
    }
}

/// Keeps what a resolution says from friends. They still see how it goes.
struct PrivateToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $isOn) { Text("Keep the words private").frame(maxWidth: .infinity, alignment: .leading) }.tint(.leaf)
            Text("Friends still see whether you kept it.").font(.body(13)).foregroundStyle(Color.muted)
        }
        .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block))
    }
}
