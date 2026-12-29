import SwiftUI

struct Badge: Identifiable {
    let id, name, how, done, icon: String
    let earned: Bool
}

extension Badges {
    var all: [Badge] {
        [
            Badge(id: "leaf", name: "First leaf", how: "Keep a promise", done: "You kept a promise", icon: "leaf", earned: leaf),
            Badge(id: "honest", name: "Honest miss", how: "Own up to a miss", done: "You owned up to a miss", icon: "checkmark", earned: honest),
            Badge(id: "buddy", name: "Good buddy", how: "Bring a friend back", done: "You brought a friend back", icon: "bubble.left", earned: buddy),
            Badge(id: "dare", name: "Daredevil", how: "Finish a dare", done: "You finished a dare", icon: "bolt", earned: dare),
            Badge(id: "back", name: "Comeback", how: "Return after a quiet week", done: "You came back after a quiet week",
                  icon: "arrow.counterclockwise", earned: back),
            Badge(id: "steady", name: "Steady", how: "Post four Sundays in a row", done: "You posted four Sundays in a row", icon: "calendar", earned: steady),
        ]
    }
}

/// Which badges this person has already been congratulated for, on this device.
/// In debug builds, `-badges off` never celebrates and `-badges replay` celebrates again on every launch.
@MainActor private enum SeenBadges {
    #if DEBUG
    private static let mode = UserDefaults.standard.string(forKey: "badges")
    private static var replayed: Set<String> = []
    #endif

    private static func key(_ member: String) -> String { "badgesSeen-\(member)" }

    static func unseen(_ badges: Badges, member: String) -> [Badge] {
        var seen = Set(UserDefaults.standard.stringArray(forKey: key(member)) ?? [])
        #if DEBUG
        if mode == "off" { return [] }
        if mode == "replay" { seen = replayed }
        #endif
        return badges.all.filter { $0.earned && !seen.contains($0.id) }
    }

    static func mark(_ badges: [Badge], member: String) {
        let ids = badges.map(\.id)
        #if DEBUG
        replayed.formUnion(ids)
        #endif
        let old = UserDefaults.standard.stringArray(forKey: key(member)) ?? []
        UserDefaults.standard.set(Set(old).union(ids).sorted(), forKey: key(member))
    }
}

/// Celebrates new badges once, all in one card. Waits while `held`, then gives the tree time to finish growing.
struct BadgeCelebration: View {
    let state: PactState
    let held: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var showing: [Badge] = []

    private struct Cue: Equatable {
        let member: String
        let earned: [String]
        let held, free: Bool
    }

    var body: some View {
        ZStack {
            if !showing.isEmpty {
                Color.black.opacity(0.35).ignoresSafeArea().transition(.opacity)
                BadgeCard(badges: showing) { withAnimation(.easeOut(duration: 0.2)) { showing = [] } }
                    .transition(calm ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .task(id: Cue(member: state.me.id, earned: state.badges.all.filter(\.earned).map(\.id), held: held, free: showing.isEmpty)) {
            guard !held, showing.isEmpty, !SeenBadges.unseen(state.badges, member: state.me.id).isEmpty else { return }
            try? await Task.sleep(for: .seconds(calm ? 1 : 2.8))
            guard !Task.isCancelled else { return }
            let new = SeenBadges.unseen(state.badges, member: state.me.id)
            SeenBadges.mark(new, member: state.me.id)
            withAnimation(calm ? .easeOut(duration: 0.3) : .spring(duration: 0.4, bounce: 0.2)) { showing = new }
        }
    }
}

private struct BadgeCard: View {
    let badges: [Badge]
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var stamped = false

    var body: some View {
        VStack(spacing: 24) {
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            Button("Done", action: done).buttonStyle(MainButton())
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(Color.page, in: .rect(cornerRadius: Corner.sheet))
        .padding(24)
        .onAppear { stamped = true }
        .sensoryFeedback(.success, trigger: stamped)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, done)
    }

    @ViewBuilder private var content: some View {
        if badges.count == 1, let badge = badges.first {
            VStack(spacing: 6) {
                stamp(badge, order: 0, size: 104).padding(.vertical, 12)
                Text("New badge").font(.strong(13)).foregroundStyle(Color.leaf)
                Text(badge.name).font(.title(21))
                Text(badge.done).font(.body(15)).foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                Text("\(badges.count) new badges").font(.title(21))
                ForEach(Array(badges.enumerated()), id: \.element.id) { i, badge in
                    HStack(spacing: 14) {
                        stamp(badge, order: i, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(badge.name).font(.strong(15))
                            Text(badge.done).font(.body(13)).foregroundStyle(Color.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The badge lands like a rubber stamp.
    private func stamp(_ badge: Badge, order: Int, size: CGFloat) -> some View {
        Image(systemName: badge.icon).font(.system(size: size * 0.42, weight: .medium)).frame(width: size, height: size)
            .foregroundStyle(Color.onLeaf).background(Color.leaf, in: LeafShape())
            .scaleEffect(stamped || calm ? 1 : 1.9)
            .rotationEffect(.degrees(stamped || calm ? 0 : -24))
            .opacity(stamped ? 1 : 0)
            .animation(calm ? .easeOut(duration: 0.3) : .spring(duration: 0.4, bounce: 0.4).delay(0.2 + Double(order) * 0.16), value: stamped)
            .accessibilityHidden(true)
    }
}
