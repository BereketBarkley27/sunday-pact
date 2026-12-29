import Foundation

/// Keeps my marked days and goal plans the same on my iPhone and my Mac. They travel through my own iCloud, scrambled with the
/// group's key, and nobody else can ask for them. Each device writes only its own copy, so two of them never write over each other.
@MainActor final class Linked {
    static let shared = Linked()
    private static let place = "ledger", prefix = "mine."
    private let far = NSUbiquitousKeyValueStore.default, near = UserDefaults.standard
    private var key: GroupKey?
    private var ledger = Ledger()
    private var kept = Ledger()  // as it was last saved here
    private var waiting: Task<Void, Never>?
    private var watchers: [NSObjectProtocol] = []

    /// This device's name in the shared store. It says nothing about the device.
    private lazy var me: String = {
        if let known = near.string(forKey: "linkedAs") { return known }
        let new = UUID().uuidString
        near.set(new, forKey: "linkedAs")
        return new
    }()

    /// Starts once I am in a group, and catches up each time it is called.
    func follow(_ key: GroupKey) {
        if self.key != key {
            self.key = key
            ledger = near.data(forKey: Self.place).flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
            kept = ledger
        }
        if watchers.isEmpty {
            watchers = [
                NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { Linked.shared.changedHere() }
                },
                NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: far, queue: .main) { _ in
                    MainActor.assumeIsolated { Linked.shared.catchUp() }
                },
            ]
        }
        far.synchronize()
        catchUp()
    }

    /// Something was saved on this device. Waits a moment, so a few taps in a row go out together.
    private func changedHere() {
        guard key != nil else { return }
        waiting?.cancel()
        waiting = Task {
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            catchUp()
        }
    }

    /// Takes in what changed here, then what changed on my other devices, and passes it on.
    func catchUp() {
        guard let key else { return }
        note()
        let others = far.dictionaryRepresentation.filter { $0.key.hasPrefix(Self.prefix) && $0.key != Self.prefix + me }
            .compactMapValues { ($0 as? Data) }.reduce(into: [String: Ledger]()) { $0[$1.key] = key.open($1.value, as: $1.key) }
        for other in others.values { ledger = ledger.merged(with: other) }
        show()
        let name = Self.prefix + me, sent = far.data(forKey: name).flatMap { key.open($0, as: name) as Ledger? }
        if sent.map({ !ledger.isWithin($0) }) ?? true, let sealed = try? key.seal(ledger, as: name) { far.set(sealed, forKey: name) }
        let old = Date.now.addingTimeInterval(-180 * 86400).timeIntervalSince1970  // a device I stopped using, with nothing of its own left
        for (name, other) in others where other.at < old && other.isWithin(ledger) { far.removeObject(forKey: name) }
        keep()
    }

    private func note() {
        ledger.note(marks: DayMarks(near.data(forKey: DayMarks.place) ?? Data()), plans: GoalPlans(near.data(forKey: GoalPlans.place) ?? Data()),
                    reviewed: near.string(forKey: "reviewed") ?? "", at: .now, today: Self.today)
    }

    /// Puts what the ledger says on screen, only where it differs.
    private func show() {
        var here = ledger
        guard here.note(marks: DayMarks(near.data(forKey: DayMarks.place) ?? Data()), plans: GoalPlans(near.data(forKey: GoalPlans.place) ?? Data()),
                        reviewed: near.string(forKey: "reviewed") ?? "", at: .now, today: Self.today) else { return }
        near.set(ledger.dayMarks.data, forKey: DayMarks.place)
        near.set(ledger.goalPlans.data, forKey: GoalPlans.place)
        near.set(ledger.reviewed, forKey: "reviewed")
    }

    private func keep() {
        guard ledger != kept, let data = try? JSONEncoder().encode(ledger) else { return }
        kept = ledger  // saving tells the watcher above, so only when there is something new
        near.set(data, forKey: Self.place)
    }

    /// After leaving the group: nothing of mine stays here or in iCloud.
    func erase() {
        waiting?.cancel()
        (key, ledger, kept) = (nil, Ledger(), Ledger())
        near.removeObject(forKey: Self.place)
        for name in far.dictionaryRepresentation.keys where name.hasPrefix(Self.prefix) { far.removeObject(forKey: name) }
        far.synchronize()
    }

    private static var today: String {
        let now = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", now.year ?? 0, now.month ?? 0, now.day ?? 0)
    }
}
