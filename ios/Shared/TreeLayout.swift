import SwiftUI

/// Where the tree's branches, leaves and flowers go. The app and the widget draw the same tree.
struct TreeLayout {
    static let canvas = CGSize(width: 310, height: 226)
    private static let small: [CGPoint] = [
        (155, 30), (104, 50), (206, 50), (60, 80), (155, 84), (250, 80), (26, 118), (98, 112), (212, 112), (284, 118), (62, 154), (248, 154),
    ].map { CGPoint(x: $0.0, y: $0.1) }
    static let flowers: [CGPoint] = [
        (134, 22), (229, 42), (77, 68), (132, 96), (272, 101), (35, 96), (178, 69),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    let count: Int

    var spots: [CGPoint] {
        guard count > Self.small.count else { return Self.small }
        return (0..<count).map { i in  // a sunflower spiral keeps any number of leaves evenly apart
            let r = sqrt((Double(i) + 0.5) / Double(count)), turn = Double(i) * 2.39996
            return CGPoint(x: 155 + 138 * r * cos(turn), y: 92 + 74 * r * sin(turn))
        }
    }

    var leafSize: CGFloat { count <= 12 ? 32 : count <= 20 ? 27 : count <= 30 ? 23 : count <= 50 ? 18 : 13 }

    static let ground = Path { p in p.move(to: CGPoint(x: 105, y: 223)); p.addLine(to: CGPoint(x: 205, y: 223)) }
    static let trunk = Path { p in p.move(to: CGPoint(x: 155, y: 222)); p.addLine(to: CGPoint(x: 155, y: 40)) }

    /// From the trunk out to one leaf. Leaves right above the trunk have none.
    static func branch(to spot: CGPoint) -> Path {
        Path { p in
            guard abs(spot.x - 155) > 1 else { return }
            p.move(to: CGPoint(x: 155, y: min(212, spot.y + 62)))
            p.addQuadCurve(to: spot, control: CGPoint(x: (155 + spot.x) / 2, y: min(208, spot.y + 48)))
        }
    }
}
