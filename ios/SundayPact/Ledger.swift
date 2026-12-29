import Foundation

/// My marks and plans with the time each one last changed, so two of my devices can be put together without losing anything.
struct Ledger: Codable, Equatable {
    struct Word: Codable, Equatable { var at: Double; var text: String? }  // nil once it was cleared

    private(set) var marks: [String: [String: Double]] = [:]  // by resolution and day: the time it was marked, or minus the time it was cleared
    private(set) var words: [String: [String: Word]] = [:]  // by resolution and field of its plan
    var at = 0.0  // when the device that wrote this last had something to say

    static let days = 400  // as long as DayMarks keeps them
    private static let mine = "me", reviewed = "reviewed"

    /// Takes in what this device has now. Whatever is different from before was changed here. Returns whether anything was.
    @discardableResult
    mutating func note(marks now: DayMarks, plans: GoalPlans, reviewed: String, at time: Date, today: String) -> Bool {
        let before = self, stamp = time.timeIntervalSince1970, old = Pact.shift(today, by: -Self.days)
        for goal in Set(now.days.keys).union(marks.keys) {
            var known = (marks[goal] ?? [:]).filter { $0.key > old }
            let on = (now.days[goal] ?? []).filter { $0 > old }
            for day in on.union(known.keys) where on.contains(day) != ((known[day] ?? 0) > 0) {
                let later = max(stamp, abs(known[day] ?? 0) + 0.001)  // even if this clock is a little slow
                known[day] = on.contains(day) ? later : -later
            }
            marks[goal] = known.isEmpty ? nil : known
        }
        var said = plans.plans.mapValues(Self.fields)
        said[Self.mine] = reviewed.isEmpty ? nil : [Self.reviewed: reviewed]
        for goal in Set(said.keys).union(words.keys) {
            for field in Set((said[goal] ?? [:]).keys).union((words[goal] ?? [:]).keys) {
                let text = said[goal]?[field], known = words[goal]?[field]
                if text != known?.text { words[goal, default: [:]][field] = Word(at: max(stamp, (known?.at ?? 0) + 0.001), text: text) }
            }
        }
        guard marks != before.marks || words != before.words else { return false }
        at = stamp
        return true
    }

    /// The newest of everything. It comes out the same whichever way round it is done.
    func merged(with other: Ledger) -> Ledger {
        var all = self
        for (goal, days) in other.marks { all.marks[goal, default: [:]].merge(days) { abs($0) == abs($1) ? max($0, $1) : abs($0) > abs($1) ? $0 : $1 } }
        for (goal, fields) in other.words {
            all.words[goal, default: [:]].merge(fields) { $0.at == $1.at ? (($0.text ?? "") > ($1.text ?? "") ? $0 : $1) : $0.at > $1.at ? $0 : $1 }
        }
        return all
    }

    /// Whether this has nothing the other one lacks.
    func isWithin(_ other: Ledger) -> Bool {
        let all = other.merged(with: self)
        return all.marks == other.marks && all.words == other.words
    }

    var dayMarks: DayMarks { DayMarks(marks.mapValues { Set($0.filter { $0.value > 0 }.keys) }.filter { !$0.value.isEmpty }) }

    var goalPlans: GoalPlans {
        GoalPlans(words.compactMapValues { fields in
            let said = fields.compactMapValues(\.text)
            return said.isEmpty || said[Self.reviewed] != nil ? nil : Self.plan(said)
        })
    }

    var reviewed: String { words[Self.mine]?[Self.reviewed]?.text ?? "" }

    // A plan as separate fields, so changing its reason here and its habit there keeps both.

    private static let blank = object(GoalPlan())

    private static func object(_ plan: GoalPlan) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(plan))) as? [String: Any] ?? [:]
    }

    private static func text(_ value: Any) -> String? {
        (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])).map { String(decoding: $0, as: UTF8.self) }
    }

    private static func fields(_ plan: GoalPlan) -> [String: String] {
        let empty = blank.compactMapValues(text)
        return object(plan).compactMapValues(text).filter { $0.value != empty[$0.key] }
    }

    private static func plan(_ said: [String: String]) -> GoalPlan? {
        let values = said.compactMapValues { try? JSONSerialization.jsonObject(with: Data($0.utf8), options: .fragmentsAllowed) }
        return (try? JSONSerialization.data(withJSONObject: blank.merging(values) { $1 })).flatMap { try? JSONDecoder().decode(GoalPlan.self, from: $0) }
    }
}
