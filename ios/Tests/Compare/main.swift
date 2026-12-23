// Replays a group's history through the app's rules, for compare.py to check against the Python server.
import Foundation

struct Step: Decodable {
    let t: Double
    let op: String
    let who: Int
    var to: Int?, goal: Int?, dare: Int?
    var text: String?, weekly: String?, note: String?, status: String?
    var on: Bool?, hidden: Bool?
    var kept: [Bool]?, plans: [String]?
}
struct Out: Encodable { let ok: Bool; let error: String; let states: [String: PactState] }

let script = try JSONDecoder().decode([[Step]].self, from: FileHandle.standardInput.readDataToEndOfFile())
var all: [[Out]] = []
for steps in script {
    var pact = Pact(group: GroupRecord(name: "Us", stake: "Karaoke", tz: "America/New_York", first: "2027-01-03"), members: [], invite: "made")
    var goals: [[String]] = [], dares: [String] = [], people = 0, out: [Out] = []
    func id(_ i: Int) -> String { String(format: "p%02d", i) }
    for s in steps {
        let now = Date(timeIntervalSince1970: s.t), sunday = pact.sundays(now).last ?? "none"
        func post(_ i: Int) -> String { Pact.postID(id(i), sunday) }
        var problem = ""
        do {
            let me = id(s.who)
            func go(_ c: PactChange) throws { _ = try pact.apply(c, by: me, now: now) }
            switch s.op {
            case "join": try pact.join(id: id(people), name: s.text!, now: now); people += 1; goals.append([])
            case "goal": try go(.addGoal(text: s.text!, weekly: s.weekly)); goals[s.who].append(pact.member(me)!.goals.last!.id)
            case "edit": try go(.editGoal(goals[s.who][s.goal!], weekly: s.weekly, hidden: s.hidden, status: s.status))
            case "rest": try go(.rest(s.on!))
            case "checkin":
                let slot = pact.rounds(now).last?.slot(me)
                try go(.checkIn(zip(slot?.entries ?? [], zip(s.kept!, s.plans!)).map { .init(goal: $0.goal, kept: $1.0, plan: $1.1, weekly: s.weekly) }, note: s.note!))
            case "nudge": try go(.nudge(s.text!))
            case "boost": try go(.boost(id(s.to!)))
            case "cheer": try go(.cheer(post: post(s.to!), on: s.on!))
            case "reply": try go(.reply(post: post(s.to!), text: s.text!))
            case "dare": try go(.dare(to: id(s.to!), text: s.text!)); dares.append(pact.member(me)!.dares.last!.id)
            case "answer": try go(.answerDare(dares[s.dare!], status: s.status!))
            case "block": try go(.block(id(s.to!), on: s.on!))
            case "remove": try go(.remove(id(s.to!)))
            default: break
            }
        } catch { problem = error.localizedDescription }
        var states: [String: PactState] = [:]
        for i in 0..<people { states["\(i)"] = try? pact.state(for: id(i), now: now) }
        out.append(Out(ok: problem.isEmpty, error: problem, states: states))
    }
    all.append(out)
}
FileHandle.standardOutput.write(try JSONEncoder().encode(all))
