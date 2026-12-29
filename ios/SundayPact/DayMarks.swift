import Foundation

/// The days I marked, by resolution. Private: only my own devices share them, see Linked.swift.
struct DayMarks {
    static let place = "dayMarks"
    private(set) var days: [String: Set<String>]

    init(_ days: [String: Set<String>]) { self.days = days }

    init(_ saved: Data) { days = (try? JSONDecoder().decode([String: Set<String>].self, from: saved)) ?? [:] }

    var data: Data { (try? JSONEncoder().encode(days)) ?? Data() }

    func has(_ goal: String, _ day: String) -> Bool { days[goal]?.contains(day) == true }

    /// Whether any of these resolutions has a mark at all.
    func any(_ goals: [String]) -> Bool { goals.contains { days[$0]?.isEmpty == false } }

    /// How many of these resolutions got something done that day.
    func count(on day: String, _ goals: [String]) -> Int { goals.filter { has($0, day) }.count }

    /// How many days of the week ending on this Sunday.
    func count(_ goal: String, week sunday: String) -> Int { Day.week(ending: sunday).filter { has(goal, $0) }.count }

    /// How many days of a month, "2027-01".
    func count(_ goal: String, month: String) -> Int { days[goal]?.filter { $0.hasPrefix(month) }.count ?? 0 }

    /// How many days of the year any of these resolutions got something done.
    func active(_ goals: [String], year: Int) -> Int {
        goals.reduce(into: Set<String>()) { $0.formUnion(days[$1] ?? []) }.filter { $0.hasPrefix("\(year)-") }.count
    }

    /// Weeks in a row with at least one mark, up to the one ending this Sunday. A week that has only begun doesn't break it.
    func run(_ goal: String, week sunday: String) -> Int {
        var week = count(goal, week: sunday) > 0 ? sunday : Pact.shift(sunday, by: -7), run = 0
        while count(goal, week: week) > 0 { (run, week) = (run + 1, Pact.shift(week, by: -7)) }
        return run
    }

    /// Keeps a little over a year.
    mutating func toggle(_ goal: String, _ day: String) {
        if days[goal, default: []].remove(day) == nil { days[goal, default: []].insert(day) }
        let old = Pact.shift(day, by: -400)
        for key in days.keys { days[key] = days[key]!.filter { $0 > old } }
    }

    func toggled(_ goal: String, _ day: String) -> Data {
        var copy = self
        copy.toggle(goal, day)
        return copy.data
    }

    /// How many days a week a promise asks for, if its words say: 3 for "Run 3 times", nothing for "Read 20 pages".
    static func target(of promise: String) -> Int? {
        let text = promise.lowercased()
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"\b(every ?day|daily|(every|each) (day|night|morning|evening)|a day|per day)\b"#) { return 7 }
        if has(#"\b(every )?weekdays?\b"#) { return 5 }
        let words = ["one", "two", "three", "four", "five", "six", "seven"]
        if let found = text.range(of: #"\b(\d+|one|two|three|four|five|six|seven) (more )?(times|days|nights|mornings|evenings)\b"#, options: .regularExpression) {
            let first = String(text[found].prefix { $0 != " " })
            guard let n = Int(first) ?? words.firstIndex(of: first).map({ $0 + 1 }), n > 0 else { return nil }
            return min(n, 7)
        }
        if has(#"\btwice\b"#) { return 2 }
        return has(#"\bonce\b"#) ? 1 : nil
    }
}

extension Day {
    /// Every day of a month, "2027-01", and how many blanks come before the 1st when weeks start on Monday.
    static func month(days month: String) -> (blanks: Int, days: [String]) {
        let days = (0..<31).map { Pact.shift("\(month)-01", by: $0) }.filter { $0.hasPrefix(month) }
        let sunday = Int(month.prefix(4)).flatMap { year in Int(month.suffix(2)).map { sundays(in: year)[$0 - 1][0] } } ?? ""
        return (7 - (Int(sunday.suffix(2)) ?? 7), days)
    }
}
