import Foundation

/// What stands behind one resolution: the reason, what could get in the way, one habit for the month, and a tiny version for rough days.
struct GoalPlan: Codable, Equatable {
    enum Reach: String, Codable, CaseIterable { case easy, stretch, big }

    /// Something that could stop me, and what I'll do when it happens.
    struct Snag: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var when, then: String
    }

    struct Habit: Codable, Equatable { var text, month: String }  // the month it is for, "2027-01"

    static let mostSnags = 5
    static let longest = 600, line = 200, tiny = 80  // letters in a reason, in one line of a plan, and in the tiny version
    var reach: Reach?
    var why = ""
    var feeling = ""
    var small = ""
    var snags: [Snag] = []
    var season = ""  // the three months the snags were last looked at for, "2027-01"
    var habit: Habit?

    /// The tiny version as the end of a sentence: "10 minutes" in "10 minutes still counts".
    var smallCounts: String { small.isEmpty ? "" : "\(small.prefix(1).uppercased())\(small.dropFirst()) still counts" }

    mutating func keep(_ snag: Snag) {
        if let i = snags.firstIndex(where: { $0.id == snag.id }) { snags[i] = snag } else if snags.count < Self.mostSnags { snags.append(snag) }
    }

    /// A new three months has come since the snags were last looked at.
    func isStale(_ season: Season) -> Bool { !snags.isEmpty && self.season < season.start }

    enum HabitTime { case none, later, now, over }
    func habitTime(_ today: String) -> HabitTime {
        guard let habit else { return .none }
        let month = String(today.prefix(7))
        return habit.month == month ? .now : habit.month > month ? .later : .over
    }
}

/// Everything the goal card asks, as it is being filled in. Only what I change is saved, so an answer that arrives from my other device meanwhile stays.
struct CardAnswers: Equatable {
    var reach: GoalPlan.Reach?
    var why, feeling, when, then, habit, small: String
    private let snag: String

    init(_ plan: GoalPlan, today: String) {
        let first = plan.snags.first
        (reach, why, feeling, small) = (plan.reach, plan.why, plan.feeling, plan.small)
        (snag, when, then) = (first?.id ?? UUID().uuidString, first?.when ?? "", first?.then ?? "")
        habit = plan.habitTime(today) == .over ? "" : plan.habit?.text ?? ""  // last month's is looked back on in its own pop-up
    }

    /// What could stop me is only useful together with what I'll do then.
    var isHalf: Bool { when.trimmed.isEmpty != then.trimmed.isEmpty }

    /// The month the habit is for.
    static func month(_ plan: GoalPlan, today: String) -> String {
        plan.habitTime(today) == .now ? plan.habit?.month ?? "" : Season.habitMonth(today)
    }

    func save(in plan: inout GoalPlan, since start: CardAnswers, today: String) {
        if reach != start.reach { plan.reach = reach }
        if why != start.why { plan.why = why.trimmed }
        if feeling != start.feeling { plan.feeling = feeling.trimmed }
        if small != start.small { plan.small = small.trimmed }
        if habit != start.habit { plan.habit = habit.trimmed.isEmpty ? nil : .init(text: habit.trimmed, month: Self.month(plan, today: today)) }
        if (when, then) != (start.when, start.then), !isHalf {
            if when.trimmed.isEmpty { plan.snags.removeAll { $0.id == snag } } else {
                plan.keep(.init(id: snag, when: when.trimmed, then: then.trimmed))
                plan.season = Season(today).start
            }
        }
    }
}

/// Every resolution's plan. Private: only my own devices share them, see Linked.swift.
struct GoalPlans {
    static let place = "goalPlans"
    private(set) var plans: [String: GoalPlan]

    init(_ plans: [String: GoalPlan]) { self.plans = plans }

    init(_ saved: Data) { plans = (try? JSONDecoder().decode([String: GoalPlan].self, from: saved)) ?? [:] }

    var data: Data { (try? JSONEncoder().encode(plans)) ?? Data() }

    subscript(goal: String) -> GoalPlan { plans[goal] ?? GoalPlan() }

    func changed(_ goal: String, _ change: (inout GoalPlan) -> Void) -> Data {
        var copy = self, plan = self[goal]
        change(&plan)
        copy.plans[goal] = plan
        return copy.data
    }

    func without(_ goal: String) -> Data {
        var copy = self
        copy.plans[goal] = nil
        return copy.data
    }

    /// Where a goal's monthly habit keeps its days, next to the days of the goal itself.
    static func habitKey(_ goal: String) -> String { "habit:\(goal)" }
}

/// Three months of the year. In the last week of one, planning is already about the next.
struct Season: Equatable {
    let start, end: String  // months, "2027-01" and "2027-03"

    init(_ today: String) {
        let day = Pact.shift(today, by: 7), first = ((Int(day.dropFirst(5).prefix(2)) ?? 1) - 1) / 3 * 3 + 1
        start = String(format: "%@-%02d", String(day.prefix(4)), first)
        end = String(format: "%@-%02d", String(day.prefix(4)), first + 2)
    }

    var name: String { "\(Day.month(start)) to \(Day.month(end))" }
    var lastDay: String { Day.month(days: end).days.last ?? "\(end)-28" }

    /// The month a new habit is for.
    static func habitMonth(_ today: String) -> String { String(Pact.shift(today, by: 7).prefix(7)) }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
