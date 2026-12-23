import Foundation

// Compile with the shipping BenchPressAnalysis.swift. Supply a private export
// of real records; no captured sensor data is committed to the repository.
@main
enum BenchReplay {
    struct Record: Decodable {
        let id: Int
        let recording: Recording
    }
    struct Recording: Decodable {
        let exercise: String
        let motion_samples: [ReplaySample]?
    }
    struct ReplaySample: Decodable {
        let t: Double
        let received_t: Double?
        let gravity: BenchVector
        let user_acceleration: BenchVector
        let rotation_rate: BenchVector
        var motion: BenchMotionSample {
            BenchMotionSample(t: t, gravity: gravity, user_acceleration: user_acceleration, rotation_rate: rotation_rate)
        }
        var isFresh: Bool { (0...0.25).contains((received_t ?? t) - t) }
    }
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let records = try JSONDecoder().decode([Record].self, from: data)
        var output: [[String: Any]] = []
        for record in records where record.recording.exercise == "bench_press" {
            let frames = record.recording.motion_samples ?? []
            let samples = frames.map(\.motion)
            let started = Date()
            let batch = BenchPressAnalysis.analyze(samples)
            let stream = BenchPressStream()
            var feedbackCycles: [BenchCycle] = []
            var history: [[String: Any]] = []
            for (index, sample) in samples.enumerated() {
                guard let cycle = stream.append(sample) else { continue }
                precondition(cycle.start < cycle.turn && cycle.turn < cycle.end && cycle.end == sample.t)
                if frames[index].isFresh { feedbackCycles.append(cycle) }
                history.append(["sensor_t": sample.t, "count": stream.cycles.count])
            }
            let final = stream.snapshot()
            precondition(batch.cycles == final.cycles && batch.status == final.status)
            let feedbackEvents = feedbackCycles.map(\.end)
            // Crown reversal rotates sensor X/Y together; a real trace must keep
            // its feedback timeline. This checks coordinates, not wearable accuracy.
            let reversed = BenchPressStream()
            var reversedEvents: [Double] = []
            for (index, sample) in samples.enumerated() {
                func reverse(_ v: BenchVector) -> BenchVector { BenchVector(x: -v.x, y: -v.y, z: v.z) }
                let rotated = BenchMotionSample(t: sample.t, gravity: reverse(sample.gravity),
                    user_acceleration: reverse(sample.user_acceleration), rotation_rate: reverse(sample.rotation_rate))
                if let cycle = reversed.append(rotated), frames[index].isFresh { reversedEvents.append(cycle.end) }
            }
            precondition(reversedEvents == feedbackEvents, "Feedback changed with crown coordinates")
            precondition(reversed.cycles == final.cycles, "Count changed with crown coordinates")
            stream.reset()
            precondition(stream.snapshot().cycles.isEmpty && !stream.interrupted, "Reset retained a previous set")
            output.append(["id": record.id, "status": batch.status,
                           "stream_status": final.status,
                           "events": batch.cycles.map(\.end), "turns": batch.cycles.map(\.turn),
                           "stream_events": final.cycles.map(\.end), "history": history,
                           "feedback_events": feedbackEvents, "feedback_version": BenchAnalysis.version,
                           "feedback_cycles": feedbackCycles.map { ["start": $0.start, "turn": $0.turn, "end": $0.end] },
                           "interrupted": reversed.interrupted, "seconds": Date().timeIntervalSince(started)])
        }
        let encoded = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(encoded)
    }
}
