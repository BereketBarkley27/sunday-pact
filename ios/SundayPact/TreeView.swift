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
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown = false

    private static let canvas = CGSize(width: 310, height: 226)
    private static let small: [CGPoint] = [
        (155, 30), (104, 50), (206, 50), (60, 80), (155, 84), (250, 80), (26, 118), (98, 112), (212, 112), (284, 118), (62, 154), (248, 154),
    ].map { CGPoint(x: $0.0, y: $0.1) }
    private static let flowers: [CGPoint] = [
        (130, 20), (232, 40), (80, 66), (128, 98), (270, 98), (36, 92), (182, 66),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    private var spots: [CGPoint] {
        guard leaves.count > Self.small.count else { return Self.small }
        return leaves.indices.map { i in  // a sunflower spiral keeps any number of leaves evenly apart
            let r = sqrt((Double(i) + 0.5) / Double(leaves.count)), turn = Double(i) * 2.39996
            return CGPoint(x: 155 + 138 * r * cos(turn), y: 92 + 74 * r * sin(turn))
        }
    }

    private var size: CGFloat { leaves.count <= 12 ? 40 : leaves.count <= 20 ? 32 : 26 }

    private var wood: Color { onWhite ? Color(hex: 0x8DBFA5) : .branch }
    private var fullColor: Color { onWhite ? .leaf : .fresh }

    var body: some View {
        GeometryReader { space in
            let scale = space.size.width / Self.canvas.width
            ZStack {
                branches.stroke(wood, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                trunk.stroke(wood, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                ForEach(Array(leaves.count..<max(leaves.count, spots.count)), id: \.self) { i in  // a branch nobody has a promise for ends in a bud
                    Circle().fill(wood).frame(width: 12, height: 12).position(spots[i])
                }
                ForEach(Array(leaves.enumerated()), id: \.offset) { i, leaf in
                    leafView(leaf, order: i).position(spots[i])
                }
                if bloomed {
                    ForEach(Self.flowers.indices, id: \.self) { i in
                        Flower(petals: onWhite ? .fresh : .white).scaleEffect(grown ? 1 : 0).position(Self.flowers[i])
                            .animation(calm ? nil : .spring(duration: 0.5, bounce: 0.5).delay(0.6 + Double(i) * 0.07), value: grown)
                    }
                }
            }
            .frame(width: Self.canvas.width, height: Self.canvas.height)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .aspectRatio(Self.canvas, contentMode: .fit)
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Group tree with \(leaves.filter(\.kept).count) of \(leaves.count) leaves grown")
    }

    private func leafView(_ leaf: Leaf, order: Int) -> some View {
        let full = leaf.kept && grown
        return ZStack {
            LeafShape().fill(full ? fullColor : onWhite ? .white : .deep)
            LeafShape().strokeBorder(full ? fullColor : onWhite ? wood : Color(hex: 0x4F9A76), lineWidth: 2)
            Text(leaf.letter).font(.custom("Figtree-SemiBold", fixedSize: 13))
                .foregroundStyle(onWhite ? (full ? Color.white : .leaf) : (full ? Color.deep : .pale))
        }
        .frame(width: size, height: size)
        .scaleEffect(full ? 1 : 0.85)
        .animation(calm ? nil : .spring(duration: 0.5, bounce: 0.45).delay(Double(order) * 0.04), value: full)
    }

    private var trunk: Path {
        Path { p in
            p.move(to: CGPoint(x: 155, y: 222)); p.addLine(to: CGPoint(x: 155, y: 40))
            p.move(to: CGPoint(x: 105, y: 223)); p.addLine(to: CGPoint(x: 205, y: 223))
        }
    }

    private var branches: Path {
        Path { p in
            for s in spots where abs(s.x - 155) > 1 {
                p.move(to: CGPoint(x: 155, y: min(212, s.y + 62)))
                p.addQuadCurve(to: s, control: CGPoint(x: (155 + s.x) / 2, y: min(208, s.y + 48)))
            }
        }
    }
}

private struct Flower: View {
    let petals: Color

    var body: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { i in
                Circle().fill(petals).frame(width: 10, height: 10).offset(y: -6).rotationEffect(.degrees(Double(i) * 72))
            }
            Circle().fill(Color.leaf).frame(width: 7, height: 7)
        }
    }
}
