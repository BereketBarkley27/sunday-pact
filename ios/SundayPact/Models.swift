import Foundation

struct PactState: Codable {
    let me: Me
    let group: PactGroup
    let members: [Member]
    let goals: [Goal]
    let today: String
    let next: String
    let round: Round?
    let dares: [Dare]
    let badges: Badges
    let streak: [Sunday]
    let boosts: Boosts
    let year: Int
    let review: Review?
    let quiet: Int  // Sundays in a row without a post, before this one

    func index(of id: String) -> Int { members.firstIndex { $0.id == id } ?? 0 }

    /// One open dare per friend at a time.
    func canDare(_ id: String) -> Bool {
        guard id != me.id, round != nil, let friend = members.first(where: { $0.id == id }) else { return false }
        return !dares.contains { !$0.mine && $0.to == friend.name }
    }

    var onBreak: Bool { !goals.isEmpty && goals.allSatisfy(\.paused) }
}

struct Me: Codable {
    let id: String
    let name: String
    let creator: Bool
}

struct PactGroup: Codable {
    let name: String
    let stake: String
    let invite: String?
    let full: Bool
}

struct Member: Codable, Identifiable {
    let id: String
    let name: String
    let goals: Int
    let blocked: Bool  // by me; people aren't told when someone blocks them
}

struct Goal: Codable, Identifiable {
    let id: String
    let text: String
    let weekly: String
    let hidden: Bool
    let status: String
    let shape: String
    let small: String
    let year: [Week]

    var kept: Int { year.filter { $0.kept == true }.count }
    var answered: Int { year.filter { $0.kept != nil }.count }
    var summary: String {
        answered == 0 ? "Your first leaf is waiting" : "Kept \(kept) of \(answered) \(answered == 1 ? "week" : "weeks")"
    }
    var paused: Bool { status == "paused" }
}

/// How one Sunday went for one resolution. `kept` is nil when nothing was posted.
struct Week: Codable {
    let sunday: String
    let kept: Bool?
}

/// Last month, shown from the first Sunday of a new one.
struct Review: Codable {
    struct Line: Codable, Identifiable {
        let id: String
        let text: String
        let kept: Int
        let of: Int
    }
    let month: String
    let goals: [Line]
}

struct Round: Codable {
    let sunday: String
    let unlocked: Bool
    let isIn: Bool
    let posted: Bool
    let total: Int
    let target: Int
    let kept: Int?
    let people: [Person]
    let watcher: Watcher?
    let buddy: Buddy?

    enum CodingKeys: String, CodingKey {
        case sunday, unlocked, posted, total, target, kept, people, watcher, buddy
        case isIn = "in"
    }

    var bloomed: Bool { total > 0 && (kept ?? 0) >= target }
    var mine: Person? { people.first(where: \.mine) }
    var waiting: [Person] { people.filter { !$0.posted } }
}

struct Person: Codable, Identifiable {
    let post: String
    let id: String
    let name: String
    let mine: Bool
    let posted: Bool
    let open: Bool
    let promises: [Promise]
    let note: String?
    let replies: [Reply]?
    let cheered: Bool?
    let cheers: [String]?
}

struct Promise: Codable {
    let entry: String?
    let text: String
    let weekly: String
    let small: String?
    let misses: Int?  // weeks in a row this same promise was missed, before this one; only on mine
    let kept: Bool?
}

struct Reply: Codable {
    let who: String
    let text: String
}

struct Watcher: Codable {
    let name: String
    let nudge: String?
}

struct Buddy: Codable {
    let id: String
    let nudge: String?
    let streak: Int  // times in a row the two of you both posted as buddies
}

/// One tap of encouragement between Sundays.
struct Boosts: Codable {
    let open: Bool
    let sent: [String]
    let from: [String]
}

struct Dare: Codable, Identifiable {
    let id: String
    let from: String
    let to: String
    let mine: Bool
    let text: String
    let status: String
}

struct Badges: Codable {
    let leaf, honest, buddy, dare, back, steady: Bool
}

struct Sunday: Codable {
    let sunday: String
    let bloom: Bool
    let kept, total: Int
}

struct Invite: Codable {
    let group: String
    let names: [String]
    let first: String
}

/// Dates travel as yyyy-MM-dd and belong to the group's calendar, so they are read and shown without time zones.
enum Day {
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.locale = format == "yyyy-MM-dd" ? Locale(identifier: "en_US_POSIX") : .current
        f.dateFormat = format
        return f
    }

    static func long(_ day: String) -> String {
        guard let date = formatter("yyyy-MM-dd").date(from: day) else { return day }
        return formatter("EEEE, MMMM d").string(from: date)
    }

    static func short(_ day: String) -> String {
        guard let date = formatter("yyyy-MM-dd").date(from: day) else { return day }
        return formatter("MMMM d").string(from: date)
    }

    static func letter(_ day: String) -> String {
        guard let date = formatter("yyyy-MM-dd").date(from: day) else { return "" }
        return formatter("EEEEE").string(from: date)
    }

    static func isSunday(_ day: String) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return formatter("yyyy-MM-dd").date(from: day).map { calendar.component(.weekday, from: $0) == 1 } ?? false
    }

    /// Monday to this Sunday.
    static func week(ending sunday: String) -> [String] { (0..<7).map { Pact.shift(sunday, by: $0 - 6) } }

    static func between(_ one: String, _ two: String) -> Int {
        let f = formatter("yyyy-MM-dd")
        guard let a = f.date(from: one), let b = f.date(from: two) else { return 0 }
        return Int((b.timeIntervalSince(a) / 86400).rounded())
    }

    /// "2027-03" to "March"
    static func month(_ month: String) -> String {
        guard let date = formatter("yyyy-MM-dd").date(from: "\(month)-01") else { return month }
        return formatter("LLLL").string(from: date)
    }

    /// January to December, as single letters.
    static var monthLetters: [String] { formatter("yyyy").veryShortStandaloneMonthSymbols }

    /// Every Sunday of a year, by month.
    static func sundays(in year: Int) -> [[String]] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return (1...12).map { month in
            (1...31).compactMap { day in
                let parts = DateComponents(year: year, month: month, day: day)
                guard let date = calendar.date(from: parts), calendar.component(.month, from: date) == month,
                      calendar.component(.weekday, from: date) == 1 else { return nil }
                return String(format: "%04d-%02d-%02d", year, month, day)
            }
        }
    }

    static var today: String {
        let f = formatter("yyyy-MM-dd")
        f.timeZone = .current
        return f.string(from: .now)
    }

    /// The next few Sundays someone can start on. In December, the first one offered is in January.
    static func upcomingSundays(from now: Date = .now, count: Int = 4) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let out = DateFormatter()
        out.calendar = calendar
        out.locale = Locale(identifier: "en_US_POSIX")
        out.dateFormat = "yyyy-MM-dd"
        var day = now
        if calendar.component(.month, from: now) == 12,
           let newYear = calendar.date(from: DateComponents(year: calendar.component(.year, from: now), month: 12, day: 31)) {
            day = newYear
        }
        var found: [String] = []
        while found.count < count, let next = calendar.nextDate(after: day, matching: DateComponents(weekday: 1), matchingPolicy: .nextTime) {
            found.append(out.string(from: next))
            day = next
        }
        return found
    }
}
