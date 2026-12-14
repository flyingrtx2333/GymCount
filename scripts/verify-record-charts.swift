// ./scripts/check.sh charts — no UIKit, SceneKit renderer or saved user data.
import Foundation
import CoreGraphics

@main enum VerifyRecordCharts {
    static func main() {
        checkCurve()
        checkProjection()
        print("Timeline peaks, gaps, inspection and muscle callout bounds passed")
    }

    static func checkCurve() {
        let empty: [WorkoutSensorVector] = []
        precondition(WorkoutCurve.nearest(in: empty, to: 0) == nil)
        precondition(WorkoutCurve.points(in: empty, visible: 0...1).isEmpty)
        var samples = [WorkoutSensorVector]()
        for i in 0..<2400 {
            let time = Double(i) / 100 + (i < 1200 ? 0 : 1)
            samples.append(.init(t: time, x: i == 2 ? 7 : 0, y: i == 3 ? -8 : 0, z: 1))
        }
        let points = WorkoutCurve.points(in: samples, visible: 0...25)
        precondition(points.contains { $0.axis == 0 && $0.index == 2 && $0.value == 7 })
        precondition(points.contains { $0.axis == 1 && $0.index == 3 && $0.value == -8 })
        precondition(Set(points.map(\.id)).count == points.count)
        for axis in 0..<3 {
            let track = points.filter { $0.axis == axis }
            precondition(track.first?.index == 0 && track.last?.index == 2399)
            precondition(track.allSatisfy { $0.segment == ($0.index < 1200 ? 0 : 1) })
            precondition(zip(track, track.dropFirst()).allSatisfy { $0.time < $1.time })
        }
        precondition(WorkoutCurve.nearest(in: samples, to: 12.5) == nil)
        precondition(WorkoutCurve.nearest(in: samples, to: 13.003)?.t == 13)
        let window = WorkoutCurve.points(in: samples, visible: 11.99...13)
        precondition(window.count == 6 && window.allSatisfy { (1199...1200).contains($0.index) })
    }

    static func checkProjection() {
        let left = CGPoint(x: 90, y: 100), right = CGPoint(x: 210, y: 100)
        let pin = ProjectedMuscleAnchor.fit(left: left, right: right, preferLeft: true, width: 300) {
            hypot($0.x - left.x, $0.y - left.y) < 1 || $0.x > 150
        }
        precondition(pin?.point == right && pin?.left == false)
        precondition(pin?.contains(right) == true && pin?.contains(left) == false)
        let small = ProjectedMuscleAnchor.fit(left: left, right: right, preferLeft: true, width: 300) {
            hypot($0.x - left.x, $0.y - left.y) <= 2.5
        }
        precondition(small?.radius == 1.6)
        let outside = ProjectedMuscleAnchor.fit(left: .init(x: 60, y: 10), right: .init(x: 240, y: 10),
                                                preferLeft: false, width: 300) { _ in true }
        precondition(outside == nil)
        precondition(MuscleCameraTarget(yaw: .pi).back && MuscleCameraTarget(yaw: .pi / 2).side)
    }
}
