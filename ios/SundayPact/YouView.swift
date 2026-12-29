import SwiftUI

/// My year, my resolutions, my badges and the settings.
struct YouView: View {
    enum Place: Hashable { case goal(String), settings }
    let state: PactState
    let openToday: () -> Void
    @AppStorage(DayMarks.place) private var saved = Data()
    @Environment(Store.self) private var store
    @State private var path: [Place] = Launch.opens("settings") || Launch.opens("practice") ? [.settings] : []
    @State private var adding = Launch.opens("add")
    @State private var badge: Badge?
    @State private var badgesIn = false
    @Environment(\.accessibilityReduceMotion) private var calm

    private var badges: [Badge] { state.badges.all }

    var body: some View {
        Pages(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Device.isMac ? 20 : 12) {
                    HStack {
                        Text("Your \(String(state.year))").font(.title(24)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        #if os(iOS)  // the Mac has it in the sidebar
                        Button { path = [.settings] } label: {
                            Image(systemName: "gearshape").font(.system(size: 19)).foregroundStyle(Color.muted).frame(width: 44, height: 44)
                        }
                        .padding(.trailing, -10).accessibilityLabel("Settings")
                        #endif
                    }
                    Columns(spacing: 32) {
                        if posted { stats } else { waiting.arrive() }
                        resolutions
                        #if os(iOS)
                        days
                        #endif
                    } aside: {
                        #if os(macOS)
                        days
                        #endif
                        badgeGrid
                    }
                }
                .padding(Device.isMac ? 28 : 20)
            }
            .refreshable { await store.load() }
            .background(Color.page)
        } page: { place in
            Group {
                switch place {
                case .goal(let id): GoalPage(id: id)
                case .settings: SettingsView()
                }
            }
            .font(.body(15)).foregroundStyle(Color.ink)
        }
        .sheet(isPresented: $adding) { NewGoalPopup() }
        .sheet(item: $badge) { BadgePopup(badge: $0) }
        .onAppear {
            if ["goal", "card", "season", "habit", "promise", "small"].contains(where: Launch.opens), path.isEmpty, let first = state.goals.dropFirst(UserDefaults.standard.integer(forKey: "goalAt")).first { path = [.goal(first.id)] }
            if Launch.opens("badge"), badge == nil { badge = badges.first }
        }
    }

    private var resolutions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Resolutions").font(.title(18)).accessibilityAddTraits(.isHeader)
            if state.goals.isEmpty {
                Text("Bring everything you want this year, big or small. Each one gets a small promise you can keep even in a busy week.").font(.body(14)).foregroundStyle(Color.muted)
            }
            ForEach(Array(state.goals.enumerated()), id: \.element.id) { i, goal in
                Button { path = [.goal(goal.id)] } label: { GoalCard(goal: goal, year: state.year, today: state.today) }.buttonStyle(PressStyle()).arrive(i + 2)
            }
            if state.goals.count < Pact.mostGoals {
                Button { adding = true } label: {
                    Label(state.goals.isEmpty ? "Add your first resolution" : "Add another", systemImage: "plus")
                }
                .buttonStyle(TextLink())
            }
        }
    }

    @ViewBuilder private var days: some View {
        if !state.goals.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your days").font(.title(18)).accessibilityAddTraits(.isHeader)
                RecentDays(goals: state.goals, today: state.today, start: openToday)
            }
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
                ForEach(Array(badges.enumerated()), id: \.element.id) { i, one in
                    Button { badge = one } label: {
                        VStack(spacing: 8) {
                            BadgeIcon(badge: one, size: 54)
                            Text(one.name).font(.body(13)).foregroundStyle(one.earned ? Color.ink : .muted).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).contentShape(.rect)
                    }
                    .buttonStyle(PressStyle()).accessibilityValue(one.earned ? "Earned" : "Not earned yet")
                    .opacity(badgesIn || calm ? 1 : 0).offset(y: badgesIn || calm ? 0 : 10)
                    .animation(calm ? nil : Motion.settle.delay(Double(min(i, 8)) * 0.04), value: badgesIn)
                    .onAppear { badgesIn = true }  // kept here, so a badge doesn't arrive again on each scroll
                }
            }
        }
    }

    private var posted: Bool { state.goals.contains { $0.answered > 0 } }
    private var active: Int { DayMarks(saved).active(state.goals.map(\.id), year: state.year) }

    /// Instead of three zeros, before the first post of the year.
    private var waiting: some View {
        let sunday = state.round.map { $0.isIn && !$0.posted ? $0.sunday : state.next } ?? state.next, days = Day.between(state.today, sunday)
        return HStack(spacing: 16) {
            Image(systemName: "leaf").font(.system(size: 18)).foregroundStyle(Color.muted).frame(width: 48, height: 48).background(Color.well, in: LeafShape()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your first leaf is waiting")
                Text(days <= 0 ? "Post your week today to grow it." : "It can grow on \(Day.long(sunday)).").font(.body(13)).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(16).background(Color.card, in: .rect(cornerRadius: Corner.block)).accessibilityElement(children: .combine)
    }

    /// This year in three numbers. They count the resolutions still on the list.
    private var stats: some View {
        let weeks = Dictionary(grouping: state.goals.flatMap(\.year), by: \.sunday).sorted { $0.key < $1.key }.map { $0.value.contains { $0.kept != nil } }
        var run = 0, best = 0
        for posted in weeks { run = posted ? run + 1 : 0; best = max(best, run) }
        return HStack(spacing: 8) {
            Stat(value: "\(state.goals.map(\.kept).reduce(0, +))", label: "leaves grown").arrive()
            Stat(value: "\(active)", label: active == 1 ? "day marked" : "days marked").arrive(1)
            Stat(value: "\(best)", label: best == 1 ? "Sunday in a row" : "Sundays in a row").arrive(2)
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
