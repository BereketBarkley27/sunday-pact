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

/// How the plan talks about a goal. Stopping something needs other questions and ideas than doing something.
struct Asks {
    /// Something that could go wrong, with a first idea for what to do.
    struct Obstacle { let name, when, then: String }

    let stopping: Bool
    let week: String  // a first promise
    let ideas: [String]  // for the tiny version

    init(_ goal: Goal) { self.init(goal.text, shape: goal.shape) }

    init(_ text: String, shape: String) {
        func has(_ words: String) -> Bool { text.range(of: "\\b(\(words))\\b", options: [.regularExpression, .caseInsensitive]) != nil }
        let topic = shape == "stop" ? nil : Self.topics.first { has($0.words) }
        stopping = shape == "stop"
        let first = topic?.week ?? Pact.shapes[shape]?.week ?? "Do it 3 times"
        week = stopping ? "Go 5 days without it" : has("every ?day|daily") ? first.replacingOccurrences(of: "3 times", with: "5 days") : first
        ideas = stopping ? ["Wait 10 minutes", "Leave the room", "Text a friend"] : topic?.ideas
            ?? (shape == "number" ? ["Just log it", "A small amount", "5 minutes"] : shape == "project" ? ["10 minutes", "One small step", "Just open it"] : ["5 minutes", "Half of it", "Just once"])
    }

    /// What people often bring, so the first ideas fit. The first match counts.
    private static let topics: [(words: String, week: String, ideas: [String])] = [
        ("save|saving|money|budget|debt|invest", "Move it forward once and log it", ["Just log it", "A small amount", "5 minutes"]),
        ("style|outfits?|clothes|clothing|fashion|wardrobe|dress|look (good|better|nice|nicer)", "Put together one new outfit", ["Plan one outfit", "Save one look", "Try one piece"]),
        ("read|reading|books?", "Read 3 times", ["One page", "5 minutes", "One paragraph"]),
        ("write|writing|novel|journal|journaling|blog", "Write 3 times", ["One sentence", "5 minutes", "One paragraph"]),
        ("cook|cooking|eat|eating|healthy|diet|meals?", "Cook at home 3 times", ["One easy meal", "One good snack", "A glass of water"]),
        ("run|running|walk|walking|gym|work ?out|working out|exercise|lift|lifting|swim|swimming|bike|biking|fit|fitness|muscle|weight", "Get moving 3 times", ["10 minutes", "A short walk", "One set"]),
        ("sleep|bed|wake", "Get to bed on time 4 nights", ["5 minutes earlier", "Phone away", "Lights out"]),
        ("clean|cleaning|tidy|organized?|declutter", "Clear one spot 3 times", ["One drawer", "5 minutes", "Make my bed"]),
        ("friends?|family|mom|dad|social|people|dating", "Reach out to someone twice", ["Send one text", "A quick call", "Say thank you"]),
        ("pray|prayer|church|bible|meditate|meditation|mindful", "Take time for it 5 days", ["One minute", "3 slow breaths", "One line"]),
        ("kind|kinder|kindness|charity|charitable|generous|giving|give back|volunteer|donate", "Do something kind 3 days", ["Say thank you", "Check on someone", "Give a little"]),
        ("create|creating|creative|creator", "Make something 3 times", ["One small thing", "10 minutes", "Note one idea"]),
        ("guitar|piano|music|sing|draw|drawing|paint|painting|language|spanish|french|study|studying|code|coding", "Practice 3 times", ["5 minutes", "One small try", "Just open it"]),
    ]

    // The tiny version, or what to do about an urge

    var smallTitle: String { stopping ? "Your backup plan" : "Your tiny version" }
    var smallQuestion: String { stopping ? "What will you do when the urge hits?" : "What could you do even on your worst day?" }
    var smallLabel: String { stopping ? "When the urge hits, I’ll" : "On a rough day, I’ll still do" }
    var smallNote: String {
        stopping ? "Urges pass. It’s easier to follow a plan you already made than to think of one in the moment."
            : "It counts the same as a full day. Showing up is what keeps a habit alive."
    }
    var smallMissing: String { stopping ? "Have a backup plan ready" : "Have a tiny version ready" }
    var smallMissingWhy: String { stopping ? "For the moments when it’s hard to say no" : "For the days when everything goes wrong" }
    var smallWhy: String { stopping ? "Your plan for when the urge hits" : "On a rough day, that’s enough" }
    var hardMoment: String { stopping ? "Feeling the urge?" : "Rough day?" }
    var countIt: String { stopping ? "I did it" : "Count it" }
    var done: String { stopping ? "You did it today" : "You showed up" }

    /// The tiny version as it reads on Today.
    func small(_ plan: GoalPlan) -> String { stopping ? plan.small : plan.smallCounts }

    // What could go wrong

    var obstacle: String { stopping ? "What could trip me up" : "What could stop me" }
    var obstacleQuestion: String { stopping ? "What could trip you up?" : "What could stop you?" }
    var obstacleIntro: String { stopping ? "Name what could trip you up now, and you’ll know what to do when it comes." : "Name what could stop you now, and you’ll know what to do when it comes." }
    var wentWrong: String { stopping ? "it didn’t stick" : "it didn’t happen" }
    var whenPrompt: String { stopping ? "I’m bored and up too late" : "I’m too tired after work" }
    var thenPrompt: String { stopping ? "Put my phone in another room" : "Do 10 minutes, then stop" }
    var habitPrompt: String { stopping ? "Charge my phone outside the bedroom" : "Put my shoes by the door" }
    var obstacles: [Obstacle] { stopping ? Self.pulls : Self.blocks }

    private static let blocks = [
        Obstacle(name: "Too tired", when: "I’m too tired", then: "Do the tiny version, then stop"),
        Obstacle(name: "No time", when: "I run out of time", then: "Do 10 minutes before breakfast"),
        Obstacle(name: "I forget", when: "I forget", then: "Set an alarm for the same time every day"),
        Obstacle(name: "Not in the mood", when: "I’m not in the mood", then: "Start for two minutes, then decide"),
        Obstacle(name: "Away from home", when: "I’m away from home", then: "Do the part I can do anywhere"),
    ]
    private static let pulls = [
        Obstacle(name: "Bored", when: "I’m bored", then: "Get up and do something with my hands"),
        Obstacle(name: "Stressed", when: "I’m stressed", then: "Go for a short walk"),
        Obstacle(name: "Up too late", when: "I’m still up late", then: "Put my phone in another room and go to bed"),
        Obstacle(name: "Alone", when: "I’m on my own", then: "Text or call someone"),
        Obstacle(name: "I slip once", when: "I slip once", then: "Start again right away, not tomorrow"),
    ]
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
