import Foundation
import UserNotifications

/// A reminder on this phone every Sunday, at 7 pm unless someone picks another time.
enum Reminder {
    private static let id = "sunday", place = "reminderMinutes"

    /// Only the hour and minute matter.
    static var time: Date {
        get {
            let minutes = UserDefaults.standard.object(forKey: place) as? Int ?? 19 * 60
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        }
        set {
            let at = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            UserDefaults.standard.set((at.hour ?? 19) * 60 + (at.minute ?? 0), forKey: place)
        }
    }

    /// Asks for permission if needed, then schedules the reminder at the saved time, replacing any earlier one.
    static func turnOn() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "How did it really go?"
        content.body = "Post your week and see how everyone did."
        content.sound = .default
        var when = Calendar.current.dateComponents([.hour, .minute], from: time)
        when.weekday = 1
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content,
                                                       trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
            return true
        } catch { return false }
    }

    static func turnOff() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    static func isOn() async -> Bool {
        await UNUserNotificationCenter.current().pendingNotificationRequests().contains { $0.identifier == id }
    }
}
