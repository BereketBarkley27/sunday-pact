import SwiftUI

/// Something about a plan that opens in its own pop-up.
enum PlanPart: String, Identifiable {
    case card, season, habit, promise, small
    var id: String { rawValue }
}

extension View {
    func planPopup(_ part: Binding<PlanPart?>, goal: Goal, today: String) -> some View {
        sheet(item: part) { part in
            switch part {
            case .card: CardPage(goal: goal, today: today)
            case .season: SeasonPage(goal: goal, today: today)
            case .habit: HabitPopup(goal: goal, today: today)
            case .promise: PromisePopup(goal: goal)
            case .small: SmallPopup(goal: goal)
            }
        }
    }
}

// The goal's page

/// The goal card, with the year growing down from it to today.
struct PlanStem: View {
    let goal: Goal
    let year: Int
    let today: String
    @AppStorage(GoalPlans.place) private var stored = Data()
    @AppStorage(DayMarks.place) private var saved = Data()
    @State private var open: PlanPart?
    @Environment(\.accessibilityReduceMotion) private var calm

    private var plan: GoalPlan { GoalPlans(stored)[goal.id] }

    var body: some View {
        let marks = DayMarks(saved), done = marks.has(goal.id, today)
        VStack(alignment: .leading, spacing: 0) {
            card.arrive()
            if !goal.paused {
                Rectangle().fill(Color.leaf).frame(width: 4, height: 22).padding(.leading, 19).accessibilityHidden(true)
                step(Season(today).name, seasonTitle, seasonText, filled: !plan.snags.isEmpty, .season).arrive(1)
                step(Day.month(plan.habitTime(today) == .over ? Season.habitMonth(today) : plan.habit?.month ?? Season.habitMonth(today)), habitTitle, habitText(marks), filled: plan.habit != nil, .habit).arrive(2)
                step("This week", goal.weekly, weekText(marks), filled: true, .promise).arrive(3)
                step("Today", todayTitle(done), todayText(done), filled: done, last: true, .small).arrive(4)
                Button(done ? "Done today" : "Mark today") { saved = marks.toggled(goal.id, today) }
                    .buttonStyle(MarkButton(done: done)).padding(.leading, 56).padding(.top, 12).arrive(5)
                    .sensoryFeedback(.success, trigger: done) { _, now in now }
                    .accessibilityHint(done ? "Takes today’s mark back" : "")
            }
        }
        .animation(calm ? nil : .snappy, value: done)
        .animation(calm ? nil : .snappy, value: plan)
        .planPopup($open, goal: goal, today: today)
        .onAppear { if open == nil { open = [.card, .season, .habit, .promise, .small].first { Launch.opens($0.rawValue) } } }
    }

    // The card

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(year)).font(.strong(14))
                Spacer()
                Button { open = .card } label: { Text(plan == GoalPlan() ? "Fill in" : "Edit").font(.strong(14)).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect) }
                    .accessibilityLabel(plan == GoalPlan() ? "Fill in your goal card" : "Edit your goal card")
            }
            .foregroundStyle(Color.onBand).padding(.horizontal, 16).background(Color.band)
            line("I want to") { Text(goal.text).font(.title(20)).accessibilityAddTraits(.isHeader) }
            rule
            line("How hard is it?") {
                HStack(spacing: 8) {
                    ForEach(GoalPlan.Reach.allCases, id: \.self) { reach in
                        Button(reach.name) { stored = GoalPlans(stored).changed(goal.id) { $0.reach = $0.reach == reach ? nil : reach } }
                            .buttonStyle(ChoiceButton(picked: plan.reach == reach)).accessibilityAddTraits(plan.reach == reach ? .isSelected : [])
                    }
                }
                .padding(.top, 4).sensoryFeedback(.selection, trigger: plan.reach)
                if let advice = plan.reach?.advice { Text(advice).font(.body(13)).foregroundStyle(Color.muted).padding(.top, 4).transition(.opacity) }
            }
            rule
            line("Why it matters") {
                if plan.why.isEmpty { empty("What would it change for you?") } else {
                    Text(plan.why).font(plan.why.count > 80 ? .body(15) : .title(20))  // a few words stand out, a few sentences are for reading
                }
            }
            rule
            line("How I’ll feel in December") {
                if plan.feeling.isEmpty { empty("Picture the last week of the year") } else { Text(plan.feeling) }
            }
        }
        .background(Color.card).clipShape(.rect(cornerRadius: Corner.block))
    }

    private var rule: some View { Rectangle().fill(Color.pale).frame(height: 1).accessibilityHidden(true) }

    private func empty(_ text: String) -> some View {
        Button { open = .card } label: { Text(text).foregroundStyle(Color.leaf).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).contentShape(.rect) }
    }

    private func line<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.body(13)).foregroundStyle(Color.muted)
            content()
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
    }

    // The steps

    private var seasonTitle: String { plan.snags.first?.when ?? "What could stop you?" }
    private var seasonText: String {
        if plan.snags.isEmpty { return "Name it now, and have an answer ready" }
        if plan.isStale(Season(today)) { return "Three new months. Take another look." }
        return plan.snags.count == 1 ? "You have a plan for it" : "And \(plan.snags.count - 1) more you’re ready for"
    }

    private var habitTitle: String { plan.habit?.text ?? "Pick one habit to practice" }
    private func habitText(_ marks: DayMarks) -> String {
        guard let habit = plan.habit else { return "Something small that makes this easier" }
        switch plan.habitTime(today) {
        case .over: return "Keep it, change it, or pick a new one"
        case .later: return "Starts \(Day.short("\(habit.month)-01"))"
        default:
            let days = marks.count(GoalPlans.habitKey(goal.id), month: habit.month)
            return days == 0 ? "One habit for the month" : days == 1 ? "1 day so far" : "\(days) days so far"
        }
    }

    private func weekText(_ marks: DayMarks) -> String {
        let sunday = (0..<7).map { Pact.shift(today, by: $0) }.first { Day.isSunday($0) } ?? today
        let days = marks.count(goal.id, week: sunday)
        if let target = DayMarks.target(of: goal.weekly), target > 1 { return days >= target ? "You did it" : "\(days) of \(target) days so far" }
        return days == 0 ? "Your promise" : days == 1 ? "1 day so far" : "\(days) days so far"
    }

    private func todayTitle(_ done: Bool) -> String { done ? "You showed up" : plan.small.isEmpty ? "Have a tiny version ready" : plan.smallCounts }
    private func todayText(_ done: Bool) -> String { done ? "That’s all today asks" : plan.small.isEmpty ? "For the days when everything goes wrong" : "On a rough day, that’s enough" }

    private func step(_ label: String, _ title: String, _ text: String, filled: Bool, last: Bool = false, _ part: PlanPart) -> some View {
        Button { open = part } label: {
            HStack(alignment: .top, spacing: 14) {
                LeafShape().fill(filled ? Color.leaf : .pale).frame(width: 42, height: 42).pop(on: filled).padding(.top, 14)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label).font(.body(13)).foregroundStyle(Color.muted)
                        Text(title).font(.title(16))
                        Text(text).font(.body(13)).foregroundStyle(Color.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
                }
                .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block))
            }
            .padding(.bottom, last ? 0 : 12)
            .background(alignment: .topLeading) {  // the stem behind the leaves, from the card down to today
                Rectangle().fill(Color.leaf).frame(width: 4).frame(maxHeight: last ? 30 : .infinity).padding(.leading, 19)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
    }
}

/// Green until today is marked, then quiet.
private struct MarkButton: ButtonStyle {
    let done: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)) }
            configuration.label
        }
        .font(.strong(15)).frame(maxWidth: .infinity, minHeight: 50)
        .foregroundStyle(done ? Color.leaf : .onLeaf).background(done ? Color.well : .leaf, in: .rect(cornerRadius: Corner.control))
        .scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.snappy(duration: 0.15), value: configuration.isPressed)
        .contentShape(.rect)
    }
}

extension GoalPlan.Reach {
    var name: String { switch self { case .easy: "Easy"; case .stretch: "A stretch"; case .big: "Too big" } }
    var advice: String? {
        switch self {
        case .easy: "You may not need to change anything for this one. Could it ask a little more of you?"
        case .stretch: nil
        case .big: "Keep the dream. What first piece could you finish this year?"
        }
    }
}

// Home

/// Under a promise on Today: the month's habit, and the tiny version for when the day goes wrong.
struct RoughDay: View {
    let goal: Goal
    let today: String
    let reached: Bool
    @Binding var open: PlanPart?
    @AppStorage(GoalPlans.place) private var stored = Data()
    @AppStorage(DayMarks.place) private var saved = Data()

    var body: some View {
        let plan = GoalPlans(stored)[goal.id], marks = DayMarks(saved), key = GoalPlans.habitKey(goal.id)
        if plan.habitTime(today) == .now, let habit = plan.habit {
            let did = marks.has(key, today)
            Button { saved = marks.toggled(key, today) } label: {
                HStack(spacing: 12) {
                    ZStack {
                        LeafShape().fill(did ? Color.leaf : .well)
                        if did { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.onLeaf) }
                    }
                    .frame(width: 26, height: 26).pop(on: did)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(habit.text).font(.body(14))
                        Text("\(Day.month(habit.month)) habit").font(.body(13)).foregroundStyle(Color.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle()).sensoryFeedback(.selection, trigger: did)
            .accessibilityElement(children: .combine).accessibilityValue(did ? "Done today" : "Not done today")
        }
        if !reached && !marks.has(goal.id, today) {
            HStack(spacing: 8) {
                Button { open = .small } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Rough day?").font(.body(13)).foregroundStyle(Color.muted)
                        Text(plan.small.isEmpty ? "Have a tiny version ready" : plan.smallCounts).font(.body(14))
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(PressStyle()).accessibilityHint("Changes your tiny version")
                if plan.small.isEmpty {
                    Button("Set it") { open = .small }.buttonStyle(TextLink())
                } else {
                    Button("Count it") { saved = marks.toggled(goal.id, today) }.buttonStyle(TextLink()).accessibilityHint("Marks today")
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6).background(Color.well, in: .rect(cornerRadius: Corner.control))
            .transition(.opacity)
        } else if Device.isMac {  // cards sit side by side there, so this one ends like the one next to it
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(reached ? "You kept this one" : "Done for today").font(.body(14))
                Text("Anything more is extra.").font(.body(13)).foregroundStyle(Color.muted)
            }
            .padding(.horizontal, 14).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.well, in: .rect(cornerRadius: Corner.control)).transition(.opacity)
        }
    }
}

// Pop-ups

/// Every question about a goal in one place. Any of them can wait.
private struct CardPage: View {
    let goal: Goal
    let today: String
    @AppStorage(GoalPlans.place) private var stored = Data()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var answers: CardAnswers
    @State private var start: CardAnswers
    @FocusState private var writing: Question?

    private enum Question { case why, feeling, when, then, habit, small }

    init(goal: Goal, today: String) {
        (self.goal, self.today) = (goal, today)
        let now = CardAnswers(GoalPlans(UserDefaults.standard.data(forKey: GoalPlans.place) ?? Data())[goal.id], today: today)
        (_answers, _start) = (State(initialValue: now), State(initialValue: now))
    }

    var body: some View {
        let plan = GoalPlans(stored)[goal.id], month = Day.month(CardAnswers.month(plan, today: today))
        ScrollViewReader { page in ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Your goal card").font(.title(21)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        CloseButton { dismiss() }
                    }
                    Text("\(goal.text). Read this again when it gets hard.").font(.body(14)).foregroundStyle(Color.muted)
                    Text("Only you see this. Skip anything you’re not ready for.").font(.body(14)).foregroundStyle(Color.muted)
                }
                .arrive()
                VStack(alignment: .leading, spacing: 6) {
                    Text("How hard is it?").font(.body(13)).foregroundStyle(Color.muted)
                    HStack(spacing: 8) {
                        ForEach(GoalPlan.Reach.allCases, id: \.self) { reach in
                            Button(reach.name) { answers.reach = answers.reach == reach ? nil : reach }
                                .buttonStyle(ChoiceButton(picked: answers.reach == reach)).accessibilityAddTraits(answers.reach == reach ? .isSelected : [])
                        }
                    }
                    .sensoryFeedback(.selection, trigger: answers.reach)
                }
                .arrive(1)
                Field(label: "Why it matters", prompt: "What would it change for you?", text: $answers.why, limit: GoalPlan.longest, lines: 2).focused($writing, equals: .why).id(Question.why).arrive(2)
                Field(label: "How I’ll feel in December", prompt: "Proud I stuck with it", text: $answers.feeling, limit: GoalPlan.longest, lines: 2).focused($writing, equals: .feeling).id(Question.feeling).arrive(3)
                VStack(alignment: .leading, spacing: 12) {
                    Field(label: "What could stop me", prompt: "I’m too tired after work", text: $answers.when, limit: GoalPlan.line, grows: true).focused($writing, equals: .when).id(Question.when)
                    Field(label: "When that happens, I’ll", prompt: "Do 10 minutes, then stop", text: $answers.then, limit: GoalPlan.line, grows: true).focused($writing, equals: .then).id(Question.then)
                    if answers.isHalf {
                        Text("Fill in both of these, or leave both empty.").font(.body(13)).foregroundStyle(Color.leaf)
                    } else if plan.snags.count > 1 {
                        Text("You have \(plan.snags.count - 1) more on the goal’s page.").font(.body(13)).foregroundStyle(Color.muted)
                    }
                }
                .arrive(4)
                Field(label: "One habit: every day in \(month) I’ll", prompt: "Put my shoes by the door", text: $answers.habit, limit: GoalPlan.line, grows: true).focused($writing, equals: .habit).id(Question.habit).arrive(5)
                Field(label: "On a rough day, I’ll still do", prompt: "10 minutes", text: $answers.small, limit: GoalPlan.tiny).focused($writing, equals: .small).id(Question.small).arrive(6)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: writing) { _, now in if let now { withAnimation(calm ? nil : .snappy) { page.scrollTo(now) } } }  // Tab can reach one that is out of sight
        }
        .font(.body(15)).foregroundStyle(Color.ink).background(Color.page)
        .safeAreaInset(edge: .bottom) {
            Button("Save my card") {
                stored = GoalPlans(stored).changed(goal.id) { answers.save(in: &$0, since: start, today: today) }
                dismiss()
            }
            .buttonStyle(MainButton()).disabled(answers.isHalf).padding(20).background(Color.page)
        }
        .sheetSize(480, 660)
        .presentationCornerRadius(Corner.sheet)
        .interactiveDismissDisabled(answers != start)  // a stray swipe doesn't lose what I wrote
        #if os(macOS)
        .task {  // the Mac starts in the first answer with all of it selected, so one key would wipe it
            guard !start.why.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(50))
            writing = nil
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
        #endif
    }
}

/// The start of three months: imagine it went wrong, then plan for each reason.
private struct SeasonPage: View {
    let goal: Goal
    let today: String
    @AppStorage(GoalPlans.place) private var stored = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var editing: GoalPlan.Snag?
    @State private var had: String?  // the habit I came in with stays on the list, whatever I pick

    var body: some View {
        let plan = GoalPlans(stored)[goal.id], season = Season(today)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(season.name).font(.body(13)).foregroundStyle(Color.muted)
                        Spacer()
                        CloseButton { dismiss() }
                    }
                    Text("It’s \(Day.short(season.lastDay)) and it didn’t happen. Why?").font(.title(24)).accessibilityAddTraits(.isHeader)
                    Text("\(goal.text). Name what could stop you now, and you’ll know what to do when it comes.").foregroundStyle(Color.muted)
                }
                .arrive()
                VStack(spacing: 12) {
                    ForEach(Array(plan.snags.enumerated()), id: \.element.id) { i, snag in
                        Button { editing = snag } label: { SnagCard(snag: snag) }.buttonStyle(PressStyle()).arrive(i + 1)
                    }
                    if plan.snags.isEmpty {
                        ForEach(Array(Obstacle.all.enumerated()), id: \.element.name) { i, one in
                            Button { editing = .init(when: one.when, then: one.then) } label: { add(one.name, "Then I’ll \(one.then.prefix(1).lowercased())\(one.then.dropFirst())") }.buttonStyle(PressStyle()).arrive(i + 1)
                        }
                    }
                    if plan.snags.count < GoalPlan.mostSnags {
                        Button { editing = .init(when: "", then: "") } label: { add("Something else", plan.snags.isEmpty ? "Write your own reason and answer" : nil) }.buttonStyle(PressStyle())
                    }
                }
                if !plan.snags.isEmpty { start(plan).arrive(plan.snags.count + 1) }
            }
            .padding(20)
        }
        .font(.body(15)).foregroundStyle(Color.ink).background(Color.page)
        .safeAreaInset(edge: .bottom) {
            if !plan.snags.isEmpty {
                Button(plan.isStale(season) ? "These still fit" : "Done") {
                    stored = GoalPlans(stored).changed(goal.id) { $0.season = season.start }
                    dismiss()
                }
                .buttonStyle(MainButton()).padding(20).background(Color.page)
            }
        }
        .sheetSize(480, 660)
        .presentationCornerRadius(Corner.sheet)
        .sheet(item: $editing) { SnagPopup(goal: goal, snag: $0, season: season) }
        .onAppear {
            had = GoalPlans(stored)[goal.id].habit?.text
            if Launch.opens("season"), UserDefaults.standard.bool(forKey: "snag"), editing == nil { editing = .init(when: "", then: "") }
        }
    }

    /// The next step down the stem: one of these answers, practiced for a month.
    private func start(_ plan: GoalPlan) -> some View {
        let month = plan.habitTime(today) == .now ? String(today.prefix(7)) : Season.habitMonth(today)
        let current = plan.habitTime(today) == .over ? nil : plan.habit?.text
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Start with one").font(.title(18)).accessibilityAddTraits(.isHeader)
                Text("Which would help most as a daily habit in \(Day.month(month))?").font(.body(14)).foregroundStyle(Color.muted)
            }
            VStack(spacing: 8) {
                ForEach(choices(plan, current), id: \.self) { text in
                    let picked = text == current
                    Button { stored = GoalPlans(stored).changed(goal.id) { $0.habit = picked ? nil : .init(text: text, month: month) } } label: {
                        HStack(spacing: 12) {
                            LeafShape().fill(picked ? Color.leaf : .pale).frame(width: 14, height: 14).pop(on: picked, by: picked ? 1.35 : 1)
                            Text(text).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if picked { Image(systemName: "checkmark").font(.system(size: 13)).foregroundStyle(Color.leaf) }
                        }
                        .padding(.horizontal, 16).frame(minHeight: 48).background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
                    }
                    .buttonStyle(PressStyle()).accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: current)
        }
        .padding(.top, 8)
    }

    /// My own answers, with the habit I already have on top.
    private func choices(_ plan: GoalPlan, _ current: String?) -> [String] {
        var seen = Set<String>()
        return ([had, current].compactMap { $0 } + plan.snags.map(\.then)).filter { seen.insert($0).inserted }
    }

    private func add(_ text: String, _ idea: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                if let idea { Text(idea).font(.body(13)).foregroundStyle(Color.muted) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, 14)
            Spacer(minLength: 8)
            Image(systemName: "plus").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.leaf)
        }
        .padding(.horizontal, 16).frame(minHeight: 52).background(Color.well, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
    }
}

private struct SnagCard: View {
    let snag: GoalPlan.Snag

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(snag.when).font(.title(16))
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    LeafShape().fill(Color.leaf).frame(width: 12, height: 12)
                    Text("Then I’ll \(snag.then.prefix(1).lowercased())\(snag.then.dropFirst())").font(.body(14))
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
        }
        .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Common reasons, each with a first idea for what to do.
private struct Obstacle {
    let name, when, then: String

    static let all = [
        Obstacle(name: "Too tired", when: "I’m too tired", then: "Do the tiny version, then stop"),
        Obstacle(name: "No time", when: "I run out of time", then: "Do 10 minutes before breakfast"),
        Obstacle(name: "I forget", when: "I forget", then: "Set an alarm for the same time every day"),
        Obstacle(name: "Not in the mood", when: "I’m not in the mood", then: "Start for two minutes, then decide"),
        Obstacle(name: "Away from home", when: "I’m away from home", then: "Do the part I can do anywhere"),
    ]
}

private struct SnagPopup: View {
    let goal: Goal
    @State var snag: GoalPlan.Snag
    let season: Season
    @AppStorage(GoalPlans.place) private var stored = Data()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let known = GoalPlans(stored)[goal.id].snags.contains { $0.id == snag.id }
        Popup {
            Text("Plan for it").font(.title(21)).accessibilityAddTraits(.isHeader).arrive()
            if !known {
                LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) {
                    ForEach(Obstacle.all, id: \.name) { one in
                        let picked = snag.when == one.when
                        Button(one.name) {
                            if snag.then.trimmed.isEmpty || Obstacle.all.contains(where: { $0.then == snag.then }) { snag.then = one.then }  // only replaces our own words
                            snag.when = one.when
                        }
                        .buttonStyle(ChoiceButton(picked: picked)).accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
                .arrive(1)
            }
            Field(label: "If", prompt: "I’m too tired after work", text: $snag.when, limit: GoalPlan.line, grows: true).arrive(2)
            Field(label: "Then I’ll", prompt: "Put my shoes on and walk 10 minutes", text: $snag.then, limit: GoalPlan.line, grows: true).arrive(3)
            VStack(spacing: 4) {
                Button("Save my plan") {
                    stored = GoalPlans(stored).changed(goal.id) {
                        $0.keep(.init(id: snag.id, when: snag.when.trimmed, then: snag.then.trimmed))
                        $0.season = season.start
                    }
                    dismiss()
                }
                .buttonStyle(MainButton()).disabled(snag.when.trimmed.isEmpty || snag.then.trimmed.isEmpty)
                if known {
                    Button("Remove") {
                        stored = GoalPlans(stored).changed(goal.id) { $0.snags.removeAll { $0.id == snag.id } }
                        dismiss()
                    }
                    .buttonStyle(TextLink())
                }
            }
            .frame(maxWidth: .infinity).arrive(4)
        }
    }
}

private struct HabitPopup: View {
    let goal: Goal
    let today: String
    @AppStorage(GoalPlans.place) private var stored = Data()
    @AppStorage(DayMarks.place) private var saved = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        let plan = GoalPlans(stored)[goal.id], time = plan.habitTime(today)
        let month = time == .now ? plan.habit?.month ?? "" : Season.habitMonth(today)
        let old = plan.habit?.text ?? "", same = text.trimmed == old
        Popup {
            VStack(alignment: .leading, spacing: 4) {
                Text(time == .over ? "Does this habit still fit?" : "One habit for \(Day.month(month))").font(.title(21)).accessibilityAddTraits(.isHeader)
                Text(time == .over ? lookBack(plan) : "Practice it every day this month. It’s easier to keep one than three.").font(.body(14)).foregroundStyle(Color.muted)
            }
            .arrive()
            Field(label: "Every day I’ll", prompt: "Put my shoes by the door", text: $text, limit: GoalPlan.line, grows: true).arrive(1)
            if text.trimmed.isEmpty, !ideas(plan).isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("From your plans").font(.body(13)).foregroundStyle(Color.muted)
                    ForEach(ideas(plan), id: \.self) { idea in
                        Button { text = idea } label: {
                            Text(idea).font(.body(14)).multilineTextAlignment(.leading).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                                .background(Color.card, in: .rect(cornerRadius: Corner.block)).contentShape(.rect)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .arrive(2)
            }
            VStack(spacing: 4) {
                Button(time == .over && same ? "Keep it for \(Day.month(month))" : same && !old.isEmpty ? "Done" : "Save for \(Day.month(month))") {
                    if !(same && time != .over) { stored = GoalPlans(stored).changed(goal.id) { $0.habit = .init(text: text.trimmed, month: month) } }
                    dismiss()
                }
                .buttonStyle(MainButton()).disabled(text.trimmed.isEmpty)
                if plan.habit != nil {
                    Button("Stop this habit") {
                        stored = GoalPlans(stored).changed(goal.id) { $0.habit = nil }
                        dismiss()
                    }
                    .buttonStyle(TextLink())
                }
            }
            .frame(maxWidth: .infinity).arrive(3)
        }
        .onAppear { text = plan.habit?.text ?? "" }
    }

    private func ideas(_ plan: GoalPlan) -> [String] { Array(plan.snags.map(\.then).prefix(3)) }

    private func lookBack(_ plan: GoalPlan) -> String {
        guard let habit = plan.habit else { return "" }
        let days = DayMarks(saved).count(GoalPlans.habitKey(goal.id), month: habit.month)
        return days == 0 ? "Keep it, change the words, or pick a new one." : "You did it \(days) \(days == 1 ? "day" : "days") in \(Day.month(habit.month)). Keep it, change the words, or pick a new one."
    }
}

private struct SmallPopup: View {
    let goal: Goal
    @AppStorage(GoalPlans.place) private var stored = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    private static let ideas = ["10 minutes", "One page", "The first step"]

    var body: some View {
        Popup {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your tiny version").font(.title(21)).accessibilityAddTraits(.isHeader)
                Text("\(goal.text). What could you do even on your worst day?").font(.body(14)).foregroundStyle(Color.muted)
            }
            .arrive()
            Field(label: "On a rough day I’ll do", prompt: "10 minutes", text: $text, limit: GoalPlan.tiny).arrive(1)
            HStack(spacing: 8) {
                ForEach(Self.ideas, id: \.self) { idea in
                    Button(idea) { text = idea }.buttonStyle(ChoiceButton(picked: text == idea)).minimumScaleFactor(0.8)
                        .accessibilityAddTraits(text == idea ? .isSelected : [])
                }
            }
            .arrive(2)
            Text("It counts the same as a full day. Showing up is what keeps a habit alive.").font(.body(13)).foregroundStyle(Color.muted).arrive(3)
            Button("Save it") {
                stored = GoalPlans(stored).changed(goal.id) { $0.small = text.trimmed }
                dismiss()
            }
            .buttonStyle(MainButton()).disabled(text.trimmed.isEmpty && GoalPlans(stored)[goal.id].small.isEmpty).arrive(4)
        }
        .onAppear { text = GoalPlans(stored)[goal.id].small }
    }
}

private struct PromisePopup: View {
    let goal: Goal
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var weekly = ""

    var body: some View {
        Popup {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your weekly promise").font(.title(21)).accessibilityAddTraits(.isHeader)
                Text("Small enough to keep even in a busy week.").font(.body(14)).foregroundStyle(Color.muted)
            }
            .arrive()
            Field(label: "Each week I promise", text: $weekly).arrive(1)
            Button("Save promise") {
                Task { if await store.change(.editGoal(goal.id, weekly: weekly.trimmed)) { dismiss() } }
            }
            .buttonStyle(MainButton()).disabled(weekly.trimmed.isEmpty || weekly.trimmed == goal.weekly || store.busy).arrive(2)
        }
        .onAppear { weekly = goal.weekly }
    }
}
