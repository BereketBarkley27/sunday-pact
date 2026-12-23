import SwiftUI

/// My year, my resolutions, my badges and the settings.
struct YouView: View {
    enum Place: Hashable { case goal(String), settings }
    let state: PactState
    @Environment(Store.self) private var store
    @State private var path: [Place] = Launch.opens("settings") ? [.settings] : []
    @State private var adding = Launch.opens("add")
    @State private var badge: Badge?

    private var badges: [Badge] { state.badges.all }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Your \(String(state.year))").font(.title(24)).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button { path = [.settings] } label: {
                                Image(systemName: "gearshape").font(.system(size: 19)).foregroundStyle(Color.muted).frame(width: 44, height: 44)
                            }
                            .padding(.trailing, -10).accessibilityLabel("Settings")
                        }
                        stats
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Resolutions").font(.title(18)).accessibilityAddTraits(.isHeader)
                        ForEach(state.goals) { goal in
                            Button { path = [.goal(goal.id)] } label: { GoalCard(goal: goal, year: state.year, today: state.today) }.buttonStyle(.plain)
                        }
                        if state.goals.count < 3 {
                            Button { adding = true } label: {
                                Label(state.goals.isEmpty ? "Add your first resolution" : "Add another", systemImage: "plus")
                            }
                            .buttonStyle(TextLink())
                        }
                    }
                    badgeGrid
                }
                .padding(20)
            }
            .refreshable { await store.load() }
            .background(Color.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Place.self) { place in
                Group {
                    switch place {
                    case .goal(let id): GoalPage(id: id)
                    case .settings: SettingsView()
                    }
                }
                .font(.body(15)).foregroundStyle(Color.ink)
            }
        }
        .sheet(isPresented: $adding) { NewGoalPopup() }
        .sheet(item: $badge) { BadgePopup(badge: $0) }
        .onAppear {
            if Launch.opens("goal"), path.isEmpty, let first = state.goals.first { path = [.goal(first.id)] }
            if Launch.opens("badge"), badge == nil { badge = badges.first }
        }
    }

    private var badgeGrid: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Badges").font(.title(18)).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(badges.filter(\.earned).count) of \(badges.count)").font(.body(13)).foregroundStyle(Color.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 3), spacing: 20) {
                ForEach(badges) { one in
                    Button { badge = one } label: {
                        VStack(spacing: 8) {
                            BadgeIcon(badge: one, size: 54)
                            Text(one.name).font(.body(13)).foregroundStyle(one.earned ? Color.ink : .muted).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityValue(one.earned ? "Earned" : "Not earned yet")
                }
            }
        }
    }

    /// This year in three numbers. They count the resolutions still on the list.
    private var stats: some View {
        let weeks = Dictionary(grouping: state.goals.flatMap(\.year), by: \.sunday).sorted { $0.key < $1.key }.map { $0.value.contains { $0.kept != nil } }
        var run = 0, best = 0
        for posted in weeks { run = posted ? run + 1 : 0; best = max(best, run) }
        return HStack(spacing: 8) {
            Stat(value: "\(state.goals.map(\.kept).reduce(0, +))", label: "leaves grown")
            Stat(value: "\(weeks.filter { $0 }.count)", label: "Sundays posted")
            Stat(value: "\(best)", label: "best run")
        }
    }
}

/// A few overlapping faces from the group.
struct Faces: View {
    let state: PactState
    var behind = Color.card

    var body: some View {
        HStack(spacing: -9) {
            ForEach(state.members.prefix(4)) { member in
                Avatar(name: member.name, index: state.index(of: member.id), size: 28).padding(2).background(behind, in: .circle)
            }
        }
        .accessibilityHidden(true)
    }
}
