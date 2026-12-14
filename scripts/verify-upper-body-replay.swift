import Foundation

// Real, read-only recordings exercise timing/coordinate invariants. Recordings
// of other lifts are not relabeled or used as accuracy evidence for new lifts.
@main
enum VerifyUpperBodyReplay {
    struct Record: Decodable { let id: Int; let recording: Recording }
    struct Recording: Decodable { let exercise: String; let motion_samples: [BenchMotionSample]? }

    // Constructed signals check event delivery and exercise routing only.
    static func checkDumbbellRoutes() throws {
        let zero = BenchVector(x: 0, y: 0, z: 0)
        let legacy = try JSONDecoder().decode(ExerciseType.self, from: Data("\"overhead_press\"".utf8))
        precondition(legacy == .overheadPress && legacy.equipment == .barbell)
        precondition(!ExerciseType.trainingOptions.contains(legacy))
        precondition(legacy.preferredForNewWorkout == .dumbbellShoulderPress)
        precondition(ExerciseType.trainingOptions.contains(.lateralRaise) && ExerciseType.lateralRaise.hasCalibratedCounting)

        precondition(ExerciseType.trainingOptions.contains(.frontRaise) && ExerciseType.frontRaise.hasCalibratedCounting)
        precondition(ExerciseType.frontRaise.completionFeedbackVersion == ExerciseType.frontRaise.countingAlgorithmVersion)

        for (exercise, amplitude) in [(ExerciseType.lateralRaise, 0.79), (.frontRaise, 0.79), (.hammerCurl, 1.1)] {
            let detector = UpperBodyDetector(exercise: exercise)!
            let period = 1.4, activeStart = 2.0, activeEnd = 10.4
            for index in 0...500 {
                let time = Double(index) / 40
                let angle: Double
                if time < activeStart {
                    angle = -amplitude - 1.05 + 1.05 * min(1, max(0, time - 0.5))
                } else if time <= activeEnd {
                    angle = -amplitude * cos(2 * .pi * (time - activeStart) / period)
                } else {
                    angle = -amplitude - 1.05 * min(1, max(0, time - activeEnd - 0.5))
                }
                let gravity = BenchVector(x: sin(angle), y: 0, z: cos(angle))
                _ = detector.append(BenchMotionSample(t: time, gravity: gravity, user_acceleration: zero, rotation_rate: zero))
            }
            precondition(detector.repCount == 6, "\(exercise.rawValue): \(detector.repCount)")
            precondition(detector.cycles.enumerated().allSatisfy { index, cycle in
                abs(cycle.end - (activeStart + (Double(index) + 0.5) * period)) < 0.30
            })
            detector.markInterrupted()
            precondition(detector.interrupted && detector.repCount == 6)
            detector.resetCount()
            precondition(!detector.interrupted && detector.repCount == 0)
        }

        let press = UpperBodyDetector(exercise: .dumbbellShoulderPress)!
        let gravity = BenchVector(x: 0, y: 0, z: -1)
        let angularSpeed = 2 * Double.pi / 2.4
        for index in 0...360 {
            let time = Double(index) / 40
            let movingTime = time - 1
            let acceleration = movingTime >= 0 && movingTime < 7.2
                ? 0.26 * angularSpeed * angularSpeed * cos(angularSpeed * movingTime) / 9.80665
                : 0
            let motion = BenchVector(x: 0, y: 0, z: acceleration)
            _ = press.append(BenchMotionSample(t: time, gravity: gravity, user_acceleration: motion, rotation_rate: zero))
        }
        precondition(press.repCount == 3, "dumbbell_shoulder_press: \(press.repCount)")
        precondition(press.cycles.last.map { $0.end < 8.2 } ?? false)

        // A small positive rebound follows the first deceleration at the top.
        // It should neither delay a full press nor turn a weak pulse into one.
        for effort in [2.4, 0.9] {
            press.resetCount()
            var previous = 0.0
            for index in 0...160 {
                let filtered: Double
                switch index {
                case 40..<54: filtered = effort
                case 54: filtered = 0.05
                case 55..<70: filtered = 0.57
                default: filtered = 0
                }
                let upward = previous + (filtered - previous) * 0.09 * 40
                previous = filtered
                let angle = 0.14 * min(1, max(0, Double(index - 45) / 8))
                let gravity = BenchVector(x: sin(angle), y: 0, z: -cos(angle))
                let linear = gravity.value * (-upward / 9.80665)
                _ = press.append(BenchMotionSample(t: Double(index) / 40, gravity: gravity,
                    user_acceleration: BenchVector(x: linear.x, y: linear.y, z: linear.z), rotation_rate: zero))
            }
            if effort > 1 {
                precondition(press.repCount == 1 && press.cycles[0].end < 1.55)
            } else {
                precondition(press.cycles.isEmpty)
            }
        }
    }

    static func checkCrunchRoute(partialHoldFrames: Int, expectedCount: Int) {
        let detector = UpperBodyDetector(exercise: .crunch)!
        precondition(ExerciseType.crunch.uploadFeedbackVersion == ExerciseType.crunch.countingAlgorithmVersion)
        precondition(UpperBodyDetector(exercise: .russianTwist) == nil)
        var t = 0.0
        var pose = 0.0
        func move(to target: Double, frames: Int) {
            let step = (target - pose) / Double(frames)
            for _ in 0..<frames {
                pose += step
                t += 0.025
                _ = detector.append(.init(t: t, gravity: .init(x: sin(pose), y: 0, z: cos(pose)),
                    user_acceleration: .init(x: 0, y: 0, z: 0),
                    rotation_rate: .init(x: 0, y: step * 40, z: 0)))
            }
        }
        for angle in [0.5, 1.2, 1.2] {
            move(to: 0, frames: 36)
            move(to: 0, frames: 32)
            move(to: angle, frames: 36)
            move(to: angle, frames: angle == 0.5 ? partialHoldFrames : 80)
        }
        precondition(detector.repCount == expectedCount && !detector.interrupted)
        t += 0.2
        move(to: 1.2, frames: 1)
        precondition(detector.interrupted && detector.repCount == expectedCount)
    }

    static func main() throws {
        try checkDumbbellRoutes()
        checkCrunchRoute(partialHoldFrames: 10, expectedCount: 2)
        // Characterize v1 only. A 2 s partial hold can shift the resting baseline
        // and miss the next lift. Revisit with labeled samples before tuning.
        checkCrunchRoute(partialHoldFrames: 80, expectedCount: 1)
        if CommandLine.arguments[1] == "--self-check" {
            print("Dumbbell routes: 3 presses, 6 lateral raises, 6 front raises, 6 hammer curls; core: short and prolonged partial holds (v1 baseline)")
            return
        }
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let bytes = try Data(contentsOf: source)
        let records = try JSONDecoder().decode([Record].self, from: bytes)
        var output: [[String: Any]] = []
        for exercise in ExerciseType.allCases.filter(\.usesUpperBodyDetector) {
            for record in records {
                let samples = record.recording.motion_samples ?? []
                guard !samples.isEmpty else { continue }
                let detector = UpperBodyDetector(exercise: exercise)!
                let reversed = UpperBodyDetector(exercise: exercise)!
                var actual: [UpperBodyCycle] = [], rotated: [UpperBodyCycle] = []
                for sample in samples {
                    if let cycle = detector.append(sample) {
                        precondition(cycle.start < cycle.end && cycle.end == sample.t)
                        precondition(actual.last.map { $0.end < cycle.start } ?? true)
                        actual.append(cycle)
                    }
                    func reverse(_ v: BenchVector) -> BenchVector { .init(x: -v.x, y: -v.y, z: v.z) }
                    let transformed = BenchMotionSample(t: sample.t, gravity: reverse(sample.gravity),
                        user_acceleration: reverse(sample.user_acceleration), rotation_rate: reverse(sample.rotation_rate))
                    if let cycle = reversed.append(transformed) { rotated.append(cycle) }
                }
                precondition(actual == rotated, "Crown coordinate reversal changed completion times")
                precondition(detector.repCount == actual.count)
                detector.resetCount()
                precondition(detector.cycles.isEmpty && !detector.interrupted)
                output.append(["sourceRecord": record.id, "sourceExercise": record.recording.exercise,
                    "selectedDetector": exercise.rawValue, "sourceFrames": samples.count,
                    "completionTimesCoordinateInvariant": true, "orderedSensorTimeWindows": true,
                    "resetClearedState": true, "matchingExerciseAccuracyEvaluated": record.recording.exercise == exercise.rawValue])
            }
        }
        let after = try Data(contentsOf: source)
        precondition(after == bytes, "Private source changed")
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]))
    }
}
