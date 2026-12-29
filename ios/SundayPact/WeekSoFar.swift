import Foundation

/// My week, from the group's news and my own marks. Today and the Mac's menu bar both show it.
struct WeekSoFar {
    let state: PactState
    let marks: DayMarks

    var owes: Bool { state.round?.isIn == true && state.round?.posted == false }
    var goals: [Goal] { state.goals.filter { !$0.paused } }
    private var week: String { marking ?? state.round?.sunday ?? state.next }

    /// Days this week with something done for any promise.
    var active: Int {
        let ids = goals.map(\.id)
        return Day.week(ending: week).filter { marks.count(on: $0, ids) > 0 }.count
    }

    /// Every promise has the days it asks for, or one day when it doesn't say.
    var met: Bool {
        !goals.isEmpty && goals.allSatisfy { marks.count($0.id, week: week) >= DayMarks.target(of: $0.weekly) ?? 1 }
    }

    /// Something true and kind about the week. It never counts what is missing.
    var cheer: (title: String, text: String) {
        if goals.isEmpty { return ("A fresh start", "Add a resolution and this starts to grow.") }
        if met { return ("You did what you promised", "Every promise got its days this week. Enjoy it.") }
        switch active {
        case 0:
            let kept = state.round?.mine?.promises.filter { $0.kept == true }.count ?? 0
            if state.round == nil { return ("A fresh start", "Your first check in is \(Day.long(state.next)). Mark a day and watch this grow.") }
            return ("A new week to grow", kept > 0 ? "You kept \(kept) \(kept == 1 ? "promise" : "promises") last Sunday. Keep it going." : "Mark a day and watch this grow.")
        case 1: return ("Off to a good start", "One day in, and it’s already growing.")
        case 2, 3: return ("You’re growing", "\(active) days of showing up this week.")
        default: return ("What a week", "\(active) days of showing up. Look at it go.")
        }
    }

    /// The Sunday that ends the week to mark. Once I have posted on a Sunday, nothing is left to mark until tomorrow.
    var marking: String? {
        if owes { return state.round?.sunday }
        if state.today == state.round?.sunday { return nil }
        return (0..<7).lazy.map { Pact.shift(state.next, by: -7 * ($0 + 1)) }.last { $0 >= state.today } ?? state.next
    }

    var toSunday: String {
        let left = Day.between(state.today, state.next)
        return left <= 0 ? "Sunday is here" : left == 1 ? "Sunday is tomorrow" : "\(left) days to Sunday"
    }
}
