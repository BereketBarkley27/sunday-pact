import Foundation

/// The time, except in the sample group, which lives on a chosen day.
enum Clock {
    #if DEBUG
    nonisolated(unsafe) static var ahead: TimeInterval = 0
    static var now: Date { Date.now.addingTimeInterval(ahead) }
    #else
    static var now: Date { .now }
    #endif
}
