import Foundation

// Run the shipping detector on real private recordings, including their actual
// delivery times. No generated motion or simulated haptic hardware is used.
@main
enum BenchCompletionReplay {
    struct Record: Decodable { let id: Int; let recording: Recording }
    struct Baseline: Decodable { let id: Int; let feedback_events: [Double]; let stream_events: [Double] }
    struct Recording: Decodable { let exercise: String; let motion_samples: [Frame]? }
    struct Frame: Decodable {
        let t: Double
        let received_t: Double?
        let gravity: BenchVector
        let user_acceleration: BenchVector
        let rotation_rate: BenchVector
        var motion: BenchMotionSample { .init(t: t, gravity: gravity, user_acceleration: user_acceleration, rotation_rate: rotation_rate) }
        var receivedAt: Double { received_t ?? t }
    }

    static func main() throws {
        let records = try JSONDecoder().decode([Record].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let baseline = try JSONDecoder().decode([Baseline].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        var summary: [[String: Any]] = []
        for record in records where record.recording.exercise == "bench_press" {
            let frames = record.recording.motion_samples ?? []
            guard let last = frames.last else { continue }
            let expected = baseline.first { $0.id == record.id }!
            let detector = BenchPressDetector()
            var completions: [BenchCycle] = []
            detector.onCompletion = { completions.append($0) }
            var freshEvents: [Double] = []
            for (index, frame) in frames.enumerated() {
                let prior = completions.count
                detector.process(frame.motion)
                guard completions.count != prior else { continue }
                if (0...0.25).contains(frame.receivedAt - frame.t) { freshEvents.append(frame.t) }
                let stop = detector.finish(receivedAt: frame.receivedAt)
                let review = BenchPressAnalysis.analyze(frames.prefix(index + 1).map(\.motion))
                precondition(stop.cycles == completions && review.cycles == completions,
                             "Stopping at a completed rep changed the record")
            }
            let live = completions
            let final = detector.finish(receivedAt: last.receivedAt)
            _ = detector.finish(receivedAt: last.receivedAt)
            precondition(completions == live && final.cycles == live, "Finish changed completed reps")
            precondition(freshEvents == expected.feedback_events, "Feedback timing changed")
            precondition(live.map(\.end) == expected.stream_events, "Live and replay events differ")
            detector.resetCount()
            precondition(detector.finish(receivedAt: last.receivedAt).cycles.isEmpty, "Reset retained old cycles")
            precondition(completions == live, "Reset emitted completion feedback")
            summary.append(["id": record.id, "liveCompletionCount": live.count,
                            "finalCount": final.cycles.count, "status": final.status,
                            "verifiedStops": live.count, "version": BenchAnalysis.version])
        }
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys]))
    }
}
