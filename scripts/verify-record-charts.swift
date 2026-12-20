// ./scripts/check.sh charts — no UIKit, SceneKit renderer or saved user data.
import Foundation
import CoreGraphics

@main enum VerifyRecordCharts {
    static func main() {
        checkCurve()
        checkTempo()
        checkProjection()
        print("Rep tempo, timeline peaks, gaps, inspection and muscle callout bounds passed")
    }

    static func checkTempo() {
        let origin = Date(timeIntervalSinceReferenceDate: 800_000_000)
        func group(_ times: [Double?]) -> WorkoutReport.SetRecord {
            let reps = times.enumerated().map { i, duration in
                let end = origin.addingTimeInterval(Double(i + 1) * 3)
                return WorkoutReport.Repetition(id: UUID(), completedAt: end,
                    startedAt: duration.map { end.addingTimeInterval(-$0) }, weight: 10)
            }
            return .init(id: UUID(), exercise: .bicepCurl, repetitions: reps)
        }
        let set = group([0.9, 1, 1, 0.6, 0.6, 1, 1.1, 1.4, 1.6])
        let tempo = RepTempo(set: set, pauses: [])!
        precondition(tempo.measure == .lift && tempo.reference == 1)
        precondition(tempo.seconds.indices.map { tempo.pace(at: $0) } ==
                     [.steady, .steady, .steady, .fast, .fast, .steady, .steady, .slow, .slow])
        precondition(tempo.changes == [.init(pace: .fast, indices: 3..<5), .init(pace: .slow, indices: 7..<9)])
        precondition(tempo.plotPosition(at: 0) == 0.5 && tempo.plotPosition(at: 3)! < 0.35)
        precondition(tempo.plotPosition(at: 7)! > 0.65 && tempo.plotPosition(at: 8)! > tempo.plotPosition(at: 7)!)
        let gaps = RepTempo(set: group([1, 1, 0.6, nil, 0.6, 1, 1]), pauses: [])!
        precondition(gaps.plotPosition(at: 3) == nil && gaps.changes.map(\.indices) == [2..<3, 4..<5])
        let edges = RepTempo(set: group([0.8, 0.9, 1.1, 1.2]), pauses: [])!
        precondition(edges.seconds.indices.allSatisfy { edges.pace(at: $0) == .steady })
        let partial = RepTempo(set: group([1, nil, 1.4, 0]), pauses: [])!
        precondition(partial.reference == nil && partial.seconds[1] == nil && partial.seconds[3] == nil)
        precondition(partial.plotPosition(at: 0) == nil && partial.changes.isEmpty)
        precondition(edges.changes.isEmpty)
        var edited = set
        edited.correctedCount = 10
        precondition(RepTempo(set: edited, pauses: []) == nil)
        edited = set
        edited.exercise = .russianTwist
        precondition(RepTempo(set: edited, pauses: []) == nil)
        let old = group([nil, nil, nil, nil])
        let fallback = RepTempo(set: old, pauses: [.init(startedAt: origin.addingTimeInterval(4),
                                                       endedAt: origin.addingTimeInterval(5))])!
        precondition(fallback.measure == .interval && fallback.seconds == [nil, nil, 3, 3])
        let source = WorkoutSync.Record(id: UUID(), date: origin, exercise: "squat", totalReps: 5,
                                        maxWeight: 10, duration: 25)
        var timeline = try! WorkoutTimeline(source: source, origin: origin,
            acceleration: (0...125).map { .init(t: Double($0)/5, x: 0, y: 0, z: 0) },
            motion: [], detectedEvents: [1, 3, 5, 21, 22], feedbackEvents: nil, algorithmVersion: nil)
        let intervals = RepTempo(timeline: timeline)!
        precondition(intervals.seconds == [nil, 2, 2, nil, 1] && intervals.pace(at: 4) == .fast)
        timeline.isPartial = true
        precondition(RepTempo(timeline: timeline) == nil)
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
