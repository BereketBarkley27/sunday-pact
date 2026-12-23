import SwiftUI

/// A year of Sundays for each resolution: twelve months across, one leaf a week.
struct YearView: View {
    let state: PactState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your \(String(state.year))").font(.title(22))
                Spacer()
                Text("Only you see this").font(.body(14)).foregroundStyle(Color.muted)
            }
            ForEach(state.goals) { YearCard(goal: $0, months: Day.sundays(in: state.year)) }
        }
    }
}

private struct YearCard: View {
    let goal: Goal
    let months: [[String]]

    var body: some View {
        let weeks = Dictionary(goal.year.map { ($0.sunday, $0) }) { $1 }
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.text).font(.strong(16))
                Text(summary).font(.body(14)).foregroundStyle(Color.muted)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(months.indices, id: \.self) { i in
                    VStack(spacing: 5) {
                        Text(Day.monthLetters[i]).font(.custom("Figtree-SemiBold", fixedSize: 11)).foregroundStyle(Color.muted)
                        ForEach(months[i], id: \.self) { WeekLeaf(week: weeks[$0]) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mist, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.text). \(summary)")
    }

    private var summary: String {
        goal.answered == 0 ? "Your first leaf is waiting" : "Kept \(goal.kept) of \(goal.answered) \(goal.answered == 1 ? "week" : "weeks")"
    }
}

/// Filled when kept, outlined when not, a dot when there was no post or the week is still to come.
struct WeekLeaf: View {
    let week: Week?
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            if week?.kept == true {
                LeafShape().fill(Color.leaf)
            } else if week?.kept == false {
                LeafShape().fill(.white)
                LeafShape().strokeBorder(Color(hex: 0x7FA891), lineWidth: 1.5)
            } else {
                Circle().fill(week == nil ? Color.pale : Color(hex: 0x8FB3A0)).frame(width: size * 0.3, height: size * 0.3)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Last month, once a month. It asks for nothing except whether the promises still fit.
struct ReviewView: View {
    let review: Review
    let state: PactState
    let change: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your \(Day.month(review.month))").font(.title(30))
                    Text(opening).foregroundStyle(Color.muted)
                }
                ForEach(review.goals) { line in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(line.text).font(.strong(17))
                        HStack(spacing: 8) {
                            ForEach(weeks(line), id: \.sunday) { WeekLeaf(week: $0, size: 26) }
                            Spacer()
                            Text("\(line.kept) of \(line.of) kept").font(.strong(15)).foregroundStyle(Color.leaf)
                        }
                        if line.kept * 2 < line.of { Text("Try a smaller promise this month.").font(.body(15)).foregroundStyle(Color.muted) }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.mist, in: .rect(cornerRadius: 18))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(20).padding(.top, 16)
        }
        .font(.body(16)).foregroundStyle(Color.ink)
        .background(Color.white)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Keep my promises") { dismiss() }.buttonStyle(MainButton())
                Button("Change something") { dismiss(); change() }.buttonStyle(TextLink())
            }
            .padding(.horizontal, 20).padding(.top, 12).background(.white)
        }
    }

    private var opening: String {
        let kept = review.goals.map(\.kept).reduce(0, +)
        return kept == 0 ? "A quiet month. This one is a clean page." : "You kept \(kept) \(kept == 1 ? "promise" : "promises"). Do they still fit?"
    }

    /// The month's leaves come from the year, except in January, when last year's have gone.
    private func weeks(_ line: Review.Line) -> [Week] {
        let known = state.goals.first { $0.id == line.id }?.year.filter { $0.sunday.hasPrefix(review.month) } ?? []
        return known.isEmpty ? (0..<line.of).map { Week(sunday: "\($0)", kept: $0 < line.kept) } : known
    }
}
