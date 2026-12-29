import Foundation

/// The group as this phone knows it, and the rules everyone's phone follows.
struct Pact {
    static let mostMembers = 10, mostGoals = 10, targetShare = 0.6

    var group: GroupRecord
    var members: [MemberRecord]
    var invite: String?

    /// What to suggest for each kind of resolution: this week, and something smaller.
    static let shapes: [String: (week: String, small: String)] = [
        "stop": ("Swap it for something else 3 times", "Swap it for something else once"),
        "habit": ("Do it 3 times", "Do it once"),
        "number": ("Move it forward once and log it", "Just log where I am"),
        "project": ("One hour on the next step", "15 minutes on the next step"),
    ]

    static func shape(of text: String) -> String {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        if has(#"\b(stop|quit|less|no more|cut|avoid|give up|reduce|limit)\b"#) { return "stop" }
        if has(#"\b(every|daily|week|weekly|times|each|more)\b"#) { return "habit" }
        if has(#"\d|\bsave\b"#) { return "number" }
        if has(#"\b(finish|launch|build|write|make|learn|start|create)\b"#) { return "project" }
        return "habit"
    }

    // The group's calendar

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: group.tz) ?? .gmt
        return c
    }

    func day(_ date: Date) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }

    /// Midnight in the group's time zone.
    func start(_ day: String) -> Date {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let date = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return .distantFuture }
        return calendar.startOfDay(for: date)
    }

    static func shift(_ day: String, by days: Int) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .gmt
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let date = c.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              let moved = c.date(byAdding: .day, value: days, to: date) else { return day }
        let q = c.dateComponents([.year, .month, .day], from: moved)
        return String(format: "%04d-%02d-%02d", q.year!, q.month!, q.day!)
    }

    func sundays(_ now: Date) -> [String] {
        let today = day(now)
        var out: [String] = [], next = group.first
        while next <= today && out.count < 5000 {
            out.append(next)
            next = Pact.shift(next, by: 7)
        }
        return out
    }

    // People

    /// Everyone ever in the group, in the order they joined. Every phone sorts the same way.
    var everyone: [MemberRecord] { members.sorted { ($0.joined, $0.id) < ($1.joined, $1.id) } }
    var crew: [MemberRecord] { everyone.filter { $0.left == nil } }
    func member(_ id: String) -> MemberRecord? { members.first { $0.id == id } }

    /// Someone who comes back after leaving gets a new id: theirs, then a dot and a number.
    static func person(_ id: String) -> String { id.components(separatedBy: ".")[0] }

    /// Carries out the removals, which are written in the record of whoever ran the group at the time.
    mutating func settle() {
        let removals = everyone.flatMap { m in m.removals.map { (by: m.id, $0.who, $0.at) } }.sorted { ($0.2, $0.1) < ($1.2, $1.1) }
        for (by, who, at) in removals {
            guard by != who, by == everyone.first(where: { $0.joined <= at && $0.left.map { $0 >= at } ?? true })?.id,
                  let i = members.firstIndex(where: { $0.id == who }) else { continue }
            if members[i].left.map({ $0 > at }) ?? true { members[i].erase(at: at) }
            members[i].removed = true
        }
    }

    /// Everyone I blocked, and everyone who blocked me.
    func apart(from me: String) -> Set<String> {
        let mine = Set((member(me)?.blocks ?? []).filter { $0.until == nil }.map(\.who))
        return mine.union(members.filter { $0.blocks.contains { $0.who == me && $0.until == nil } }.map(\.id))
            .intersection(crew.map(\.id))  // nothing is left to hide of someone who left
    }

    private var blocks: [(pair: Set<String>, from: Date, until: Date?)] {
        members.flatMap { m in m.blocks.map { ([m.id, $0.who], $0.from, $0.until) } }
    }

    /// Give everyone someone to check on, and someone checking on them. `apart` holds the pairs who can't be buddies.
    static func pairUp(_ ids: [String], turn: Int, apart: Set<Set<String>>) -> [String: String] {
        let n = ids.count
        guard n > 1 else { return [:] }
        let ring = (0..<n).map { i in (0..<(n - 1)).map { k in ids[(i + 1 + (turn + k) % (n - 1)) % n] } }  // friends in turn order
        for k in 0..<(n - 1) where (0..<n).allSatisfy({ !apart.contains([ids[$0], ring[$0][k]]) }) {
            return Dictionary(uniqueKeysWithValues: (0..<n).map { (ids[$0], ring[$0][k]) })
        }
        var watcher: [String: Int] = [:]  // no simple rotation works, so match as many as possible
        func place(_ i: Int, _ tried: inout Set<String>) -> Bool {
            for friend in ring[i] where !apart.contains([ids[i], friend]) && !tried.contains(friend) {
                tried.insert(friend)
                if watcher[friend] == nil || place(watcher[friend]!, &tried) {
                    watcher[friend] = i
                    return true
                }
            }
            return false
        }
        for i in 0..<n {
            var tried: Set<String> = []
            _ = place(i, &tried)
        }
        return Dictionary(uniqueKeysWithValues: watcher.map { (ids[$0.value], $0.key) })
    }

    // Sundays

    struct Slot {
        struct Entry { let goal, text, weekly: String; let kept: Bool? }
        let id: String  // the member
        let entries: [Entry]
        let post: MemberRecord.Post?
        var buddy: String?
    }

    struct SundayRound {
        let sunday: String
        var slots: [Slot]
        func slot(_ id: String) -> Slot? { slots.first { $0.id == id } }
        var total: Int { slots.map(\.entries.count).reduce(0, +) }
        var kept: Int { slots.flatMap(\.entries).filter { $0.kept == true }.count }
        var target: Int { Int((Double(total) * Pact.targetShare - 1e-9).rounded(.up)) }
        var bloom: Bool { total > 0 && kept >= target }
        var waiting: Bool { slots.contains { $0.post == nil } }
    }

    static func postID(_ member: String, _ sunday: String) -> String { "\(member)|\(sunday)" }

    /// Every Sunday so far. Promises are the ones that stood as each Sunday began, so later edits never rewrite history.
    func rounds(_ now: Date) -> [SundayRound] {
        let everyone = everyone, blocks = blocks
        return sundays(now).enumerated().map { turn, sunday in
            let open = start(sunday), end = start(Pact.shift(sunday, by: 7))
            var slots: [Slot] = everyone.compactMap { m in
                if let left = m.left, left < open { return nil }
                let post = m.posts.first { $0.sunday == sunday }
                let entries: [Slot.Entry] = m.goals.compactMap { g in
                    guard let v = g.versions.last(where: { $0.at < open }), v.status == "active" else { return nil }
                    return .init(goal: g.id, text: g.text, weekly: v.weekly, kept: post?.kept[g.id])
                }
                return entries.isEmpty ? nil : Slot(id: m.id, entries: entries, post: post)
            }
            let standing = Set(blocks.filter { $0.from < open && ($0.until ?? .distantFuture) >= open }.map(\.pair))
            let buddies = Pact.pairUp(slots.map(\.id), turn: turn, apart: standing)
            let split = Set(blocks.filter { $0.from >= open && $0.from < end }.map(\.pair))  // blocked during this week
            // Someone who left without posting no longer counts against that Sunday.
            let gone = Set(everyone.filter { m in m.left.map { $0 >= open && $0 < end } == true && !m.posts.contains { $0.sunday == sunday } }.map(\.id))
            slots.removeAll { gone.contains($0.id) }
            for i in slots.indices {
                guard let buddy = buddies[slots[i].id], !gone.contains(buddy), !split.contains([slots[i].id, buddy]) else { continue }
                slots[i].buddy = buddy
            }
            return SundayRound(sunday: sunday, slots: slots)
        }
    }

    /// open, accepted, passed or done. Leaving or blocking calls off a dare that isn't finished.
    private func status(_ dare: MemberRecord.Dare, from: String) -> String {
        let answer = member(dare.to)?.answers.first { $0.dare == dare.id }
        if answer?.status == "done" { return "done" }
        if member(dare.to)?.left != nil || member(from)?.left != nil { return "passed" }
        if blocks.contains(where: { $0.pair == [from, dare.to] && $0.from >= dare.at }) { return "passed" }
        return answer?.status ?? "open"
    }

    // What one person may see

    func state(for me: String, now: Date) throws -> PactState {
        guard let mine = member(me), mine.left == nil else { throw PactError("You’re no longer in this group.", .signedOut) }
        let rounds = rounds(now), r = rounds.last, today = day(now), crew = crew, apart = apart(from: me)
        let names = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.name) })
        let ahead = r.map { Pact.shift($0.sunday, by: 7) } ?? group.first
        let year = Int((r?.sunday ?? ahead).prefix(4)) ?? 0  // turns over on the first Sunday of January
        let mySlots = rounds.compactMap { r in r.slot(me).map { (sunday: r.sunday, slot: $0) } }
        // My own promises, oldest first. This week joins once I have posted.
        let past = mySlots.filter { $0.sunday != r?.sunday || $0.slot.post != nil }
            .flatMap { s in s.slot.entries.map { (sunday: s.sunday, entry: $0) } }
        let goals = mine.goals.filter { $0.now.status != "dropped" }.map { g in
            Goal(id: g.id, text: g.text, weekly: g.now.weekly, hidden: g.now.hidden, status: g.now.status, shape: g.shape,
                 small: Pact.shapes[g.shape]?.small ?? "",
                 year: past.filter { $0.entry.goal == g.id && $0.sunday.hasPrefix("\(year)-") }.map { Week(sunday: $0.sunday, kept: $0.entry.kept) })
        }
        let midweek = r?.sunday != today
        let week = midweek ? ahead : r!.sunday  // on Sunday, the encouragement sent before it still shows
        let boosts = members.flatMap { m in m.boosts.filter { $0.sunday == week }.map { (from: m.id, boost: $0) } }.sorted { $0.boost.at < $1.boost.at }
        let dares = members.flatMap { m in m.dares.map { (from: m.id, dare: $0) } }.sorted { $0.dare.at < $1.dare.at }
        let unlocked = r.map { $0.slot(me).map { $0.post != nil } ?? true } ?? false
        return PactState(
            me: Me(id: me, name: mine.name, creator: me == crew.first?.id),
            group: PactGroup(name: group.name, stake: group.stake, invite: invite, full: crew.count >= Pact.mostMembers),
            members: crew.map { m in Member(id: m.id, name: m.name, goals: m.goals.filter { $0.now.status == "active" }.count,
                                            blocked: mine.blocks.contains { $0.who == m.id && $0.until == nil }) },
            goals: goals, today: today, next: ahead,
            round: r.map { round($0, all: rounds, me: me, unlocked: unlocked, apart: apart, names: names, past: past) },
            dares: dares.compactMap { from, dare in
                let status = status(dare, from: from)
                guard dare.to == me || from == me, status == "open" || status == "accepted" else { return nil }
                return Dare(id: dare.id, from: names[from] ?? "", to: names[dare.to] ?? "", mine: dare.to == me, text: dare.text, status: status)
            },
            badges: badges(mine, mySlots.map(\.slot), rounds),
            streak: rounds.filter { $0.sunday != r?.sunday || (unlocked && $0.total > 0 && ($0.bloom || !$0.waiting)) }
                .map { Sunday(sunday: $0.sunday, bloom: $0.bloom, kept: $0.kept, total: $0.total) },
            boosts: Boosts(open: midweek, sent: boosts.filter { $0.from == me }.map(\.boost.to),
                           from: boosts.filter { $0.boost.to == me && !apart.contains($0.from) }.map { names[$0.from] ?? "" }),
            year: year, review: review(goals, past.map { ($0.sunday, $0.entry.goal, $0.entry.kept) }, r?.sunday),
            quiet: quiet(mySlots, r?.sunday))
    }

    private func round(_ r: SundayRound, all: [SundayRound], me: String, unlocked: Bool, apart: Set<String>, names: [String: String],
                       past: [(sunday: String, entry: Slot.Entry)]) -> Round {
        let people = r.slots.map { slot -> Person in
            let mine = slot.id == me, posted = slot.post != nil, open = posted && (unlocked || mine), post = Pact.postID(slot.id, r.sunday)
            let quiet = apart.contains(slot.id)  // their leaves still count for the group, but not a word gets through
            let goals = Dictionary(uniqueKeysWithValues: (member(slot.id)?.goals ?? []).map { ($0.id, $0) })
            let cheers = members.filter { !apart.contains($0.id) }.flatMap { m in m.cheers.filter { $0.post == post }.map { (m.id, $0.at) } }.sorted { $0.1 < $1.1 }
            let replies = members.filter { !apart.contains($0.id) }.flatMap { m in m.replies.filter { $0.post == post }.map { (m.id, $0) } }.sorted { $0.1.at < $1.1.at }
            return Person(
                post: post, id: slot.id, name: names[slot.id] ?? "", mine: mine, posted: posted, open: open,
                promises: slot.entries.map { e in
                    let show = mine || !(quiet || goals[e.goal]?.now.hidden == true)
                    return Promise(entry: mine ? e.goal : nil, text: show ? e.text : "Private promise", weekly: show ? e.weekly : "",
                                   small: mine ? Pact.shapes[goals[e.goal]?.shape ?? ""]?.small : nil,
                                   misses: mine && !posted ? misses(past, e) : nil, kept: open ? e.kept : nil)
                },
                note: !open ? nil : quiet ? "" : slot.post?.note,
                replies: !open ? nil : quiet ? [] : replies.map { Reply(who: names[$0.0] ?? "", text: $0.1.text) },
                cheered: open ? cheers.contains { $0.0 == me } : nil,
                cheers: open ? cheers.map { names[$0.0] ?? "" } : nil)
        }
        let mine = r.slot(me)
        func nudge(_ id: String) -> String? { member(id)?.nudges.last { $0.sunday == r.sunday }?.text }
        return Round(
            sunday: r.sunday, unlocked: unlocked, isIn: mine != nil, posted: mine?.post != nil, total: r.total, target: r.target,
            kept: unlocked ? r.kept : nil, people: people,
            watcher: r.slots.last { $0.buddy == me }.map { Watcher(name: names[$0.id] ?? "", nudge: nudge($0.id)) },
            buddy: mine?.buddy.map { Buddy(id: $0, nudge: nudge(me), streak: pairStreak(me, $0, all)) })
    }

    /// How many weeks in a row, before this one, I missed this same promise. Changing the promise starts over.
    private func misses(_ past: [(sunday: String, entry: Slot.Entry)], _ entry: Slot.Entry) -> Int {
        past.reversed().filter { $0.entry.goal == entry.goal }.prefix { $0.entry.kept == false && $0.entry.weekly == entry.weekly }.count
    }

    /// From the first Sunday of a month until the next one: how last month went, for each resolution I still have.
    private func review(_ goals: [Goal], _ past: [(sunday: String, goal: String, kept: Bool?)], _ sunday: String?) -> Review? {
        guard let sunday, let day = Int(sunday.suffix(2)), day <= 7 else { return nil }
        let last = String(Pact.shift(sunday, by: -day).prefix(7))
        let lines = goals.compactMap { g -> Review.Line? in
            let weeks = past.filter { $0.goal == g.id && $0.sunday.hasPrefix(last) }.compactMap(\.kept)
            return weeks.isEmpty ? nil : .init(id: g.id, text: g.text, kept: weeks.filter { $0 }.count, of: weeks.count)
        }
        return lines.isEmpty ? nil : Review(month: last, goals: lines)
    }

    /// How many Sundays in a row, before this one, I was in and never posted. A break, or a post, ends the run.
    private func quiet(_ mine: [(sunday: String, slot: Slot)], _ sunday: String?) -> Int {
        guard let sunday else { return 0 }
        let posted = Dictionary(uniqueKeysWithValues: mine.map { ($0.sunday, $0.slot.post != nil) })
        if posted[sunday] == true { return 0 }
        var run = 0, day = Pact.shift(sunday, by: -7)
        while posted[day] == false { (run, day) = (run + 1, Pact.shift(day, by: -7)) }
        return run
    }

    /// How many times in a row these two both posted when they were buddies, whichever of them was checking on the other.
    private func pairStreak(_ a: String, _ b: String, _ rounds: [SundayRound]) -> Int {
        var run = 0
        for r in rounds.reversed() {
            guard let one = r.slot(a), let two = r.slot(b), one.buddy == b || two.buddy == a else { continue }
            if one.post != nil && two.post != nil { run += 1 } else if r.sunday != rounds.last?.sunday { break }  // this week is still open
        }
        return run
    }

    private func badges(_ mine: MemberRecord, _ slots: [Slot], _ rounds: [SundayRound]) -> Badges {
        let kept = slots.flatMap(\.entries).compactMap(\.kept)
        let helped = rounds.contains { r in
            guard let buddy = r.slot(mine.id)?.buddy, let theirs = r.slot(buddy)?.post, let nudge = mine.nudges.last(where: { $0.sunday == r.sunday }) else { return false }
            return theirs.at > nudge.at
        }
        let posted = slots.map { $0.post != nil }
        return Badges(leaf: kept.contains(true), honest: kept.contains(false), buddy: helped, dare: mine.answers.contains { $0.status == "done" },
                      back: zip(posted, posted.dropFirst()).contains { !$0 && $1 },
                      steady: posted.indices.contains { $0 + 4 <= posted.count && posted[$0..<($0 + 4)].allSatisfy { $0 } })
    }

    // Changes

    /// A new person, if there is room and the name is free.
    mutating func join(id: String, name: String, now: Date) throws {
        let name = try Pact.kind(name, 24), person = Pact.person(id)
        guard !members.contains(where: { $0.removed == true && Pact.person($0.id) == person }) else { throw PactError("You were removed from this group.") }
        guard crew.count < Pact.mostMembers else { throw PactError("This group is full.") }
        guard !crew.contains(where: { $0.name.lowercased() == name.lowercased() }) else { throw PactError("Someone in the group already uses that name.") }
        members.append(MemberRecord(id: id, name: name, joined: now))
    }

    static func kind(_ text: String, _ most: Int, least: Int = 1, quitting: Bool = false) throws -> String {
        let text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(most))
        guard text.count >= least else { throw PactError("Please write something first.") }
        guard !Words.objectionable(text, quitting: quitting) else { throw PactError("Some of those words aren’t okay here. Please rewrite it.", .badWords) }
        return text
    }

    /// Checks one change by `me` and makes it. Returns the ids of the records to save.
    mutating func apply(_ change: PactChange, by me: String, now: Date) throws {
        guard let at = members.firstIndex(where: { $0.id == me && $0.left == nil }) else { throw PactError("You’re no longer in this group.", .signedOut) }
        var mine = members[at]
        let rounds = rounds(now), r = rounds.last, slot = r?.slot(me)

        func friend(_ id: String) throws {
            guard id != me, crew.contains(where: { $0.id == id }), !apart(from: me).contains(id) else { throw PactError("Pick a friend in your group.") }
        }
        /// The owner of a posted check-in that I have earned the right to see.
        func visible(_ post: String) throws -> String {
            guard let r, let theirs = r.slots.first(where: { Pact.postID($0.id, r.sunday) == post }), theirs.post != nil,
                  slot == nil || slot?.post != nil, !apart(from: me).contains(theirs.id) else { throw PactError("That update isn’t available.") }
            return theirs.id
        }
        /// Whoever is giving something up can say what it is.
        func quits(_ id: String) -> Bool { mine.goals.contains { $0.id == id && $0.shape == "stop" } }

        func edit(_ id: String, _ update: (inout MemberRecord.Goal.Version) -> Void) -> Bool {
            guard let i = mine.goals.firstIndex(where: { $0.id == id && $0.now.status != "dropped" }) else { return false }
            var next = mine.goals[i].now
            update(&next)
            next.at = now
            mine.goals[i].versions.append(next)
            return true
        }

        switch change {
        case .addGoal(let text, let weekly, let hidden):
            let shape = Pact.shape(of: text), quitting = shape == "stop"
            let text = try Pact.kind(text, 80, quitting: quitting), weekly = try weekly.map { try Pact.kind($0, 80, quitting: quitting) }
            guard mine.goals.filter({ $0.now.status != "dropped" }).count < Pact.mostGoals else { throw PactError("Ten resolutions is the limit. Remove one first.") }
            mine.goals.append(.init(id: UUID().uuidString, text: text, shape: shape, versions: [.init(at: now, weekly: weekly ?? Pact.shapes[shape]!.week, hidden: hidden)]))
        case .editGoal(let id, let weekly, let hidden, let status):
            let weekly = try weekly.map { try Pact.kind($0, 80, quitting: quits(id)) }
            guard edit(id, { v in
                v.weekly = weekly ?? v.weekly
                v.hidden = hidden ?? v.hidden
                v.status = status ?? v.status
            }) else { throw PactError("That resolution is gone.") }
        case .rest(let on):
            for g in mine.goals where g.now.status == (on ? "active" : "paused") { _ = edit(g.id) { $0.status = on ? "paused" : "active" } }
        case .checkIn(let answers, let note):
            let note = try Pact.kind(note, 280, least: 0, quitting: mine.goals.contains { $0.now.status == "active" && quits($0.id) })
            guard let r, let slot else { throw PactError("You have nothing to report this week.") }
            guard slot.post == nil else { throw PactError("You already posted this week.") }
            guard answers.map(\.goal).sorted() == slot.entries.map(\.goal).sorted() else { throw PactError("Answer every promise first.") }
            for a in answers where !a.kept {
                switch a.plan {
                case "same": break
                case "shrink":
                    guard let words = a.weekly else { throw PactError("Write the smaller promise.") }
                    let weekly = try Pact.kind(words, 80, quitting: quits(a.goal))
                    _ = edit(a.goal) { $0.weekly = weekly }
                case "pause": _ = edit(a.goal) { $0.status = "paused" }
                case "drop": _ = edit(a.goal) { $0.status = "dropped" }
                default: throw PactError("Choose what happens next for each promise you missed.")
                }
            }
            mine.posts.append(.init(sunday: r.sunday, at: now, note: note, kept: Dictionary(uniqueKeysWithValues: answers.map { ($0.goal, $0.kept) })))
        case .nudge(let text):
            let text = try Pact.kind(text, 280)
            guard let r, let buddy = slot?.buddy, !apart(from: me).contains(buddy) else { throw PactError("You don’t have a buddy this week.") }
            mine.nudges.removeAll { $0.sunday == r.sunday }
            mine.nudges.append(.init(sunday: r.sunday, at: now, text: text))
        case .boost(let to):
            try friend(to)
            guard r?.sunday != day(now) else { throw PactError("It’s Sunday. Cheer their update instead.") }
            let sunday = r.map { Pact.shift($0.sunday, by: 7) } ?? group.first
            if !mine.boosts.contains(where: { $0.sunday == sunday && $0.to == to }) { mine.boosts.append(.init(sunday: sunday, to: to, at: now)) }
        case .cheer(let post, let on):
            guard try visible(post) != me else { throw PactError("You can’t cheer yourself.") }
            if !on { mine.cheers.removeAll { $0.post == post } } else if !mine.cheers.contains(where: { $0.post == post }) { mine.cheers.append(.init(post: post, at: now)) }
        case .reply(let post, let text):
            let text = try Pact.kind(text, 200)
            _ = try visible(post)
            mine.replies.append(.init(post: post, at: now, text: text))
        case .dare(let to, let text):
            let text = try Pact.kind(text, 120)
            try friend(to)
            guard !mine.dares.contains(where: { $0.to == to && ["open", "accepted"].contains(status($0, from: me)) }) else { throw PactError("They still have a dare from you.") }
            mine.dares.append(.init(id: UUID().uuidString, to: to, at: now, text: text))
        case .answerDare(let id, let answer):
            guard let (from, dare) = members.lazy.compactMap({ m in m.dares.first { $0.id == id && $0.to == me }.map { (m.id, $0) } }).first,
                  status(dare, from: from) == (answer == "done" ? "accepted" : "open") else { throw PactError("That dare is gone.") }
            mine.answers.removeAll { $0.dare == id }
            mine.answers.append(.init(dare: id, status: answer, at: now))
        case .block(let who, let on):
            guard who != me, crew.contains(where: { $0.id == who }) else { throw PactError("They already left.") }
            let i = mine.blocks.firstIndex { $0.who == who && $0.until == nil }
            if on, i == nil { mine.blocks.append(.init(who: who, from: now)) } else if !on, let i { mine.blocks[i].until = now }
        case .remove(let who):
            guard who == me || me == crew.first?.id else { throw PactError("Only the person who started the group can do that.") }
            guard let i = members.firstIndex(where: { $0.id == who && $0.left == nil }) else { throw PactError("They already left.") }
            if who == me { members[i].erase(at: now) } else {
                members[at].removals.append(.init(who: who, at: now))
                settle()
            }
            return
        }
        if let r { mine.tidy(before: now.addingTimeInterval(-35 * 86400), sunday: r.sunday) }
        members[at] = mine
    }

    /// What the reporter can see of this person's words, and nothing more.
    func report(on who: String, by me: String, now: Date) throws -> String {
        let state = try state(for: me, now: now)
        guard who != me, let person = crew.first(where: { $0.id == who }) else { throw PactError("They already left.") }
        var lines = ["Person: \(who)", "Name: \(person.name)"]
        if who == crew.first?.id { lines += ["Group: \(group.name)", "Stake: \(group.stake)"] }
        for p in state.round?.people ?? [] {
            if p.id == who {
                lines += p.promises.filter { !$0.weekly.isEmpty }.map { "Promise: \($0.text) / \($0.weekly)" }
                if let note = p.note, !note.isEmpty { lines.append("Check-in: \(note)") }
            }
            lines += (p.replies ?? []).filter { $0.who == person.name }.map { "Reply to \(p.name): \($0.text)" }
        }
        if let watcher = state.round?.watcher, watcher.name == person.name, let nudge = watcher.nudge { lines.append("Buddy message: \(nudge)") }
        lines += person.dares.filter { $0.to == me }.suffix(5).map { "Dare: \($0.text)" }
        return lines.joined(separator: "\n")
    }
}
