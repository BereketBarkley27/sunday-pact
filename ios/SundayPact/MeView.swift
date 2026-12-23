import SwiftUI

struct MeView: View {
    enum Place: Hashable { case goal(Int), settings }
    let state: PactState
    @Environment(Store.self) private var store
    @State private var path: [Place] = Launch.opens("settings") ? [.settings] : []
    @State private var adding = Launch.opens("add")
    @State private var badge: Badge?
    @State private var showingGroup = Launch.opens("group")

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
                    groupCard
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
        .sheet(isPresented: $showingGroup) { GroupPage() }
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

    private var groupCard: some View {
        Button { showingGroup = true } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.group.name)
                    Text("\(state.members.count) \(state.members.count == 1 ? "person" : "people"), one tree").font(.body(13)).foregroundStyle(Color.muted)
                }
                Spacer()
                Faces(state: state)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Color.muted)
            }
            .padding(16).background(Color.card, in: .rect(cornerRadius: 18)).contentShape(.rect)
        }
        .buttonStyle(.plain)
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
