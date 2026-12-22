import SwiftUI

struct Leaf: Equatable {
    let letter: String
    let kept: Bool
}

/// The group's tree. Every promise is a leaf; kept ones fill in, and the tree flowers when the group hits its target.
struct TreeView: View {
    let leaves: [Leaf]
    let bloomed: Bool
    var onWhite = false  // on a white screen instead of the dark green card
    var paused = false  // something covers the tree, so hold new growth until it can be seen
    var bloomID: String?  // names this bloom, so its loose petals fall once and not on every launch
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown: [Int: Double] = [:]  // the leaves that are out, and how long each one waited its turn
    @State private var planted = false
    @State private var visible = false
    @State private var flowering = false
    @State private var flowerDelay = 0.0
    @State private var drifts = 0

    private var layout: TreeLayout { TreeLayout(count: leaves.count) }
    private var spots: [CGPoint] { layout.spots }
    private var size: CGFloat { layout.leafSize }

    private var wood: Color { onWhite ? Color(hex: 0x8DBFA5) : .branch }
    private var fullColor: Color { onWhite ? .leaf : .fresh }
    private var petals: Color { onWhite ? .fresh : .white }

    var body: some View {
        GeometryReader { space in
            let scale = space.size.width / TreeLayout.canvas.width
            ZStack {
                layout.branches.stroke(wood, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                layout.trunk.stroke(wood, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                ForEach(Array(leaves.count..<max(leaves.count, spots.count)), id: \.self) { i in  // a branch nobody has a promise for ends in a bud
                    Circle().fill(wood).frame(width: 12, height: 12).position(spots[i])
                }
                ForEach(Array(leaves.enumerated()), id: \.offset) { i, leaf in
                    leafView(leaf, index: i).position(spots[i])
                }
                ForEach(TreeLayout.flowers.indices, id: \.self) { i in
                    Flower(petals: petals, open: flowering, delay: flowerDelay + Double(i) * 0.09, calm: calm).position(TreeLayout.flowers[i])
                }
                if !calm {
                    ForEach(TreeLayout.flowers.indices, id: \.self) { i in
                        DriftingPetal(color: petals, order: i, delay: flowerDelay + 0.5, trigger: drifts).position(TreeLayout.flowers[i])
                    }
                }
            }
            .frame(width: TreeLayout.canvas.width, height: TreeLayout.canvas.height)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .aspectRatio(TreeLayout.canvas, contentMode: .fit)
        .onAppear { visible = true; grow() }
        .onDisappear { visible = false }
        .onChange(of: Snapshot(leaves: leaves, bloomed: bloomed, paused: paused)) { grow() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Group tree with \(leaves.filter(\.kept).count) of \(leaves.count) leaves grown")
    }

    /// The empty leaf stays put; a kept one unfurls over it from the end of its branch.
    private func leafView(_ leaf: Leaf, index: Int) -> some View {
        let full = grown[index] != nil, delay = grown[index] ?? 0
        let lean = spots[index].x - 155  // which way the branch comes in
        let stem = UnitPoint(x: lean > 1 ? 0.15 : lean < -1 ? 0.85 : 0.5, y: 0.95)
        let moves = full && !calm
        return ZStack {
            leafFace(leaf, full: false).scaleEffect(0.85)
            leafFace(leaf, full: true)
                .scaleEffect(full || calm ? 1 : 0.05, anchor: stem)
                .rotationEffect(.degrees(full || calm ? 0 : lean < -1 ? 50 : -50), anchor: stem)
                .opacity(full ? 1 : 0)
                .animation(moves ? .spring(duration: 0.6, bounce: 0.45).delay(delay) : .easeOut(duration: 0.3), value: full)
        }
        .frame(width: size, height: size)
    }

    private func leafFace(_ leaf: Leaf, full: Bool) -> some View {
        ZStack {
            LeafShape().fill(full ? fullColor : onWhite ? .white : .deep)
            LeafShape().strokeBorder(full ? fullColor : onWhite ? wood : Color(hex: 0x4F9A76), lineWidth: 2)
            Text(leaf.letter).font(.custom("Figtree-SemiBold", fixedSize: 13))
                .foregroundStyle(onWhite ? (full ? Color.white : .leaf) : (full ? Color.deep : .pale))
        }
    }

    private struct Snapshot: Equatable {
        let leaves: [Leaf]
        let bloomed, paused: Bool
    }

    /// Grows what is new since the last look. Leaves that already grew stay as they are.
    private func grow() {
        guard visible, !paused else { return }
        let first = !planted
        planted = true
        let kept = leaves.indices.filter { leaves[$0].kept }
        let new = kept.filter { grown[$0] == nil }
        let wait = first ? 0 : 0.2, step = min(first ? 0.05 : 0.14, 1.2 / Double(max(new.count, 1)))  // big groups finish as fast as small ones
        var next = grown.filter { kept.contains($0.key) }
        for (order, i) in new.enumerated() { next[i] = wait + Double(order) * step }
        grown = next
        guard bloomed != flowering else { return }
        if bloomed {
            flowerDelay = new.isEmpty ? 0.1 : wait + Double(new.count - 1) * step + 0.5
            if !first || isNewBloom { drifts += 1 }
            if let bloomID { UserDefaults.standard.set(bloomID, forKey: "bloomSeen") }
        }
        flowering = bloomed
    }

    private var isNewBloom: Bool { bloomID == nil || UserDefaults.standard.string(forKey: "bloomSeen") != bloomID }
}

/// Opens from the middle, one petal after another.
private struct Flower: View {
    let petals: Color
    let open: Bool
    let delay: Double
    let calm: Bool

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { i in
                Circle().fill(petals).frame(width: 10, height: 10)
                    .scaleEffect(open || calm ? 1 : 0.1)
                    .offset(y: open || calm ? -6 : 0)
                    .opacity(open ? 1 : 0)
                    .animation(opening(after: 0.08 + Double(i) * 0.06), value: open)
                    .rotationEffect(.degrees(Double(i) * 72))
            }
            Circle().fill(Color.leaf).frame(width: 7, height: 7)
                .scaleEffect(open || calm ? 1 : 0.1)
                .opacity(open ? 1 : 0)
                .animation(opening(after: 0), value: open)
        }
    }

    private func opening(after wait: Double) -> Animation {
        open && !calm ? .spring(duration: 0.45, bounce: 0.5).delay(delay + wait) : .easeOut(duration: 0.3)
    }
}

/// One loose petal that floats down when the tree blooms, then is gone.
private struct DriftingPetal: View {
    private struct Flight {
        var fall = 0.0, opacity = 0.0
    }

    let color: Color
    let order: Int
    let delay: Double
    let trigger: Int

    var body: some View {
        let wait = delay + Double(order) * 0.12, side: Double = order.isMultiple(of: 2) ? 1 : -1
        Ellipse().fill(color).frame(width: 8, height: 6)
            .keyframeAnimator(initialValue: Flight(), trigger: trigger) { petal, now in
                petal.rotationEffect(.degrees(now.fall * 200 * side))
                    .offset(x: side * (now.fall * 14 + sin(now.fall * 8) * 8), y: now.fall * 95)
                    .opacity(now.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.fall) {
                    LinearKeyframe(0, duration: wait)
                    LinearKeyframe(1, duration: 1.8)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: wait)
                    LinearKeyframe(0.9, duration: 0.3)
                    LinearKeyframe(0.9, duration: 0.7)
                    LinearKeyframe(0, duration: 0.8)
                }
            }
    }
}
