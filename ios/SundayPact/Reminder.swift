import UserNotifications

/// A reminder on this phone every Sunday at 7 pm.
enum Reminder {
    private static let id = "sunday"

    static func turnOn() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "How did it really go?"
        content.body = "Post your week and see how everyone did."
        content.sound = .default
        let when = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, weekday: 1), repeats: true)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: when))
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
