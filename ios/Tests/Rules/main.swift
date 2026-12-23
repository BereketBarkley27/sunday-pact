// Checks the group's rules without a phone:
// swiftc ios/SundayPact/{Models,Records,Words,Rules}.swift ios/Tests/Rules/main.swift -o build/rules && build/rules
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
        do { _ = try pact.apply(change, by: who, now: now); return nil } catch { return error.localizedDescription }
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
check("a private resolution shows only its result", w.person("Ana", seenBy: "Ben")?.promises[0].text == "Private promise" && !w.text("Ben").contains("Do it 3 times\",\"text\":\"Work out")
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
    && [bad, bad.uppercased() + "s!", bad.replacingOccurrences(of: "a", with: "@"), bad.map(String.init).joined(separator: " "), Words.rot13("xvyy lbhefrys")].allSatisfy(Words.objectionable))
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
let kept = String(data: try! JSONEncoder().encode(l.pact.member("Ana")), encoding: .utf8)!
check("leaving erases every word, not only from the screen", !kept.contains("Bye now") && !kept.contains("portfolio") && !kept.contains("\"name\":\"Ana\"") && l.see("Ben").me.creator)
check("a Sunday already posted still counts", l.see("Ben").round?.total == 4)

check("someone who left on their own can come back", (try? l.pact.join(id: "Ana.2", name: "Ana", now: l.now)) != nil)

// Limits, and names
var n = World("Ana")
check("three resolutions at most", n.go("Ana", .addGoal(text: "Third", weekly: nil)) == nil && n.go("Ana", .addGoal(text: "Fourth", weekly: nil)) != nil)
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

print(failures == 0 ? "All good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
