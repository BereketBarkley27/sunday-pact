import Foundation

/// Which reminders to set, worked out from where someone stands. Every time the app loads, the plan is made again,
/// so a post cancels the reminders it answers. Dates are the group's Sundays, yyyy-MM-dd, at this phone's clock.
///
/// A phone gets at most three in a week: Sunday, Monday if nothing was posted, and an optional Wednesday.
/// If someone goes quiet, the reminders do too: after two missed Sundays one offers a break, then it is once a month.
/// They show on the lock screen, so they never name a resolution, a friend or a result.
struct ReminderPlan {
    struct Note: Equatable {
        let id, title, body: String
        let at: DateComponents
    }

    var next: String      // the Sunday after the current round
    var open: String?     // the current round's Sunday, while my post is still missing
    var quiet = 0         // Sundays in a row without a post, before the open one
    var onBreak = false   // nothing to report until I start again
    var minutes = 19 * 60 // when on the day, in minutes after midnight
    var midweek = false
    var months: Set<String> = []  // yyyy-MM, the months I posted in, so there is something to look back on

    func notes(now: Date = .now, calendar: Calendar = .current) -> [Note] {
        var calendar = calendar
        if calendar.identifier != .gregorian {
            let zone = calendar.timeZone
            calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
        }
        let first = onBreak ? next : open ?? next
        guard let start = date(first, calendar) else { return [] }
        var out: [Note] = []

        func add(_ kind: String, _ day: Date, _ title: String, _ body: String) {
            var at = calendar.dateComponents([.year, .month, .day], from: day)
            (at.hour, at.minute) = (minutes / 60, minutes % 60)
            guard let when = calendar.date(from: at), when > now else { return }
            out.append(Note(id: "\(kind)-\(at.year!)-\(at.month!)-\(at.day!)", title: title, body: body, at: at))
        }

        for week in 0..<26 {
            guard let sunday = calendar.date(byAdding: .day, value: 7 * week, to: start) else { break }
            let missed = (open == nil || onBreak ? 0 : quiet) + week  // Sundays in a row by then, if nothing changes
            let opensMonth = calendar.component(.day, from: sunday) <= 7
            if onBreak || missed > 2 {
                if opensMonth { add("sunday", sunday, "A new month", "Whenever you’re ready, your tree is still here.") }
                continue
            }
            if missed == 2 {
                add("sunday", sunday, "Need a break?", "You can pause, make it smaller, or just post today.")
                continue
            }
            let last = calendar.date(byAdding: .day, value: -7, to: sunday).map { calendar.dateComponents([.year, .month], from: $0) }
            if opensMonth, let last, months.contains(String(format: "%04d-%02d", last.year!, last.month!)) {
                add("sunday", sunday, "A month to look back on", "Post your week, then see how last month went.")
            } else {
                add("sunday", sunday, "How did it really go?", "Post your week and see how everyone did.")
            }
            if let monday = calendar.date(byAdding: .day, value: 1, to: sunday) {
                add("monday", monday, "There’s still time", "Even “it didn’t happen” counts as posting.")
            }
            if midweek, let wednesday = calendar.date(byAdding: .day, value: -4, to: sunday) {
                add("wednesday", wednesday, "Halfway to Sunday", "One small step today still counts.")
            }
        }
        return out.sorted { calendar.date(from: $0.at)! < calendar.date(from: $1.at)! }
    }

    private func date(_ day: String, _ calendar: Calendar) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
