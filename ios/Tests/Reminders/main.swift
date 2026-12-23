// Checks the reminder plan without a phone:
// swiftc ios/SundayPact/ReminderPlan.swift ios/Tests/Reminders/main.swift -o build/plan && build/plan
import Foundation

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
var failures = 0

func at(_ month: Int, _ day: Int, _ hour: Int, year: Int = 2027) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

func ids(_ plan: ReminderPlan, _ now: Date) -> [String] { plan.notes(now: now, calendar: calendar).map(\.id) }

func check(_ what: String, _ ok: Bool) {
    if !ok { failures += 1 }
    print(ok ? "ok    " : "FAILED", what)
}

let before = ReminderPlan(next: "2027-01-10")  // posted on the 3rd, or not started yet
check("asks on Sunday, then once on Monday", ids(before, at(1, 5, 12)).prefix(4) == ["sunday-2027-1-10", "monday-2027-1-11", "sunday-2027-1-17", "monday-2027-1-18"])
check("offers a break on the third Sunday, with no Monday", before.notes(now: at(1, 5, 12), calendar: calendar).first { $0.id == "sunday-2027-1-24" }?.title == "Need a break?"
    && !ids(before, at(1, 5, 12)).contains("monday-2027-1-25"))
check("then only monthly", ids(before, at(1, 5, 12)).dropFirst(5) == ["sunday-2027-2-7", "sunday-2027-3-7", "sunday-2027-4-4", "sunday-2027-5-2", "sunday-2027-6-6", "sunday-2027-7-4"])

let open = ReminderPlan(next: "2027-01-10", open: "2027-01-03")
check("on Sunday morning, tonight comes first", ids(open, at(1, 3, 9)).first == "sunday-2027-1-3")
check("after Sunday's has gone, Monday's is next", ids(open, at(1, 3, 22)).first == "monday-2027-1-4")
check("posting cancels both", !ids(before, at(1, 3, 9)).contains { $0.hasSuffix("-1-3") || $0.hasSuffix("-1-4") })
var past = open
check("a first check-in has nothing to look back on", past.notes(now: at(1, 3, 9), calendar: calendar)[0].title == "How did it really go?")
past.months = ["2026-12"]
check("the first Sunday of a month looks back", past.notes(now: at(1, 3, 9), calendar: calendar)[0].title == "A month to look back on")

check("two quiet weeks already: offers a break now", ReminderPlan(next: "2027-01-24", open: "2027-01-17", quiet: 2).notes(now: at(1, 17, 9), calendar: calendar)[0].title == "Need a break?")
check("a long silence is only monthly", ids(ReminderPlan(next: "2027-01-24", open: "2027-01-17", quiet: 5, midweek: true), at(1, 17, 9)).first == "sunday-2027-2-7")
check("a break is only monthly", ids(ReminderPlan(next: "2027-01-24", open: "2027-01-17", onBreak: true, midweek: true), at(1, 17, 9)).allSatisfy { $0.hasPrefix("sunday") && Int($0.split(separator: "-")[3])! <= 7 })

let full = ReminderPlan(next: "2027-01-10", midweek: true)
check("Wednesday only when asked for", ids(full, at(1, 5, 12)).first == "wednesday-2027-1-6" && !ids(before, at(1, 5, 12)).contains { $0.hasPrefix("wed") })
for plan in [before, open, full, ReminderPlan(next: "2027-01-10", open: "2027-01-03", quiet: 1, midweek: true)] {
    let notes = plan.notes(now: at(1, 1, 0), calendar: calendar)
    let weeks = Dictionary(grouping: notes) { calendar.dateInterval(of: .weekOfYear, for: calendar.date(from: $0.at)!)!.start }
    check("never more than three in a week, or more than iOS keeps", weeks.values.allSatisfy { $0.count <= 3 } && notes.count <= 64 && Set(notes.map(\.id)).count == notes.count)
}

var late = before
late.minutes = 20 * 60 + 30
check("keeps the chosen time, across the clock change", late.notes(now: at(3, 1, 0), calendar: calendar).allSatisfy { $0.at.hour == 20 && $0.at.minute == 30 })
var buddhist = Calendar(identifier: .buddhist)
buddhist.timeZone = calendar.timeZone
check("works with other calendars", before.notes(now: at(1, 5, 12), calendar: buddhist).first?.at.year == 2027)
exit(failures == 0 ? 0 : 1)
