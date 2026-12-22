import Foundation

struct PactState: Decodable {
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
}

struct Me: Decodable {
    let id: Int
    let name: String
    let creator: Bool
}

struct PactGroup: Decodable {
    let name: String
    let stake: String
    let invite: String
    let full: Bool
}

struct Member: Decodable, Identifiable {
    let id: Int
    let name: String
    let goals: Int
    let blocked: Bool  // by me; people aren't told when someone blocks them
}

struct Goal: Decodable, Identifiable {
    let id: Int
    let text: String
    let weekly: String
    let hidden: Bool
    let status: String
    let shape: String
    let small: String

    var paused: Bool { status == "paused" }
}

struct Round: Decodable {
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

struct Person: Decodable, Identifiable {
    let post: Int
    let id: Int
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

struct Promise: Decodable {
    let entry: Int?
    let text: String
    let weekly: String
    let small: String?
    let kept: Bool?
}

struct Reply: Decodable {
    let who: String
    let text: String
}

struct Watcher: Decodable {
    let name: String
    let nudge: String?
}

struct Buddy: Decodable {
    let id: Int
    let nudge: String?
    let streak: Int  // times in a row the two of you both posted as buddies
}

/// One tap of encouragement between Sundays.
struct Boosts: Decodable {
    let open: Bool
    let sent: [Int]
    let from: [String]
}

struct Dare: Decodable, Identifiable {
    let id: Int
    let from: String
    let to: String
    let mine: Bool
    let text: String
    let status: String
}

struct Badges: Decodable {
    let leaf, honest, buddy, dare, back, steady: Bool
}

struct Sunday: Decodable {
    let sunday: String
    let bloom: Bool
}

struct Invite: Decodable {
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
