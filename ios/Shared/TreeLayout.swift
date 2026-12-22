import SwiftUI

/// Where the tree's branches, leaves and flowers go. The app and the widget draw the same tree.
struct TreeLayout {
    static let canvas = CGSize(width: 310, height: 226)
    private static let small: [CGPoint] = [
        (155, 30), (104, 50), (206, 50), (60, 80), (155, 84), (250, 80), (26, 118), (98, 112), (212, 112), (284, 118), (62, 154), (248, 154),
    ].map { CGPoint(x: $0.0, y: $0.1) }
    static let flowers: [CGPoint] = [
        (130, 20), (232, 40), (80, 66), (128, 98), (270, 98), (36, 92), (182, 66),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    let count: Int

    var spots: [CGPoint] {
        guard count > Self.small.count else { return Self.small }
        return (0..<count).map { i in  // a sunflower spiral keeps any number of leaves evenly apart
            let r = sqrt((Double(i) + 0.5) / Double(count)), turn = Double(i) * 2.39996
            return CGPoint(x: 155 + 138 * r * cos(turn), y: 92 + 74 * r * sin(turn))
        }
    }

    var leafSize: CGFloat { count <= 12 ? 40 : count <= 20 ? 32 : 26 }

    var trunk: Path {
        Path { p in
            p.move(to: CGPoint(x: 155, y: 222)); p.addLine(to: CGPoint(x: 155, y: 40))
            p.move(to: CGPoint(x: 105, y: 223)); p.addLine(to: CGPoint(x: 205, y: 223))
        }
    }

    var branches: Path {
        Path { p in
            for s in spots where abs(s.x - 155) > 1 {
                p.move(to: CGPoint(x: 155, y: min(212, s.y + 62)))
                p.addQuadCurve(to: s, control: CGPoint(x: (155 + s.x) / 2, y: min(208, s.y + 48)))
            }
        }
    }
}
