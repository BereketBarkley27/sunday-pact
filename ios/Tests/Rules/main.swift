// Checks the group's rules without a phone:
// swiftc ios/SundayPact/{Models,Records,Words,Rules,GroupKey,DayMarks,GoalPlan,Ledger}.swift ios/Tests/Rules/main.swift -o build/rules && build/rules
import Foundation

var failures = 0
func check(_ what: String, _ ok: Bool) {
    if !ok { failures += 1 }
    print(ok ? "ok    " : "FAILED", what)
}

/// A small group in New York whose first Sunday is January 3, 2027.
struct World {
    var pact = Pact(group: .init(name: "Us", stake: "Karaoke", tz: "America/New_York", first: "2027-01-03"), members: [])
    var now = Date(timeIntervalSince1970: 1_798_480_800)  // December 28, 2026

    init(_ names: String..., goals: [String] = ["Work out every week", "Launch my portfolio"]) {
        for name in names {
            now += 60
            try! pact.join(id: name, name: name, now: now)
            for g in goals { go(name, .addGoal(text: g, weekly: nil)) }
        }
    }

    mutating func at(_ day: String, _ hour: Double) { now = pact.start(day).addingTimeInterval(hour * 3600) }

    /// nil when it worked, or what went wrong.
    @discardableResult mutating func go(_ who: String, _ change: PactChange) -> String? {
        now += 1
        do { try pact.apply(change, by: who, now: now); return nil } catch { return error.localizedDescription }
    }

    @discardableResult mutating func post(_ who: String, _ kept: Bool..., note: String = "Honest note", plan: String = "same", weekly: String? = nil) -> String? {
        let entries = pact.rounds(now).last?.slot(who)?.entries ?? []
        return go(who, .checkIn(zip(entries, kept).map { .init(goal: $0.goal, kept: $1, plan: $1 ? nil : plan, weekly: weekly) }, note: note))
    }

    func see(_ who: String) -> PactState { try! pact.state(for: who, now: now) }
    func text(_ who: String) -> String { String(data: try! JSONEncoder().encode(see(who)), encoding: .utf8)! }
    func person(_ name: String, seenBy who: String) -> Person? { see(who).round?.people.first { $0.name == name } }
}

var w = World("Ana", "Ben")
w.at("2027-01-02", 23.5)
check("nothing opens on Saturday night in the group's time zone", w.see("Ana").round == nil && w.see("Ana").next == "2027-01-03")
w.at("2027-01-03", 0.5)
check("Sunday opens at midnight there", w.see("Ana").round?.sunday == "2027-01-03")

// Hidden results
w.at("2027-01-03", 18)
w.post("Ana", true, false)
let hidden = w.see("Ben").round!, ana = w.person("Ana", seenBy: "Ben")!
check("friends see that you posted, never how it went, until they post", ana.posted && !ana.open && ana.note == nil && ana.cheers == nil && ana.replies == nil
    && ana.promises.allSatisfy { $0.kept == nil && $0.misses == nil } && hidden.kept == nil && !w.text("Ben").contains("Honest note") && w.see("Ben").streak.isEmpty)
check("you can't cheer or reply to what you can't see", w.go("Ben", .cheer(post: ana.post, on: true)) != nil && w.go("Ben", .reply(post: ana.post, text: "hi")) != nil)
w.post("Ben", true, true)
check("posting opens everything", w.see("Ben").round?.kept == 3 && w.person("Ana", seenBy: "Ben")?.note == "Honest note" && w.see("Ben").streak.first?.bloom == true)
check("a check-in can't be posted twice", w.post("Ben", true, true) != nil)
w.go("Ana", .editGoal(w.see("Ana").goals[0].id, hidden: true))
check("a private resolution shows only its result", w.person("Ana", seenBy: "Ben")?.promises[0].text == "Private promise" && !String(data: try! JSONEncoder().encode(w.person("Ana", seenBy: "Ben")), encoding: .utf8)!.contains("Work out")
    && w.person("Ana", seenBy: "Ben")?.promises[0].kept == true)

// History never changes
let before = w.pact.rounds(w.now)[0].slots.map { $0.entries.map(\.weekly) }
w.go("Ben", .editGoal(w.see("Ben").goals[0].id, weekly: "Do it once"))
w.go("Ben", .addGoal(text: "Read", weekly: nil))
check("later edits don't rewrite a Sunday", w.pact.rounds(w.now)[0].slots.map { $0.entries.map(\.weekly) } == before)
w.at("2027-01-10", 12)
check("the next Sunday uses the new promise", w.see("Ben").round?.mine?.promises.map(\.weekly) == ["Do it once", "One hour on the next step", "Do it 3 times"])

// Words
let bad = Words.rot13("snttbg")
check("the filter knows the difference", ["Save $5,000", "Class at 7, then grape juice", "Read Dickens", "Visit Scunthorpe", "Therapist on Monday", "Kill it at the gym", "Raccoon photos",
    "This week was shit, honestly", "A b c practice"].allSatisfy { !Words.objectionable($0) }
    && [bad, bad.uppercased() + "s!", bad.replacingOccurrences(of: "a", with: "@"), bad.map(String.init).joined(separator: " "), Words.rot13("xvyy lbhefrys")].allSatisfy { Words.objectionable($0) })
let refused = [w.go("Ana", .addGoal(text: bad, weekly: nil)), w.go("Ana", .dare(to: "Ben", text: bad)), w.go("Ana", .nudge(bad)), w.post("Ana", true, true, note: bad),
               w.post("Ana", false, true, plan: "shrink", weekly: bad)]
check("every place people type is filtered, and nothing is half saved", refused.allSatisfy { $0?.contains("rewrite") == true } && w.see("Ana").round?.posted == false)

// Blocking
var b = World("Ana", "Ben", "Cy")
b.go("Ana", .dare(to: "Ben", text: "Sing"))
b.at("2027-01-03", 18)
for who in ["Ana", "Ben", "Cy"] { b.post(who, true, true, note: "From \(who)") }
b.go("Ana", .block("Ben", on: true))
check("blocking hides words both ways, but leaves still count", !b.text("Ana").contains("From Ben") && !b.text("Ben").contains("From Ana") && b.text("Cy").contains("From Ana") && b.see("Ana").round?.kept == 6)
check("the other person isn't told, and dares are called off", b.see("Ben").members.allSatisfy { !$0.blocked } && b.see("Ben").dares.isEmpty)
b.at("2027-01-10", 18)
check("blocked people are never buddies", b.see("Ana").round?.buddy?.id != "Ben" && b.see("Ben").round?.buddy?.id != "Ana")
check("only what the reporter can see is reported", (try! b.pact.report(on: "Ben", by: "Cy", now: b.now)).contains("Name: Ben") && !(try! b.pact.report(on: "Ben", by: "Cy", now: b.now)).contains("From Ben"))

// Leaving
var l = World("Ana", "Ben", "Cy")
l.at("2027-01-03", 18)
l.post("Ana", true, true, note: "Bye now")
check("only the person who started the group can remove someone", l.go("Ben", .remove("Cy")) != nil && l.go("Ana", .remove("Cy")) == nil)
check("someone removed is signed out", (try? l.pact.state(for: "Cy", now: l.now)) == nil && l.go("Cy", .rest(true)) != nil)
check("someone removed can't come back with the old link", (try? l.pact.join(id: "Cy.2", name: "Cy", now: l.now)) == nil)
l.go("Ana", .remove("Ana"))
check("a removal is written only by whoever did it, and every phone carries it out", { () -> Bool in
    var w = World("Ana", "Ben", "Cy")
    let before = w.pact.member("Cy")!, now = w.now.addingTimeInterval(60)
    try! w.pact.apply(.remove("Cy"), by: "Ana", now: now)
    var other = Pact(group: w.pact.group, members: [w.pact.member("Ana")!, w.pact.member("Ben")!, before])
    other.settle()
    let once = other
    other.settle()
    return other.members == w.pact.members && other.members == once.members && other.member("Cy")!.removed == true && other.member("Cy")!.name == "Former member"
}())
check("a removal by someone who doesn't run the group does nothing", { () -> Bool in
    var w = World("Ana", "Ben", "Cy")
    let i = w.pact.members.firstIndex { $0.id == "Ben" }!
    w.pact.members[i].removals = [.init(who: "Ana", at: w.now.addingTimeInterval(60)), .init(who: "Cy", at: w.now.addingTimeInterval(60))]
    w.pact.settle()
    return w.pact.crew.count == 3
}())
let kept = String(data: try! JSONEncoder().encode(l.pact.member("Ana")), encoding: .utf8)!
check("leaving erases every word, not only from the screen", !kept.contains("Bye now") && !kept.contains("portfolio") && !kept.contains("\"name\":\"Ana\"") && l.see("Ben").me.creator)
check("a Sunday already posted still counts", l.see("Ben").round?.total == 4)

check("someone who left on their own can come back", (try? l.pact.join(id: "Ana.2", name: "Ana", now: l.now)) != nil)

// Limits, and names
var n = World("Ana")
check("ten resolutions at most", (3...10).allSatisfy { n.go("Ana", .addGoal(text: "Number \($0)", weekly: nil)) == nil } && n.go("Ana", .addGoal(text: "One more", weekly: nil)) != nil)
check("no two people share a name", (try? n.pact.join(id: "x", name: "ana ", now: n.now)) == nil)
for i in 1..<10 { try! n.pact.join(id: "\(i)", name: "P\(i)", now: n.now) }
check("ten people at most", (try? n.pact.join(id: "x", name: "Extra", now: n.now)) == nil)

// Buddies
check("everyone gets a buddy, and everyone is someone's", (2...10).allSatisfy { n in
    let ids = (0..<n).map { "p\($0)" }
    return (0..<12).allSatisfy { turn in
        let all = Pact.pairUp(ids, turn: turn, apart: []), some = Pact.pairUp(ids, turn: turn, apart: [["p0", "p1"]])
        return Set(all.values).count == n && all.allSatisfy { $0 != $1 } && some.allSatisfy { Set([$0, $1]) != ["p0", "p1"] && $0 != $1 } && some.count == (n > 3 ? n : n == 3 ? 2 : 0)
    }
})

// Every phone agrees, whatever order iCloud hands over the records
var s = b.pact
let one = (try! JSONEncoder().encode(try! s.state(for: "Cy", now: b.now))).count
s.members.reverse()
check("the order records arrive in doesn't matter", one == (try! JSONEncoder().encode(try! s.state(for: "Cy", now: b.now))).count && s.rounds(b.now).last?.slots.map(\.buddy) == b.pact.rounds(b.now).last?.slots.map(\.buddy))
let copy = try! JSONDecoder().decode([MemberRecord].self, from: JSONEncoder().encode(b.pact.members))
check("records survive the trip to iCloud and back", copy == b.pact.members)

// Marked days
var days = DayMarks(Data())
for day in ["2027-01-04", "2027-01-06", "2027-01-12", "2027-01-31", "2027-02-01"] { days.toggle("a", day) }
days.toggle("b", "2027-01-06")
check("marked days are counted by week, month and year", days.count("a", week: "2027-01-10") == 2 && days.count("a", month: "2027-01") == 4 && days.active(["a", "b"], year: 2027) == 5 && days.count(on: "2027-01-06", ["a", "b"]) == 2)
check("weeks in a row allow for a week that has only begun", days.run("a", week: "2027-01-17") == 2 && days.run("a", week: "2027-01-24") == 2 && days.run("a", week: "2027-01-31") == 1 && days.run("b", week: "2027-02-07") == 0)
check("a mark can be taken back, and marks survive being saved", { days.toggle("b", "2027-01-06"); let again = DayMarks(days.data); return !again.has("b", "2027-01-06") && again.has("a", "2027-01-31") }())
check("only marks for resolutions I still have count", days.any(["a", "gone"]) && !days.any(["b", "gone"]))
check("a promise says how many days it needs", [("Do it 3 times", 3), ("Swap it for something else once", 1), ("Run twice", 2), ("three times a week", 3), ("Stretch every morning", 7), ("Walk twice a day", 7), ("Floss daily", 7), ("Cook 4 nights", 4), ("Do it 12 times", 7), ("No phone on weekdays", 5)].allSatisfy { DayMarks.target(of: $0) == $1 })
check("other numbers are not days", ["Run 3 miles", "Read 20 pages", "15 minutes on the next step", "One hour on the next step", "Just log where I am", "Do it 0 times"].allSatisfy { DayMarks.target(of: $0) == nil })
check("months line up under Monday to Sunday", { let j = Day.month(days: "2027-01"), f = Day.month(days: "2027-02"), a = Day.month(days: "2027-08"); return j.blanks == 4 && j.days.count == 31 && f.blanks == 0 && f.days.count == 28 && a.blanks == 6 }())
check("Sundays are found", Day.isSunday("2027-01-03") && !Day.isSunday("2027-01-04"))

// The plan behind a resolution
var plans = GoalPlans(GoalPlans(Data()).changed("a") { $0.why = "Energy"; $0.small = "10 minutes"; $0.reach = .stretch; $0.keep(.init(when: "Tired", then: "Walk")); $0.season = "2027-01"; $0.habit = .init(text: "Shoes out", month: "2027-01") })
check("a plan survives being saved, and others stay empty", plans["a"].why == "Energy" && plans["a"].reach == .stretch && plans["a"].snags.map(\.then) == ["Walk"] && plans["b"] == GoalPlan())
check("a removed resolution takes its plan with it", GoalPlans(plans.without("a"))["a"] == GoalPlan())
check("a snag is changed in place, and five is the most", { var p = plans["a"]; p.snags[0].then = "Rest"; p.keep(p.snags[0]); let one = p.snags.count; for i in 0..<9 { p.keep(.init(when: "\(i)", then: "")) }; return one == 1 && p.snags.count == 5 }())
check("a promise to stop can name what it is, and nothing else can", {
    let habit = Words.rot13("cbea"), quit = "Quit watching \(habit)"
    var q = World("Ana", "Ben")
    return Words.objectionable(habit) && Words.objectionable(quit) && !Words.objectionable(quit, quitting: true) && Words.objectionable("Quit \(bad)", quitting: true)
        && q.go("Ana", .addGoal(text: "Watch \(habit)", weekly: nil)) != nil && q.go("Ben", .nudge(habit)) != nil
        && q.go("Ana", .addGoal(text: quit, weekly: "No \(habit) for 5 days", hidden: true)) == nil && q.see("Ana").goals.last?.hidden == true
}())
check("first ideas fit the goal", {
    func asks(_ text: String) -> Asks { Asks(text, shape: Pact.shape(of: text)) }
    return asks("Get style").ideas[0] == "Plan one outfit" && asks("Get style").week == "Put together one new outfit" && asks("Save money for clothes").ideas[0] == "Just log it"
        && asks("Create more than I consume").ideas[0] == "One small thing" && asks("Start creating my style for clothing").ideas[0] == "Plan one outfit"
        && asks("Be kinder and more charitable").week == "Do something kind 3 days" && asks("Run/workout every day").week == "Get moving 5 days"
        && asks("Quit smoking").week == "Go 5 days without it" && DayMarks.target(of: asks("Quit smoking").week) == 5 && asks("See more of the world").ideas == ["5 minutes", "Half of it", "Just once"]
}())
check("a goal about stopping something gets its own questions and ideas", {
    func asks(_ text: String) -> Asks { Asks(text, shape: Pact.shape(of: text)) }
    var plan = GoalPlan(); plan.small = "Leave the room"
    let quit = asks("Stop scrolling in bed"), read = asks("Read more books"), save = asks("Save $1,000"), run = asks("Run every week")
    return quit.stopping && asks("Give up soda").stopping && quit.small(plan) == "Leave the room" && read.small(plan) == "Leave the room still counts"
        && !quit.ideas.contains("One page") && read.ideas.contains("One page") && !save.ideas.contains("One page") && !run.ideas.contains("One page")
        && !read.stopping && !save.stopping && !run.stopping && Set(quit.obstacles.map(\.name)).isDisjoint(with: read.obstacles.map(\.name))
}())
check("the goal card saves only what was changed, and never half a plan", {
    let today = "2027-01-10", before = plans["a"], start = CardAnswers(before, today: today)
    var plan = before, card = start
    card.save(in: &plan, since: start, today: today)
    let untouched = plan == before
    plan.feeling = "Proud"  // from my other device, while the card is open
    (card.why, card.when, card.habit) = (" " + String(repeating: "a", count: 300), "", "")
    card.save(in: &plan, since: start, today: today)
    let kept = plan.feeling == "Proud" && plan.why.count == 300 && plan.habit == nil && card.isHalf && plan.snags == before.snags
    card.then = ""
    card.save(in: &plan, since: start, today: today)
    var new = GoalPlan(), first = CardAnswers(new, today: "2026-12-29")
    let blank = first
    (first.when, first.then, first.habit) = ("Tired", "Rest", "Read")
    first.save(in: &new, since: blank, today: "2026-12-29")
    return untouched && kept && plan.snags.isEmpty && new.snags.map(\.then) == ["Rest"] && new.season == "2027-01" && new.habit == .init(text: "Read", month: "2027-01")
}())
check("last month's habit is left alone by the goal card", {
    var plan = GoalPlan(); plan.habit = .init(text: "Shoes", month: "2027-01")
    let old = plan, start = CardAnswers(plan, today: "2027-02-10"); var card = start; card.why = "Energy"
    card.save(in: &plan, since: start, today: "2027-02-10")
    return start.habit.isEmpty && plan.habit == old.habit
}())
check("a tiny version reads as a sentence", plans["a"].smallCounts == "10 minutes still counts" && { var p = GoalPlan(); p.small = "one page"; return p.smallCounts == "One page still counts" && GoalPlan().smallCounts.isEmpty }())
check("the year has four seasons, and the last week looks ahead", [("2027-01-05", "2027-01", "2027-03-31"), ("2027-03-24", "2027-01", "2027-03-31"), ("2027-03-25", "2027-04", "2027-06-30"), ("2026-12-27", "2027-01", "2027-03-31"), ("2027-11-02", "2027-10", "2027-12-31")].allSatisfy { Season($0).start == $1 && Season($0).lastDay == $2 })
check("old snags ask for another look, new ones don't", !plans["a"].isStale(Season("2027-02-10")) && plans["a"].isStale(Season("2027-04-04")) && !GoalPlan().isStale(Season("2027-04-04")))
check("a habit is for one month", plans["a"].habitTime("2026-12-30") == .later && plans["a"].habitTime("2027-01-31") == .now && plans["a"].habitTime("2027-02-01") == .over && GoalPlan().habitTime("2027-01-01") == .none && Season.habitMonth("2026-12-27") == "2027-01")
check("a habit's days stay apart from the promise's", { var d = DayMarks(Data()); d.toggle(GoalPlans.habitKey("a"), "2027-01-05"); return !d.has("a", "2027-01-05") && d.active(["a"], year: 2027) == 0 && d.count(GoalPlans.habitKey("a"), month: "2027-01") == 1 }())

// Keys and invite links
let secret = GroupKey("mZ0Wq3n8R5tYb1uKc7dLfE2xPzJvHsAiG4oNQ6rTUeM")!, other = GroupKey(String(repeating: "A", count: 43))!
let record = b.pact.member("Ana")!, sealed = try! secret.seal(record, as: "seat-1")
check("a sealed record opens with the group's key", secret.open(sealed, as: "seat-1") == record)
check("nobody else can read it", (other.open(sealed, as: "seat-1") as MemberRecord?) == nil && sealed.range(of: Data("Ana".utf8)) == nil)
check("a record can't be moved to another place", (secret.open(sealed, as: "seat-2") as MemberRecord?) == nil)
check("a changed record doesn't open", { var bad = sealed; bad[bad.count - 1] ^= 1; return (secret.open(bad, as: "seat-1") as MemberRecord?) == nil }())
check("the storage place gives nothing away", secret.place.count == 64 && secret.place != other.place && !secret.link.contains(secret.place))
check("an invite link carries the key", GroupKey(link: secret.link) == secret && GroupKey(link: "sundaypact://join#" + secret.text) == secret)
check("other links are turned down", ["", "https://example.com/join.html#" + secret.text, "https://bereketbarkley27.github.io/sunday-pact/join.html", "https://bereketbarkley27.github.io/sunday-pact/join.html#short", "https://www.icloud.com/share/abc"].allSatisfy { GroupKey(link: $0) == nil })

// Old words don't pile up
var t = World("Ana", "Ben")
for week in 0..<8 {
    t.at(Pact.shift("2027-01-03", by: 7 * week), 18)
    t.post("Ana", true, true, note: "Week \(week)")
    t.post("Ben", true, true)
    t.go("Ben", .reply(post: Pact.postID("Ana", Pact.shift("2027-01-03", by: 7 * week)), text: "Nice \(week)"))
}
t.go("Ana", .rest(false))
let old = String(data: try! JSONEncoder().encode(t.pact.members), encoding: .utf8)!
check("words from old weeks are cleared, scores stay", !old.contains("Week 0") && !old.contains("Nice 0") && old.contains("Week 7") && t.see("Ana").streak.count == 8 && t.see("Ana").goals[0].kept == 8)

// My iPhone and my Mac
struct Mine {
    var marks = DayMarks(Data()), plans = GoalPlans(Data()), reviewed = "", ledger = Ledger()
    mutating func note(_ at: Double) { ledger.note(marks: marks, plans: plans, reviewed: reviewed, at: Date(timeIntervalSince1970: at), today: "2027-01-05") }
    mutating func take(_ other: Mine) {
        ledger = ledger.merged(with: try! JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(other.ledger)))
        (marks, plans, reviewed) = (ledger.dayMarks, ledger.goalPlans, ledger.reviewed)
    }
}
var phone = Mine(), mac = Mine()
for day in ["2027-01-03", "2027-01-04"] { phone.marks.toggle("a", day) }
phone.plans = GoalPlans(phone.plans.changed("a") { ($0.why, $0.reach, $0.small) = ("Energy", .stretch, "10 minutes"); $0.keep(.init(id: "1", when: "Tired", then: "Walk")); $0.habit = .init(text: "Shoes", month: "2027-01") })
phone.reviewed = "me 2026-12"
phone.note(100)
mac.note(100)
mac.take(phone)
check("a new Mac gets every mark and plan", mac.marks.has("a", "2027-01-03") && mac.marks.has("a", "2027-01-04") && mac.plans["a"] == phone.plans["a"] && mac.reviewed == "me 2026-12")
let calm = mac.ledger
mac.note(150)
check("what arrives is not mistaken for a change made here", mac.ledger == calm)
phone.marks.toggle("a", "2027-01-03")  // both change while apart
phone.plans = GoalPlans(phone.plans.changed("a") { $0.why = "My kids" })
phone.note(200)
mac.marks.toggle("a", "2027-01-05")
mac.plans = GoalPlans(mac.plans.changed("a") { $0.small = ""; $0.habit = nil })
mac.note(210)
let was = phone
phone.take(mac)
mac.take(was)
check("changes made apart all survive", phone.ledger.marks == mac.ledger.marks && phone.ledger.words == mac.ledger.words && !mac.marks.has("a", "2027-01-03") && phone.marks.has("a", "2027-01-05")
    && phone.plans["a"].why == "My kids" && phone.plans["a"].small.isEmpty && phone.plans["a"].habit == nil && phone.plans["a"].snags.count == 1)
mac.marks.toggle("a", "2027-01-04")
mac.note(5)  // a clock far behind
phone.take(mac)
check("the last change wins, even with a slow clock", !phone.marks.has("a", "2027-01-04"))
phone.plans = GoalPlans(phone.plans.without("a"))
phone.note(300)
mac.take(phone)
check("a removed resolution takes its plan along", mac.plans.plans.isEmpty && phone.ledger.isWithin(mac.ledger))
var lone = Mine()
lone.marks.toggle("a", "2025-01-01")
lone.note(400)
check("days from over a year ago are let go", lone.ledger.marks.isEmpty)

print(failures == 0 ? "All good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
