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
    @AppStorage(DayMarks.place) private var saved = Data()
    @State private var answers: [Answer]
    @State private var note = ""
    @State private var posted = false

    init(promises: [Promise], others: Bool) {
        self.promises = promises
        self.others = others
        _answers = State(initialValue: promises.map { Answer(smaller: $0.small == $0.weekly ? "" : $0.small ?? "") })
    }

    var body: some View {
        if posted {
            PostedPage(kept: answers.filter { $0.kept == true }.count, of: answers.count, others: others) { dismiss() }
                .transition(.opacity)
        } else {
            form
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("How did it really go?").font(.title(24)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton { dismiss() }
                }
                ForEach(promises.indices, id: \.self) { i in
                    Divider().overlay(Color.line)
                    question(promises[i], $answers[i]).arrive(i + 1)
                }
                Divider().overlay(Color.line)
                Field(label: "One honest sentence", prompt: "What helped, or what got in the way?", text: $note, limit: 280, lines: 3)
            }
            .padding(20)
        }
        .font(.body(15)).foregroundStyle(Color.ink)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button("Post to the group", action: post).buttonStyle(MainButton()).disabled(!ready || store.busy)
                Text(!ready ? "Answer each promise to post." : others ? "Everyone’s updates unlock when you post." : "You can’t change this after you post.")
                    .font(.body(13)).foregroundStyle(Color.muted)
            }
            .padding(20).background(Color.page)
        }
        .sensoryFeedback(.selection, trigger: answers.map(\.kept))
        .animation(.snappy, value: answers.map(\.kept))
        .animation(.snappy, value: answers.map(\.plan))
        .animation(.snappy, value: answers.map(\.choosing))
    }

    private func marked(_ promise: Promise) -> Int {
        guard let goal = promise.entry, let sunday = store.state?.round?.sunday else { return 0 }
        return DayMarks(saved).count(goal, week: sunday)
    }

    private func tally(_ promise: Promise) -> String {
        let days = marked(promise)
        guard let target = DayMarks.target(of: promise.weekly), target > 1 else { return "You marked \(days) \(days == 1 ? "day" : "days")" }
        return days >= target ? "You marked \(days) days, and promised \(target)" : "You marked \(days) of \(target) days"
    }

    private var ready: Bool { answers.allSatisfy(\.ready) }

    private func question(_ promise: Promise, _ answer: Binding<Answer>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(promise.text).font(.strong(15))
                Text(promise.weekly).font(.body(14)).foregroundStyle(Color.muted)
                if marked(promise) > 0 { Text(tally(promise)).font(.body(13)).foregroundStyle(Color.leaf) }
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
                    Text("It happens. Same promise next week.").font(.body(14)).foregroundStyle(Color.muted)
                    Spacer()
                    Button("Change it") { answer.wrappedValue.choosing = true }.buttonStyle(TextLink())
                }
            } else if answer.wrappedValue.kept == false {
                let run = (promise.misses ?? 0) + 1, fresh = run > 2
                VStack(alignment: .leading, spacing: 10) {
                    Text(run == 1 ? "What about next week?" : fresh ? "A few weeks in a row. How about a fresh start?" : "Two in a row. Want to make it easier?").font(.strong(14))
                    LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) {
                        ForEach(Plan.allCases, id: \.self) { plan in
                            Button(fresh && plan == .shrink ? "Start fresh" : plan.rawValue) { answer.wrappedValue.plan = plan }
                                .buttonStyle(ChoiceButton(picked: answer.wrappedValue.plan == plan, soft: true))
                                .accessibilityAddTraits(answer.wrappedValue.plan == plan ? .isSelected : [])
                        }
                    }
                    if answer.wrappedValue.plan == .shrink { Field(label: fresh ? "My new promise" : "Next week I promise", text: answer.smaller) }
                }
                .padding(.top, 4)
            }
        }
    }

    private func post() {
        let sent = zip(promises, answers).map { promise, answer in
            PactChange.Answer(goal: promise.entry ?? "", kept: answer.kept == true, plan: answer.kept == false ? answer.plan?.key : nil,
                              weekly: answer.plan == .shrink ? answer.smaller.trimmed : nil)
        }
        Task {
            if await store.change(.checkIn(sent, note: note.trimmed)) { withAnimation(.easeOut(duration: 0.3)) { posted = true } }
        }
    }
}

/// Right after posting: the leaves you just grew, before the group's tree comes back.
private struct PostedPage: View {
    let kept, of: Int
    let others: Bool
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            HStack(spacing: 12) {
                ForEach(0..<of, id: \.self) { i in
                    LeafShape().fill(i < kept ? Color.leaf : .pale).frame(width: 60, height: 60)
                        .scaleEffect(grown || calm ? 1 : 0.1, anchor: .bottomLeading)
                        .rotationEffect(.degrees(grown || calm ? 0 : -40), anchor: .bottomLeading)
                        .opacity(grown ? 1 : 0)
                        .animation(calm ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: 0.4).delay(0.15 + Double(i) * 0.14), value: grown)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(title).font(.title(24)).accessibilityAddTraits(.isHeader)
                Text(kept == 0 ? "Being honest is the hard part. Next week is a new one." : "\(kept) of \(of) kept this week.").foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.center)
            Spacer()
            Button(others ? "See how everyone did" : "See your tree", action: done).buttonStyle(MainButton())
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .font(.body(15)).foregroundStyle(Color.ink).background(Color.page)
        .onAppear { grown = true }
        .sensoryFeedback(.success, trigger: grown)
    }

    private var title: String { kept == of ? "You kept them all" : kept == 0 ? "Thanks for showing up" : "Your week is in" }
}
