import SwiftUI

/// Choosing resolutions right after joining.
struct SetupView: View {
    let state: PactState
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Your resolutions").font(.title(30))
                Text("Bring up to three. Anything counts.").foregroundStyle(Color.muted)
                GoalList(state: state)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .safeAreaInset(edge: .bottom) {
            Button("Make the pact") { store.finishedSetup = true }
                .buttonStyle(MainButton()).disabled(state.goals.isEmpty)
                .padding(20).background(.white)
        }
    }
}

struct GoalList: View {
    let state: PactState
    @Environment(Store.self) private var store
    @State private var draft = ""
    @State private var opened: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.goals) { goal in
                Divider().overlay(Color.line)
                GoalRow(goal: goal, open: opened == goal.id) {
                    withAnimation(.snappy) { opened = opened == goal.id ? nil : goal.id }
                }
            }
            if state.goals.count < 3 {
                HStack(alignment: .bottom, spacing: 8) {
                    Field(label: state.goals.isEmpty ? "Your first resolution" : "Add another", prompt: "Stop scrolling in bed", text: $draft)
                        .onSubmit(add).submitLabel(.done)
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 50, height: 50)
                            .background(Color.mist, in: .rect(cornerRadius: 12))
                    }
                    .accessibilityLabel("Add resolution").disabled(draft.trimmed.isEmpty || store.busy)
                }
                .padding(.top, 16)
            }
        }
    }

    private func add() {
        let text = draft.trimmed
        guard !text.isEmpty else { return }
        Task {
            if await store.change("POST", "/api/goals", ["text": text]) {
                draft = ""
                withAnimation(.snappy) { opened = store.state?.goals.last?.id }
            }
        }
    }
}

private struct GoalRow: View {
    let goal: Goal
    let open: Bool
    let toggle: () -> Void
    @Environment(Store.self) private var store
    @State private var weekly = ""
    @State private var confirming = false

    private var kind: String {
        switch goal.shape {
        case "stop": "Something to stop. Notice what sets it off."
        case "number": "A number. Keep an eye on your pace."
        case "project": "A project. Focus on the next step."
        default: "A habit. Small and steady wins."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.text).font(.strong(17))
                        Text(goal.paused ? "Paused" : goal.weekly).font(.body(15)).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.muted)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .multilineTextAlignment(.leading).padding(.vertical, 16).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint(open ? "Closes the details" : "Opens the details")
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    Text(kind).font(.body(14)).foregroundStyle(Color.muted)
                    Field(label: "Each week I promise", text: $weekly)
                    if weekly.trimmed != goal.weekly && !weekly.trimmed.isEmpty {
                        Button("Save promise") { edit(["weekly": weekly.trimmed]) }.buttonStyle(ChoiceButton(picked: true))
                    }
                    Toggle("Keep the words private", isOn: Binding(get: { goal.hidden }, set: { edit(["hidden": $0]) }))
                        .font(.body(15)).tint(.leaf)
                    HStack {
                        Button(goal.paused ? "Start again" : "Pause") { edit(["status": goal.paused ? "active" : "paused"]) }
                            .buttonStyle(TextLink())
                        Spacer()
                        Button("Remove") { confirming = true }.buttonStyle(TextLink(color: .muted))
                    }
                }
                .padding(14).background(Color(hex: 0xF4F8F5), in: .rect(cornerRadius: 14)).padding(.bottom, 16)
            }
        }
        .onChange(of: goal.weekly, initial: true) { _, new in weekly = new }
        .confirmationDialog("Remove “\(goal.text)”?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { edit(["status": "dropped"]) }
        }
    }

    private func edit(_ change: [String: Any]) {
        Task { await store.change("PATCH", "/api/goals/\(goal.id)", change) }
    }
}
