import SwiftUI

/// One promise this week: how far along it is, and the days I worked on it. Only my own devices share the marks.
struct PromiseDays: View {
    let goal: Goal
    let sunday: String?  // nil when there is nothing to mark
    let today: String
    @AppStorage(DayMarks.place) private var saved = Data()
    @State private var looking = false
    @State private var planning: PlanPart?
    @Environment(\.accessibilityReduceMotion) private var calm
    private static let bounce: AnyTransition = .scale(scale: 0.4).combined(with: .opacity).animation(.spring(duration: 0.45, bounce: 0.5))

    var body: some View {
        let marks = DayMarks(saved), days = sunday.map(Day.week) ?? [], done = days.filter { marks.has(goal.id, $0) }.count
        let target = DayMarks.target(of: goal.weekly), reached = target.map { done >= $0 } ?? false
        VStack(alignment: .leading, spacing: 12) {
            Button { looking = true } label: {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.weekly)
                        Text(goal.text).font(.body(13)).foregroundStyle(Color.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 12)
                    if !days.isEmpty {
                        if reached {
                            Label("Done", systemImage: "checkmark").font(.body(13)).foregroundStyle(Color.leaf)
                                .transition(calm ? .opacity : Self.bounce)
                        } else if let target {
                            Text("\(done) of \(target)").font(.body(13)).foregroundStyle(done > 0 ? Color.leaf : .muted).contentTransition(.numericText())
                        } else if done > 0 {
                            Text(done == 1 ? "1 day" : "\(done) days").font(.body(13)).foregroundStyle(Color.leaf).contentTransition(.numericText())
                        }
                    }
                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Color.muted).accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle()).accessibilityHint("Shows the days you marked")
            if !days.isEmpty {
                if let target, target > 1 { ProgressLine(part: Double(done) / Double(target)) }
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        DayLeaf(day: day, label: Day.letter(day), on: marks.has(goal.id, day), today: today) {
                            #if os(macOS)
                            if !marks.has(goal.id, day) { FirstTry.did(.mark) }
                            #endif
                            saved = marks.toggled(goal.id, day)
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: done)
                .sensoryFeedback(.success, trigger: reached) { _, now in now }
                if days.contains(today) { RoughDay(goal: goal, today: today, reached: reached, open: $planning) }
            }
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: Device.isMac ? .infinity : nil, alignment: .topLeading).background(Color.card, in: .rect(cornerRadius: Corner.block))
        .animation(calm ? nil : .snappy, value: done)
        .planPopup($planning, goal: goal, today: today)
        .sheet(isPresented: $looking) {
            Popup {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.text).font(.title(21)).accessibilityAddTraits(.isHeader)
                    Text(goal.weekly).font(.body(14)).foregroundStyle(Color.muted)
                }
                MonthCard(goal: goal, today: today)
            }
        }
    }
}

/// How far along something is.
struct ProgressLine: View {
    let part: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.well)
                Capsule().fill(Color.leaf).frame(width: space.size.width * (shown || calm ? min(max(part, 0), 1) : 0))
            }
        }
        .frame(height: 6).accessibilityHidden(true)
        .onAppear { withAnimation(.smooth(duration: 0.5).delay(0.15)) { shown = true } }
    }
}

/// A day to tap. Days still to come can't be marked.
struct DayLeaf: View {
    let day, label: String
    let on: Bool
    let today: String
    let tap: () -> Void
    @State private var marked = 0  // goes up each time the day is marked, and not when it is cleared

    var body: some View {
        Button(action: tap) {
            Text(label).font(.custom("Figtree-Regular", fixedSize: 13)).foregroundStyle(on ? Color.onLeaf : .muted)
                .frame(width: 34, height: 34).background(on ? Color.leaf : day > today ? .clear : .well, in: LeafShape())
                .overlay { if day == today && !on { LeafShape().strokeBorder(Color.wood, lineWidth: 1.5) } }
                .animation(.easeOut(duration: 0.2), value: on).pop(on: marked)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(day > today)
        .onChange(of: on) { _, now in if now { marked += 1 } }
        .accessibilityLabel(Day.long(day)).accessibilityValue(on ? "Done" : "Not marked")
    }
}

/// A month of days for one resolution. Past days can be filled in or fixed.
struct MonthCard: View {
    let goal: Goal
    let today: String
    @AppStorage(DayMarks.place) private var saved = Data()
    @State private var back = 0  // months before this one
    @State private var side: CGFloat = 0  // where the next month comes in from
    @Environment(\.accessibilityReduceMotion) private var calm

    private var month: String {
        let year = Int(today.prefix(4)) ?? 2027, n = (Int(today.dropFirst(5).prefix(2)) ?? 1) - 1 - back + 24
        return String(format: "%04d-%02d", year - 2 + n / 12, n % 12 + 1)
    }

    var body: some View {
        let marks = DayMarks(saved), grid = Day.month(days: month), done = marks.count(goal.id, month: month)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Day.month(month)).font(.title(16)).accessibilityAddTraits(.isHeader)
                    if done == 0 {
                        Text("\(Device.tap) a day you did something").font(.body(13)).foregroundStyle(Color.muted)
                    } else {
                        Text(done == 1 ? "1 day" : "\(done) days").font(.body(13)).foregroundStyle(Color.leaf).contentTransition(.numericText())
                    }
                }
                .animation(calm ? nil : .snappy, value: done)
                Spacer()
                arrow("chevron.left", "Month before", off: back >= 11) { turn(1) }
                arrow("chevron.right", "Month after", off: back == 0) { turn(-1) }
            }
            ZStack(alignment: .top) {
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 0), count: 7), spacing: 0) {
                    ForEach(Array(Day.week(ending: "2027-01-03").enumerated()), id: \.offset) { _, day in
                        Text(Day.letter(day)).font(.custom("Figtree-Regular", fixedSize: 11)).foregroundStyle(Color.muted).accessibilityHidden(true)
                    }
                    ForEach(0..<grid.blanks, id: \.self) { _ in Color.clear.frame(height: 44) }
                    ForEach(grid.days, id: \.self) { day in
                        DayLeaf(day: day, label: String(Int(day.suffix(2)) ?? 0), on: marks.has(goal.id, day), today: today) { saved = marks.toggled(goal.id, day) }
                    }
                }
                .id(month).transition(.asymmetric(insertion: .offset(x: side).combined(with: .opacity), removal: .opacity))
            }
            .sensoryFeedback(.selection, trigger: done)
            HStack {
                Text(weeks(marks)).foregroundStyle(Color.muted)
                Spacer()
                Text("Only you see this").foregroundStyle(Color.muted)
            }
            .font(.body(13)).padding(.top, 4)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
    }

    private func turn(_ months: Int) {
        withAnimation(calm ? nil : .snappy(duration: 0.3)) {
            side = months > 0 ? -16 : 16
            back += months
        }
    }

    private func weeks(_ marks: DayMarks) -> String {
        let sunday = (0..<7).map { Pact.shift(today, by: $0) }.first { Day.isSunday($0) } ?? today, run = marks.run(goal.id, week: sunday)
        return run > 1 ? "\(run) weeks in a row" : ""
    }

    private func arrow(_ icon: String, _ label: String, off: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(off ? Color.wood : .ink).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(off).accessibilityLabel(label)
    }
}

/// The last five weeks across every resolution. The more promises moved that day, the deeper the green.
struct RecentDays: View {
    let goals: [Goal]
    let today: String
    let start: () -> Void  // where to mark the first day
    @AppStorage(DayMarks.place) private var saved = Data()
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let marks = DayMarks(saved), ids = goals.map(\.id)
        let sunday = (0..<7).map { Pact.shift(today, by: $0) }.first { Day.isSunday($0) } ?? today
        let days = (0..<5).reversed().flatMap { Day.week(ending: Pact.shift(sunday, by: -7 * $0)) }
        let total = days.filter { marks.count(on: $0, ids) > 0 }.count
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(total == 0 ? "Nothing marked yet" : total == 1 ? "1 day" : "\(total) days").foregroundStyle(total > 0 ? Color.leaf : .ink)
                Spacer()
                Text("Last five weeks").font(.body(13)).foregroundStyle(Color.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.element) { i, day in
                    let n = marks.count(on: day, ids)
                    LeafShape().fill(n == 0 ? Color.well : n == 1 && ids.count > 1 ? .wood : .leaf)
                        .overlay { if day == today { LeafShape().strokeBorder(n == 0 ? Color.wood : .ink, lineWidth: 1.5) } }
                        .opacity(!shown && !calm ? 0 : day > today ? 0.4 : 1).frame(width: 24, height: 24).frame(maxWidth: .infinity)
                        .animation(calm ? nil : .easeOut(duration: 0.25).delay(Double(i) * 0.01), value: shown)
                        .onAppear { shown = true }
                }
            }
            if total == 0 {
                Text("Each time you work on a promise, mark the day. This fills in as you go.").font(.body(13)).foregroundStyle(Color.muted)
                Button("Mark a day", action: start).buttonStyle(ChoiceButton())
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Corner.block))
        .accessibilityElement(children: total == 0 ? .contain : .ignore)
        .accessibilityLabel(total == 0 ? "" : "You marked \(total) \(total == 1 ? "day" : "days") in the last five weeks")
    }
}
