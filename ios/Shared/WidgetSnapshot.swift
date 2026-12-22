import Foundation

/// Everything the widgets may know. The app writes it to the App Group; it holds no names and no results that are still hidden.
struct WidgetSnapshot: Codable, Equatable {
    let group: String
    let leaves: [Bool]  // true for kept; all false until I have posted
    let bloomed: Bool
    let sunday: String?  // the latest check-in, or nil before the first one
    let owes: Bool  // I still have a check-in to post for it
    let revealed: Bool
    let next: String

    static let suite = "group.app.sundaypact.ios"
    private static let key = "widget"

    static func read() -> WidgetSnapshot? {
        UserDefaults(suiteName: suite)?.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    /// Returns whether anything changed.
    static func write(_ new: WidgetSnapshot?) -> Bool {
        guard new != read() else { return false }
        UserDefaults(suiteName: suite)?.set(new.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
        return true
    }

    /// Midnight at the start of a yyyy-MM-dd day on this phone.
    static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
