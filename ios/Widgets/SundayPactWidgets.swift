import SwiftUI
import WidgetKit

@main
struct SundayPactWidgets: WidgetBundle {
    var body: some Widget {
        TreeWidget()
        #if os(iOS)
        CountdownWidget()
        #endif
    }
}

struct PactEntry: TimelineEntry {
    let date: Date
    let pact: WidgetSnapshot?

    private var today: Date { Calendar.current.startOfDay(for: date) }
    /// A new Sunday has come since the app was last open, so what we saved is last week's.
    var stale: Bool { pact.flatMap { WidgetSnapshot.date($0.next) }.map { today >= $0 } ?? false }
    var isSunday: Bool { days == 0 }
    var owes: Bool { stale || pact?.owes == true }

    /// Days until the next check-in.
    var days: Int? {
        guard let pact, let next = WidgetSnapshot.date(pact.next) else { return nil }
        if let now = pact.sunday.flatMap(WidgetSnapshot.date), now == today { return 0 }
        let gap = Calendar.current.dateComponents([.day], from: today, to: next).day ?? 0
        return gap >= 0 ? gap : (7 - (-gap % 7)) % 7
    }
}

struct PactTimeline: TimelineProvider {
    static let sample = WidgetSnapshot(group: "The Sunday crew", leaves: [true, false, true, true, false, true, true, true, false, true, false],
                                       bloomed: true, sunday: "2027-01-03", owes: false, revealed: true, next: "2027-01-10")

    func placeholder(in context: Context) -> PactEntry { sampleEntry }

    func getSnapshot(in context: Context, completion: @escaping (PactEntry) -> Void) {
        let saved = WidgetSnapshot.read()
        completion(saved == nil && context.isPreview ? sampleEntry : PactEntry(date: .now, pact: saved))
    }

    /// One entry a day, so the countdown moves at midnight without opening the app.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PactEntry>) -> Void) {
        let pact = WidgetSnapshot.read(), midnight = Calendar.current.startOfDay(for: .now)
        let later = (1...8).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: midnight) }
        completion(Timeline(entries: ([.now] + later).map { PactEntry(date: $0, pact: pact) }, policy: .atEnd))
    }

    private var sampleEntry: PactEntry { PactEntry(date: WidgetSnapshot.date("2027-01-04") ?? .now, pact: Self.sample) }
}

// The group's tree, on the Home Screen

struct TreeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tree", provider: PactTimeline()) { TreeWidgetView(entry: $0) }
            .configurationDisplayName("Group tree")
            .description("See your group’s leaves. Results stay hidden until you post.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TreeWidgetView: View {
    let entry: PactEntry
    @Environment(\.widgetFamily) private var family

    private var leaves: [Bool] { entry.stale ? (entry.pact?.leaves ?? []).map { _ in false } : entry.pact?.leaves ?? [] }
    private var bloomed: Bool { !entry.stale && entry.pact?.bloomed == true }

    private var headline: String {
        guard let pact = entry.pact else { return "Plant your tree" }
        if entry.owes { return entry.isSunday ? "It’s Sunday" : "Post your week" }
        if bloomed { return "In full bloom" }
        return pact.revealed ? "\(leaves.filter { $0 }.count) of \(leaves.count) kept" : "Tree planted"
    }

    private var detail: String {
        guard entry.pact != nil else { return "Open the app to start" }
        if entry.owes { return entry.isSunday ? "Post your week" : "See how everyone did" }
        return entry.countdown
    }

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 6) {
                    StillTree(leaves: leaves, bloomed: bloomed)
                    words
                }
            } else {
                HStack(spacing: 18) {
                    StillTree(leaves: leaves, bloomed: bloomed)
                    VStack(alignment: .leading, spacing: 6) {
                        if let group = entry.pact?.group { Text(group).font(.strong(13)).foregroundStyle(Color.leaf).lineLimit(1) }
                        words
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .foregroundStyle(Color.ink)
        .containerBackground(Color.card, for: .widget)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(headline).font(.title(family == .systemSmall ? 17 : 22)).minimumScaleFactor(0.7).lineLimit(family == .systemSmall ? 1 : 2)
            Text(detail).font(.body(13)).foregroundStyle(Color.muted).minimumScaleFactor(0.8).lineLimit(1)
        }
    }
}

/// The app's tree without letters or motion, which widgets can't show.
struct StillTree: View {
    let leaves: [Bool]
    let bloomed: Bool

    var body: some View {
        let layout = TreeLayout(count: leaves.count), spots = layout.spots, wood = Color.wood
        GeometryReader { space in
            ZStack {
                ForEach(spots.indices, id: \.self) { TreeLayout.branch(to: spots[$0]).stroke(wood, style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
                TreeLayout.trunk.stroke(wood, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                TreeLayout.ground.stroke(wood, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                ForEach(spots.indices, id: \.self) { i in
                    if i >= leaves.count {
                        Circle().fill(wood).frame(width: 14, height: 14).position(spots[i])
                    } else {
                        LeafShape().fill(leaves[i] ? Color.leaf : .pale).frame(width: layout.leafSize, height: layout.leafSize).position(spots[i])
                    }
                }
                if bloomed {
                    ForEach(TreeLayout.flowers.indices, id: \.self) { i in
                        ZStack {
                            ForEach(0..<5, id: \.self) { petal in
                                Circle().fill(Color.petal).frame(width: 13, height: 13).offset(y: -8).rotationEffect(.degrees(Double(petal) * 72))
                            }
                            Circle().fill(Color.leaf).frame(width: 8, height: 8)
                        }
                        .position(TreeLayout.flowers[i])
                    }
                }
            }
            .frame(width: TreeLayout.canvas.width, height: TreeLayout.canvas.height)
            .scaleEffect(space.size.width / TreeLayout.canvas.width, anchor: .topLeading)
        }
        .aspectRatio(TreeLayout.canvas, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Group tree")
    }
}

// The countdown, on the Lock Screen. It never shows a name.

#if os(iOS)
struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "countdown", provider: PactTimeline()) { CountdownView(entry: $0) }
            .configurationDisplayName("Sunday countdown")
            .description("Days until your next check-in.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
#endif

extension PactEntry {
    var countdown: String {
        switch days {
        case nil: "Open the app to start"
        case 0?: owes ? "Post your week" : "Done for today"
        case 1?: "Check-in tomorrow"
        case let n?: "Check-in in \(n) days"
        }
    }
}

#if os(iOS)
struct CountdownView: View {
    let entry: PactEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    if let days = entry.days, days > 0 {
                        VStack(spacing: -2) {
                            Text("\(days)").font(.title(24))
                            Text(days == 1 ? "day" : "days").font(.strong(11))
                        }
                    } else {
                        Image(systemName: entry.days == 0 && !entry.owes ? "checkmark" : "leaf.fill").font(.system(size: 22, weight: .semibold))
                    }
                }
            case .accessoryInline:
                Label(entry.countdown, systemImage: "leaf.fill")
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Label("New Year, New Me", systemImage: "leaf.fill").font(.strong(13))
                    Text(entry.countdown).font(.title(18)).minimumScaleFactor(0.7).lineLimit(1)
                    Text(entry.isSunday && entry.owes ? "Then see everyone’s" : "One honest sentence").font(.body(13)).opacity(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.countdown)
    }
}
#endif
