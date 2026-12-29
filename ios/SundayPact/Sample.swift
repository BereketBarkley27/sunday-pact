#if DEBUG
import Foundation

/// A made-up group in memory, for pictures and trying things out: `-demo bloom`. See `stages` for the rest.
@MainActor final class SampleCloud: Cloud {
    static let stages = ["alone", "before", "sunday", "posted", "bloom", "midweek", "april", "review", "away"]
    private(set) var pact: Pact
    private let away: Bool  // not in the group yet, so onboarding shows

    private static let people: [(name: String, goals: [String])] = [
        ("Sam", ["Work out every week", "Launch my portfolio"]), ("Maya", ["Run every week", "Cook at home more", "Learn Spanish"]),
        ("Theo", ["Stop scrolling in bed", "Read every night"]), ("Priya", ["Save $5,000", "Finish my novel"]), ("Jo", ["Run more often", "Read more"]),
    ]
    /// `-myGoals "Get style; Quit smoking"` tries others, for pictures.
    private static var mine: [String]? {
        UserDefaults.standard.string(forKey: "myGoals")?.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    static let place = Place(key: key, me: "Sam")
    private static let key = GroupKey(String(repeating: "A", count: 43))!

    init?(_ stage: String?) {
        guard let stage else { return nil }
        away = !Self.stages.contains(stage)
        let made = Self.make(away ? "before" : stage)
        pact = made.pact
        Clock.ahead = made.now.timeIntervalSinceNow
        if stage == "alone" { return }
        var marks = DayMarks(Data())  // only for this launch
        let today = pact.day(made.now)
        for (i, goal) in (pact.member("Sam")?.goals ?? []).enumerated() {
            for back in 0..<40 where (back + i) % (i == 0 ? 3 : 5) == 1 || UserDefaults.standard.bool(forKey: "everyDay") { marks.toggle(goal.id, Pact.shift(today, by: -back)) }
        }
        var plans = GoalPlans(Data()).data
        if stage != "before", let goal = pact.member("Sam")?.goals.first {  // the second one stays empty, as a new one is
            plans = GoalPlans(plans).changed(goal.id) {
                ($0.reach, $0.why, $0.feeling, $0.small) = (.stretch, "Energy for my kids", "Strong, and proud I stuck with it", "10 minutes")
                $0.snags = [.init(id: "1", when: "I’m too tired after work", then: "Walk for 10 minutes"), .init(id: "2", when: "It’s cold and dark", then: "Follow a video at home")]
                ($0.season, $0.habit) = ("2027-01", .init(text: "Put my shoes by the door", month: String(today.prefix(7))))
            }
            for back in 1..<4 { marks.toggle(GoalPlans.habitKey(goal.id), Pact.shift(today, by: -back)) }
        }
        UserDefaults.standard.register(defaults: [DayMarks.place: marks.data, GoalPlans.place: plans])
    }

    private static func date(_ day: String, _ hour: Double) -> Date {
        Pact(group: .init(name: "", stake: "", tz: "America/New_York", first: day), members: []).start(day).addingTimeInterval(hour * 3600)
    }

    private static func make(_ stage: String) -> (pact: Pact, now: Date) {
        let early = stage == "midweek" ? "2026-12-08" : "2026-12-29"
        let first = stage == "before" ? "2027-01-10" : stage == "midweek" ? "2026-12-13" : "2027-01-03"
        var pact = Pact(group: .init(name: "The Sunday crew", stake: "Post a karaoke video", tz: "America/New_York", first: first), members: [],
                        invite: key.link)
        func act(_ who: String, _ change: PactChange, _ at: Date) { do { try pact.apply(change, by: who, now: at) } catch { print("sample:", who, error) } }
        func post(_ who: String, _ note: String, _ kept: [Bool], _ at: Date) {
            let entries = pact.rounds(at).last?.slot(who)?.entries ?? []
            act(who, .checkIn(zip(entries, kept).map { .init(goal: $0.goal, kept: $1, plan: $1 ? nil : "same") }, note: note), at)
        }
        for (i, person) in people.enumerated() where stage != "alone" || i == 0 {
            let at = date(early, 12 + Double(i) / 10)
            try? pact.join(id: person.name, name: person.name, now: at)
            for goal in person.name == "Sam" ? mine ?? person.goals : person.goals { act(person.name, .addGoal(text: goal, weekly: nil), at.addingTimeInterval(9)) }
        }
        let sunday = date("2027-01-03", 18)
        func week(_ n: Int, from day: String = "2027-01-03") -> Date { date(Pact.shift(day, by: 7 * n), 18) }
        switch stage {
        case "alone", "before": return (pact, date(early, 13))
        case "midweek":  // four Sundays in, on the Tuesday after
            for n in 0..<4 {
                for person in people { post(person.name, "", person.goals.indices.map { $0 == 0 || person.name != "Priya" }, week(n, from: "2026-12-13")) }
            }
            let now = date("2027-01-05", 17)
            for friend in ["Maya", "Theo"] { act(friend, .boost("Sam"), now.addingTimeInterval(-3600)) }
            act("Sam", .boost("Jo"), now.addingTimeInterval(-1800))
            return (pact, now)
        case "april", "review":  // a year taking shape, last month to look back on, and a promise missed twice in a row
            for n in 0..<(stage == "review" ? 14 : 13) {
                for (i, person) in people.enumerated() where !(person.name == "Sam" && n == 6) {  // one Sunday slipped by
                    let kept = person.name == "Sam" ? [n != 4 && n != 12, n < 11 && n % 4 != 2] : person.goals.indices.map { (n + i + $0) % 5 > 0 }
                    post(person.name, "", kept, week(n))
                }
            }
            return (pact, date("2027-04-04", 19))
        case "away":  // Sam has been silent for two Sundays
            for n in 0..<3 { for person in people where person.name != "Sam" { post(person.name, "", person.goals.map { _ in true }, week(n)) } }
            return (pact, week(2).addingTimeInterval(3600))
        default:
            post("Maya", "Ran twice and cooked at home. Did not open the Spanish app once.", [true, true, false], sunday)
            post("Theo", "Phone stayed in the kitchen every night. Weirdly easy.", [true, true], sunday.addingTimeInterval(60))
            post("Priya", "Saved the $100. Did not touch my novel.", [true, false], sunday.addingTimeInterval(120))
            if stage != "sunday" {
                post("Sam", "Gym happened. The portfolio lost to a busy week.", [true, false], sunday.addingTimeInterval(180))
                if stage == "bloom" {
                    post("Jo", "Rough week. I almost skipped posting, but I did get one run in.", [true, false], sunday.addingTimeInterval(240))
                    act("Priya", .dare(to: "Sam", text: "Finish one promise before Wednesday and send proof"), sunday.addingTimeInterval(300))
                }
                for friend in ["Maya", "Theo"] { act(friend, .cheer(post: Pact.postID("Sam", "2027-01-03"), on: true), sunday.addingTimeInterval(360)) }
            }
            return (pact, sunday.addingTimeInterval(3600))
        }
    }

    func find() async throws -> Place? { away ? nil : Self.place }
    func start(_ key: GroupKey, group: GroupRecord, name: String, now: Date) async throws -> Place {
        pact = Pact(group: group, members: [], invite: pact.invite)
        try pact.join(id: "Sam", name: name, now: now)
        return Self.place
    }
    func look(_ key: GroupKey) async throws -> (Place, Pact) {
        guard key == Self.key else { throw PactError("This invite link doesn’t work. Ask your friend for a new one.", .badInvite) }
        return (Place(key: key, me: ""), pact)
    }
    func join(_ place: Place, name: String, now: Date) async throws -> Place {
        try pact.join(id: "me", name: name, now: now)
        return Place(key: place.key, me: "me")
    }
    func load(_ place: Place) async throws -> Pact { pact }
    func save(_ pact: Pact, in place: Place) async throws { self.pact = pact }
    func leave(_ place: Place, last: Bool) async throws {}
    func report(_ words: String, reason: String) async throws { print("report:", reason, words) }
    func banned(_ me: String) async -> Bool { false }
}
#endif
