import CoreGraphics
import Foundation
import simd

/// Cached per Metal surface. Store only projected joints, never a SwiftUI
/// publication per frame. Coordinates match the square orthographic projection.
final class CompanionTouchMap {
    typealias Point = SIMD2<Float>
    private var head = Point.zero
    private var dial = Point.zero
    private var left = Point.zero
    private var right = Point.zero
    private var jacket = Point.zero
    private var leftSleeve = Point.zero
    private var rightSleeve = Point.zero
    private var scale: Float = 0
    private var taps = 0
    private var previous: TimeInterval?

    static func raisedPalm(in pose: CompanionPose) -> Point {
        let hand = pose.joints[CompanionBone.rightPalm.rawValue]
        let p = pose.view * (hand * SIMD4(0,-6,0,1))
        return Point(0.5+p.x/pose.span,0.5-p.y/pose.span)
    }

    func project(_ pose: CompanionPose) {
        scale = 1/pose.span
        func point(_ bone: CompanionBone, _ local: SIMD3<Float>) -> Point {
            let p = pose.view * (pose.joints[bone.rawValue] * SIMD4(local,1))
            return Point(0.5+p.x*scale,0.5-p.y*scale)
        }
        head = point(.head,[0,8,2])
        dial = point(.leftForearm, CompanionBone.dial)
        left = point(.leftPalm,[0,-6,0])
        right = Self.raisedPalm(in: pose)
        jacket = point(.jacket,[0,24,1])
        leftSleeve = point(.leftArm,[0,-8,0])
        rightSleeve = point(.rightArm,[0,-8,0])
    }

    func target(at p: Point) -> CompanionTouch? {
        guard scale > 0 else { return nil }
        let watch = simd_distance(p,dial)
        let hand = min(simd_distance(p,left), simd_distance(p,right))
        if min(watch,hand) < 10*scale { return watch < hand ? .watch : .palm }
        if simd_distance(p,head) < 17*scale { return .head }
        if simd_length((p-jacket)/Point(19,25)) < scale ||
            min(simd_distance(p,leftSleeve), simd_distance(p,rightSleeve)) < 10*scale { return .outfit }
        return nil
    }

    func hitsRaisedPalm(at point: CGPoint, side: CGFloat) -> Bool {
        guard side > 0, scale > 0 else { return false }
        let tap = Point(Float(point.x / side),Float(point.y / side))
        return simd_distance(tap,right) < max(26 / Float(side), 13 * scale)
    }

    func touch(at location: CGPoint, side: CGFloat, origin: CGPoint = .zero,
               time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> CompanionTouch? {
        guard side > 0 else { return nil }
        let p = Point(Float((location.x-origin.x)/side),Float((location.y-origin.y)/side))
        guard let target = target(at: p) else {
            previous = nil
            return nil
        }
        taps = time - (previous ?? -1) < 0.65 ? taps + 1 : 1
        previous = time
        return taps >= 3 ? .playful : target
    }
}
