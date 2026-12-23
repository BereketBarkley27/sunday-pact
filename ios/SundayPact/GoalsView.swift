import SwiftUI

/// One resolution at a glance: the promise, and the last few Sundays.
struct GoalCard: View {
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
            HStack(spacing: 5) {
                ForEach(goal.year.suffix(8), id: \.sunday) { WeekLeaf(week: $0, size: 14) }
                Text(goal.summary).font(.body(13)).foregroundStyle(goal.kept > 0 ? Color.leaf : .muted).padding(.leading, goal.year.isEmpty ? 0 : 5)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.text). \(goal.paused ? "Paused" : goal.weekly). \(goal.summary)")
    }
}

/// Everything about one resolution: its year, its promise, and what to do with it.
struct GoalPage: View {
    let id: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var weekly = ""
    @State private var confirming = false
    @Environment(\.accessibilityReduceMotion) private var calm

    private var goal: Goal? { store.state?.goals.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let goal, let state = store.state {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.text).font(.title(24)).accessibilityAddTraits(.isHeader)
                        Text(advice(goal)).foregroundStyle(Color.muted)
                    }
                    YearCard(goal: goal, year: state.year)
                    MonthCard(goal: goal, today: state.today)
                    VStack(alignment: .leading, spacing: 10) {
                        Field(label: "Each week I promise", text: $weekly)
                        if changed(goal) {
                            Button("Save promise") { edit(.editGoal(id, weekly: weekly.trimmed)) }.buttonStyle(ChoiceButton(picked: true)).disabled(store.busy).transition(.opacity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Keep the words private", isOn: Binding(get: { goal.hidden }, set: { edit(.editGoal(id, hidden: $0)) })).tint(.leaf)
                        Text("Friends still see whether you kept it.").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    HStack(spacing: 8) {
                        Button(goal.paused ? "Start again" : "Pause") { edit(.editGoal(id, status: goal.paused ? "active" : "paused")) }.buttonStyle(ChoiceButton())
                        Button("Remove") { confirming = true }.buttonStyle(ChoiceButton())
                    }
                }
                .padding(20)
                .animation(calm ? nil : .snappy, value: changed(goal))
                .onChange(of: goal.weekly, initial: true) { _, new in weekly = new }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: goal == nil) { _, gone in if gone { dismiss() } }
        .confirmationDialog("Remove “\(goal?.text ?? "")”?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { edit(.editGoal(id, status: "dropped")) }
        }
    }

    private func changed(_ goal: Goal) -> Bool { weekly.trimmed != goal.weekly && !weekly.trimmed.isEmpty }

    private func advice(_ goal: Goal) -> String {
        switch goal.shape {
        case "stop": "Notice what sets it off."
        case "number": "Keep an eye on your pace."
        case "project": "Focus on the next step."
        default: "Small and steady wins."
        }
    }

    private func edit(_ change: PactChange) {
        Task { await store.change(change) }
    }
}
