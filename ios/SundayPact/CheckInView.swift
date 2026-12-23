import SwiftUI

struct CheckInView: View {
    enum Plan: String, CaseIterable {
        case shrink = "Make it smaller", same = "Same again", pause = "Pause it", drop = "Drop it"
        var key: String { switch self { case .shrink: "shrink"; case .same: "same"; case .pause: "pause"; case .drop: "drop" } }
    }

    struct Answer {
        var kept: Bool?
        var plan: Plan?
        var smaller: String
        var choosing = false  // asked to change a promise after a first miss
        var ready: Bool { kept == true || (kept == false && plan != nil && (plan != .shrink || !smaller.trimmed.isEmpty)) }
    }

    let promises: [Promise]
    let others: Bool
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var answers: [Answer]
    @State private var note = ""

    init(promises: [Promise], others: Bool) {
        self.promises = promises
        self.others = others
        _answers = State(initialValue: promises.map { Answer(smaller: $0.small == $0.weekly ? "" : $0.small ?? "") })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44) }
                    .foregroundStyle(Color.ink).padding(.leading, -12).accessibilityLabel("Close")
                Text("How did it really go?").font(.title(30))
                ForEach(promises.indices, id: \.self) { i in
                    Divider().overlay(Color.line)
                    question(promises[i], $answers[i])
                }
                Divider().overlay(Color.line)
                Field(label: "One honest sentence", prompt: "What helped, or what got in the way?", text: $note, limit: 280, lines: 3)
            }
            .padding(20)
        }
        .font(.body(16)).foregroundStyle(Color.ink)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button("Post to the group", action: post).buttonStyle(MainButton()).disabled(!ready || store.busy)
                Text(!ready ? "Answer each promise to post." : others ? "Everyone’s updates unlock when you post." : "You can’t change this after you post.")
                    .font(.body(14)).foregroundStyle(Color.muted)
            }
            .padding(20).background(.white)
        }
        .sensoryFeedback(.selection, trigger: answers.map(\.kept))
        .animation(.snappy, value: answers.map(\.kept))
        .animation(.snappy, value: answers.map(\.plan))
        .animation(.snappy, value: answers.map(\.choosing))
    }

    private var ready: Bool { answers.allSatisfy(\.ready) }

    private func question(_ promise: Promise, _ answer: Binding<Answer>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(promise.text).font(.strong(17))
                Text(promise.weekly).font(.body(15)).foregroundStyle(Color.muted)
            }
            HStack(spacing: 8) {
                Button("Kept it") { answer.wrappedValue.kept = true }.buttonStyle(ChoiceButton(picked: answer.wrappedValue.kept == true))
                    .accessibilityAddTraits(answer.wrappedValue.kept == true ? .isSelected : [])
                Button("Not this week") {
                    answer.wrappedValue.kept = false
                    if (promise.misses ?? 0) == 0 && answer.wrappedValue.plan == nil { answer.wrappedValue.plan = .same }  // one miss is just a miss
                }.buttonStyle(ChoiceButton(picked: answer.wrappedValue.kept == false))
                    .accessibilityAddTraits(answer.wrappedValue.kept == false ? .isSelected : [])
            }
            if answer.wrappedValue.kept == false && (promise.misses ?? 0) == 0 && !answer.wrappedValue.choosing {
                HStack {
                    Text("It happens. Same promise next week.").font(.body(15)).foregroundStyle(Color.muted)
                    Spacer()
                    Button("Change it") { answer.wrappedValue.choosing = true }.buttonStyle(TextLink())
                }
            } else if answer.wrappedValue.kept == false {
                let run = (promise.misses ?? 0) + 1, fresh = run > 2
                VStack(alignment: .leading, spacing: 10) {
                    Text(run == 1 ? "What about next week?" : fresh ? "A few weeks in a row. How about a fresh start?" : "Two in a row. Want to make it easier?").font(.strong(15))
                    LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) {
                        ForEach(Plan.allCases, id: \.self) { plan in
                            Button(fresh && plan == .shrink ? "Start fresh" : plan.rawValue) { answer.wrappedValue.plan = plan }
                                .buttonStyle(ChoiceButton(picked: answer.wrappedValue.plan == plan, soft: true))
                                .accessibilityAddTraits(answer.wrappedValue.plan == plan ? .isSelected : [])
                        }
                    }
                    if answer.wrappedValue.plan == .shrink { Field(label: fresh ? "My new promise" : "Next week I promise", text: answer.smaller) }
                }
                .padding(14).background(Color(hex: 0xF4F8F5), in: .rect(cornerRadius: 14))
            }
        }
    }

    private func post() {
        let body = zip(promises, answers).map { promise, answer -> [String: Any] in
            var out: [String: Any] = ["entry": promise.entry ?? 0, "kept": answer.kept == true]
            if answer.kept == false, let plan = answer.plan {
                out["plan"] = plan.key
                if plan == .shrink { out["weekly"] = answer.smaller.trimmed }
            }
            return out
        }
        Task {
            if await store.change("POST", "/api/checkin", ["answers": body, "note": note.trimmed]) { dismiss() }
        }
    }
}
