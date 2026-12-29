import SwiftUI

/// A year of Sundays for one resolution: twelve months across, one leaf a week.
struct YearCard: View {
    let goal: Goal
    let year: Int
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    private var months: [[String]] { Day.sundays(in: year) }

    var body: some View {
        let weeks = Dictionary(goal.year.map { ($0.sunday, $0) }) { $1 }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(goal.summary)
                Spacer()
                Text("Only you see this").font(.body(13)).foregroundStyle(Color.muted)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(months.indices, id: \.self) { i in
                    VStack(spacing: 5) {
                        Text(Day.monthLetters[i]).font(.custom("Figtree-Regular", fixedSize: 11)).foregroundStyle(Color.muted)
                        ForEach(months[i], id: \.self) { WeekLeaf(week: weeks[$0]) }
                            .scaleEffect(grown || calm ? 1 : 0.2).opacity(grown || calm ? 1 : 0)
                            .animation(calm ? nil : .spring(duration: 0.4, bounce: 0.25).delay(Double(i) * 0.02), value: grown)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: Corner.block))
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.text). \(goal.summary)")
    }
}

/// Green when kept, pale when not, a dot when there was no post or the week is still to come.
struct WeekLeaf: View {
    let week: Week?
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            if week?.kept == true {
                LeafShape().fill(Color.leaf)
            } else if week?.kept == false {
                LeafShape().fill(Color.pale)
            } else {
                Circle().fill(week == nil ? Color.pale : Color.wood).frame(width: size * 0.3, height: size * 0.3)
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
                    Text("Your \(Day.month(review.month))").font(.title(24)).accessibilityAddTraits(.isHeader)
                    Text(opening).foregroundStyle(Color.muted)
                }
                ForEach(Array(review.goals.enumerated()), id: \.element.id) { i, line in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(line.text).font(.strong(15))
                        HStack(spacing: 8) {
                            ForEach(weeks(line), id: \.sunday) { WeekLeaf(week: $0, size: 26) }
                            Spacer()
                            Text("\(line.kept) of \(line.of) kept").font(.strong(14)).foregroundStyle(Color.leaf)
                        }
                        if line.kept * 2 < line.of { Text("Try a smaller promise this month.").font(.body(14)).foregroundStyle(Color.muted) }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.card, in: .rect(cornerRadius: Corner.block))
                    .accessibilityElement(children: .combine)
                    .arrive(i + 1)
                }
            }
            .padding(20).padding(.top, 16)
        }
        .font(.body(15)).foregroundStyle(Color.ink)
        .background(Color.page)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Keep my promises") { dismiss() }.buttonStyle(MainButton())
                Button("Change something") { dismiss(); change() }.buttonStyle(TextLink())
            }
            .padding(.horizontal, 20).padding(.vertical, 12).background(Color.page)
        }
        .sheetSize(460, 600)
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
