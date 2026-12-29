#if os(macOS)
import SwiftUI

/// Things to try once on the Mac, after the tour. Each one ticks itself off when it is really done.
enum FirstTry: String, CaseIterable {
    case mark, tree, menuBar, root, shortcut

    private static let place = "tried"

    /// Remembers that this was done. Doing it again changes nothing.
    static func did(_ one: FirstTry) {
        var done = tried(UserDefaults.standard.string(forKey: place) ?? "")
        if done.insert(one).inserted { UserDefaults.standard.set(done.map(\.rawValue).sorted().joined(separator: " "), forKey: place) }
    }

    static func tried(_ saved: String) -> Set<FirstTry> { Set(saved.split(separator: " ").compactMap { FirstTry(rawValue: String($0)) }) }
}

/// The checklist on Today. It stays until it is hidden or finished, and the Help menu brings it back.
struct Checklist: View {
    let state: PactState
    @AppStorage("tried") private var saved = ""
    @AppStorage("checklistHidden") private var hidden = false
    @AppStorage("menuBar") private var menuBar = true
    @Environment(\.accessibilityReduceMotion) private var calm

    /// Only what can be done: nobody to root for means no heart to click.
    private var tries: [FirstTry] { FirstTry.allCases.filter { $0 != .root || state.members.count > 1 } }

    var body: some View {
        let tried = FirstTry.tried(saved), done = tries.filter(tried.contains).count, all = done == tries.count
        VStack(alignment: .leading, spacing: 0) {
            Text(all ? "You know your way around" : "Get to know your Mac app").font(.title(18)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                ProgressLine(part: Double(done) / Double(tries.count)).animation(calm ? nil : .snappy, value: done)
                Text("\(done) of \(tries.count)").font(.body(13)).foregroundStyle(Color.muted).contentTransition(.numericText())
            }
            .padding(.top, 10).padding(.bottom, 8)
            ForEach(tries, id: \.self) { one in
                Divider().overlay(Color.line)
                row(one, done: tried.contains(one))
            }
            if all {
                Button("Done") { hidden = true }.buttonStyle(ChoiceButton(picked: true)).padding(.top, 10)
            } else {
                Button("Hide this") { hidden = true }.buttonStyle(TextLink(color: .muted)).frame(maxWidth: .infinity).padding(.bottom, -10)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
        .animation(calm ? nil : .snappy, value: saved)
    }

    private func row(_ one: FirstTry, done: Bool) -> some View {
        let words = words(one)
        return HStack(spacing: 12) {
            LeafShape().fill(done ? Color.leaf : .well).frame(width: 24, height: 24)
                .overlay { if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.onLeaf) } }
                .pop(on: done)
            VStack(alignment: .leading, spacing: 1) {
                Text(words.title).font(.body(14)).foregroundStyle(done ? Color.muted : .ink)
                if !done { Text(words.how).font(.body(13)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine).accessibilityValue(done ? "Done" : "Not done yet")
    }

    private func words(_ one: FirstTry) -> (title: String, how: String) {
        switch one {
        case .mark: ("Mark a day in this window", state.goals.isEmpty ? "Add a resolution under You first" : "Click a leaf under a promise")
        case .tree: ("Look at your group’s tree", "Click Tree on the left")
        case .menuBar: ("Mark a day from the menu bar", menuBar ? "Click the leaf at the top of your screen" : "Turn the leaf on in Settings first")
        case .root: ("Root for a friend", state.boosts.open ? "Click the heart by their name" : "The hearts are back on Monday")
        case .shortcut: ("Try a shortcut", "Press ⌘2 for the tree, ⌘1 to come back")
        }
    }
}
#endif
