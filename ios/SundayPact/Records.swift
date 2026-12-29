import Foundation

/// What the group keeps in iCloud: one record for the group, and one for each person.
/// Each phone writes only its own person's record, so two people can never overwrite each other. Even removing someone is
/// written in the record of whoever did it, and every phone carries it out. Everything else, such as
/// buddies, scores and streaks, is worked out from these records the same way on every phone. See Rules.swift.
struct GroupRecord: Codable, Equatable {
    var name, stake: String
    var tz: String
    var first: String  // the first Sunday, yyyy-MM-dd
}

struct MemberRecord: Codable, Equatable, Identifiable {
    struct Goal: Codable, Equatable {
        struct Version: Codable, Equatable {
            var at: Date
            var weekly: String
            var hidden = false
            var status = "active"  // active, paused, dropped
        }
        let id: String
        var text: String
        var shape: String
        var versions: [Version]  // oldest first; a Sunday uses the one in force as it began
        var now: Version { versions[versions.count - 1] }
    }

    struct Post: Codable, Equatable {
        let sunday: String
        let at: Date
        var note: String
        let kept: [String: Bool]  // by goal
    }

    struct Nudge: Codable, Equatable {
        let sunday: String
        let at: Date
        let text: String
    }

    struct Cheer: Codable, Equatable {
        let post: String
        let at: Date
    }

    struct Reply: Codable, Equatable {
        let post: String
        let at: Date
        let text: String
    }

    struct Boost: Codable, Equatable {
        let sunday, to: String
        let at: Date
    }

    struct Dare: Codable, Equatable {
        let id, to: String
        let at: Date
        let text: String
    }

    struct Answer: Codable, Equatable {
        let dare: String
        var status: String  // accepted, passed, done
        var at: Date
    }

    struct Block: Codable, Equatable {
        let who: String
        let from: Date
        var until: Date?
    }

    struct Removal: Codable, Equatable {
        let who: String
        let at: Date
    }

    let id: String
    var name: String
    let joined: Date
    var left: Date?
    var removed: Bool?  // by whoever started the group, so the old invite link won’t let them back in
    var goals: [Goal] = []
    var posts: [Post] = []
    var nudges: [Nudge] = []
    var cheers: [Cheer] = []
    var replies: [Reply] = []
    var boosts: [Boost] = []
    var dares: [Dare] = []  // the ones I sent
    var answers: [Answer] = []  // to dares I was sent
    var blocks: [Block] = []
    var removals: [Removal] = []  // people I removed, while I ran the group

    init(id: String, name: String, joined: Date) {
        (self.id, self.name, self.joined) = (id, name, joined)
    }

    /// Keeps the group's score history, but none of the words of someone who left.
    mutating func erase(at now: Date) {
        left = now
        name = "Former member"
        for i in goals.indices {
            goals[i].text = ""
            for j in goals[i].versions.indices { goals[i].versions[j].weekly = "" }
        }
        for i in posts.indices { posts[i].note = "" }
        for i in blocks.indices where blocks[i].until == nil { blocks[i].until = now }  // past buddies were picked with these
        (nudges, cheers, replies, boosts, dares, answers) = ([], [], [], [], [], [])
    }

    /// Words only ever show for the current Sunday, so old ones don't pile up.
    mutating func tidy(before old: Date, sunday: String) {
        cheers.removeAll { $0.at < old }
        replies.removeAll { $0.at < old }
        boosts.removeAll { $0.at < old }
        nudges = nudges.map { $0.at < old ? Nudge(sunday: $0.sunday, at: $0.at, text: "") : $0 }
        for i in posts.indices where posts[i].sunday < sunday && posts[i].at < old { posts[i].note = "" }
    }
}

/// Everything someone can do to the group.
enum PactChange {
    struct Answer {
        let goal: String
        let kept: Bool
        var plan: String?  // shrink, same, pause, drop
        var weekly: String?
    }
    case addGoal(text: String, weekly: String?, hidden: Bool = false)
    case editGoal(String, weekly: String? = nil, hidden: Bool? = nil, status: String? = nil)
    case rest(Bool)
    case checkIn([Answer], note: String)
    case nudge(String)
    case boost(String)
    case cheer(post: String, on: Bool)
    case reply(post: String, text: String)
    case dare(to: String, text: String)
    case answerDare(String, status: String)
    case block(String, on: Bool)
    case remove(String)
}

struct PactError: LocalizedError, Equatable {
    enum Kind { case refused, badWords, signedOut, badInvite }
    var kind = Kind.refused
    let message: String
    var errorDescription: String? { message }

    init(_ message: String, _ kind: Kind = .refused) { (self.message, self.kind) = (message, kind) }
}
