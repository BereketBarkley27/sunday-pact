import Foundation
import UserNotifications

/// Keeps this phone's reminders in step with the plan in ReminderPlan.swift. Nothing about them leaves the phone.
@MainActor enum Reminder {
    private static let place = "reminderMinutes", switchPlace = "reminding", midweekPlace = "midweekReminder"
    private static var plan: ReminderPlan?
    private static var work: Task<Void, Never>?

    /// Only the hour and minute matter. 7 pm unless someone picks another time.
    static var time: Date {
        get {
            let minutes = self.minutes
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        }
        set {
            let at = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            UserDefaults.standard.set((at.hour ?? 19) * 60 + (at.minute ?? 0), forKey: place)
            schedule()
        }
    }

    private static var minutes: Int { UserDefaults.standard.object(forKey: place) as? Int ?? 19 * 60 }

    /// One more nudge on Wednesdays. Off unless someone asks for it.
    static var midweek: Bool {
        get { UserDefaults.standard.bool(forKey: midweekPlace) }
        set {
            UserDefaults.standard.set(newValue, forKey: midweekPlace)
            schedule()
        }
    }

    /// Asks for permission if needed, then sets the reminders.
    static func turnOn() async -> Bool {
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true else { return false }
        UserDefaults.standard.set(true, forKey: switchPlace)
        schedule()
        return true
    }

    static func turnOff() {
        UserDefaults.standard.set(false, forKey: switchPlace)
        schedule()
    }

    static func isOn() async -> Bool {
        guard UserDefaults.standard.bool(forKey: switchPlace) else { return false }
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
    }

    /// Call with fresh news from the server, or nil after signing out.
    static func follow(_ state: PactState?) {
        plan = state.map(ReminderPlan.init)
        schedule()
    }

    private static func schedule() {
        let on = UserDefaults.standard.bool(forKey: switchPlace)
        var plan = plan
        plan?.minutes = minutes
        plan?.midweek = midweek
        guard !on || plan != nil else { return }  // still loading, so leave what is set
        let notes = on ? plan?.notes() ?? [] : []
        let before = work
        work = Task {  // one at a time, so an older plan can't land on top of a newer one
            await before?.value
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            for note in notes {
                let content = UNMutableNotificationContent()
                content.title = note.title
                content.body = note.body
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: note.id, content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: note.at, repeats: false)))
            }
        }
    }
}

extension ReminderPlan {
    init(_ state: PactState) {
        let waiting = state.round.map { $0.isIn && !$0.posted } ?? false
        let posted = state.goals.flatMap(\.year).filter { $0.kept != nil }.map { String($0.sunday.prefix(7)) }
        self.init(next: state.next, open: waiting ? state.round?.sunday : nil, quiet: state.quiet,
                  onBreak: !state.goals.contains { !$0.paused }, months: Set(posted + [state.review?.month].compactMap { $0 }))
    }
}
