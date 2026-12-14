import Foundation
import CoreGraphics

struct MuscleCameraTarget: Equatable {
    var yaw: Float = 0
    var pitch: Float = 0
    var revision = 0

    var back: Bool { cos(yaw) < 0 }
    var side: Bool { abs(cos(yaw)) < 0.7071 }
}

struct ProjectedMuscleAnchor: Equatable {
    let point: CGPoint
    let left: Bool
    let radius: CGFloat

    static let stroke: CGFloat = 0.8
    func contains(_ tap: CGPoint) -> Bool {
        hypot(tap.x - point.x, tap.y - point.y) <= radius + Self.stroke / 2
    }

    private static let directions: [CGPoint] = (0..<12).map { i in
        let angle = CGFloat(i) * .pi / 6
        return CGPoint(x: cos(angle), y: sin(angle))
    }

    // Prefer the original label side. Try its mirror before reducing the
    // marker on narrow muscle heads. An occluded pair gets no callout.
    static func fit(left: CGPoint, right: CGPoint, preferLeft: Bool, width: CGFloat,
                    contains: (CGPoint) -> Bool) -> Self? {
        for radius: CGFloat in [2.4, 1.6] {
            let extent = (radius + stroke / 2) / cos(.pi / 12) + 0.12
            for side in [preferLeft, !preferLeft] {
                let point = side ? left : right
                guard (side ? point.x : width - point.x) >= 73, contains(point) else { continue }
                if directions.allSatisfy({ unit in
                    contains(CGPoint(x: point.x + unit.x * extent, y: point.y + unit.y * extent))
                }) {
                    return Self(point: point, left: side, radius: radius)
                }
            }
        }
        return nil
    }
}
