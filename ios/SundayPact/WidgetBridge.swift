import WidgetKit

extension WidgetSnapshot {
    /// Keeps the widgets in step with the app. Pass nil after signing out.
    @MainActor static func publish(_ state: PactState?) {
        if write(state.map(WidgetSnapshot.init)) { WidgetCenter.shared.reloadAllTimelines() }
    }

    init(_ state: PactState) {
        let round = state.round, revealed = round?.unlocked ?? false
        self.init(group: state.group.name,
                  leaves: round.map { $0.people.flatMap(\.promises).map { revealed && $0.kept == true } }
                      ?? Array(repeating: false, count: state.members.map(\.goals).reduce(0, +)),
                  bloomed: revealed && round?.bloomed == true, sunday: round?.sunday,
                  owes: round.map { $0.isIn && !$0.posted } ?? false, revealed: revealed, next: state.next)
    }
}
