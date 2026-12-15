import Foundation

// Synthetic codec fixtures only. No simulator, real records, cloud or HealthKit.
@main enum VerifyStorage {
    static func check(_ result: Bool, _ line: Int = #line) { precondition(result, "storage test \(line)") }
    static func rejected(_ run: () throws -> Void) {
        do { try run(); preconditionFailure("unexpected success") } catch {}
    }

    static func cleanup(_ root: URL) throws {
        let id = UUID(), folder = root.appendingPathComponent(id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var item = VideoCaptureManifest(id: id, exercise: "squat", createdAt: Date())
        item.sensorComplete = true; item.videoComplete = true; item.actualCount = 8
        item.cloudRecordID = 1
        let bytes = Data("{\"session_id\":\"\(id)\",\"actual_count\":8}".utf8)
        let video = folder.appendingPathComponent("video.mov")
        try bytes.write(to: video)
        let motion = folder.appendingPathComponent("motion.json")
        try bytes.write(to: motion)
        let uploaded = folder.appendingPathComponent("uploaded-motion.json")
        try bytes.write(to: uploaded)
        func scan() throws -> [UploadedCaptureCleanup] {
            try JSONEncoder().encode(item).write(to: folder.appendingPathComponent("manifest.json"), options: .atomic)
            return try UploadedCaptureCleanup.eligible(in: root, ids: [id])
        }
        check(try scan().isEmpty)
        item.cloudVideoUploadedAt = Date().addingTimeInterval(0.1)
        let safe = try scan()
        check(safe.count == 1)
        try Data(repeating: 32, count: bytes.count).write(to: motion, options: .atomic)
        rejected { try safe[0].clean(in: root) }
        check(try scan().isEmpty)
        check(try Data(contentsOf: video) == bytes)
        try bytes.write(to: motion)
        item.cloudVideoUploadedAt = Date().addingTimeInterval(0.2)
        let ready = try scan()
        check(ready.count == 1)
        try ready[0].clean(in: root)
        check(!FileManager.default.fileExists(atPath: video.path))
        check(!FileManager.default.fileExists(atPath: motion.path))
        check(!FileManager.default.fileExists(atPath: uploaded.path))
        check(try JSONDecoder().decode(VideoCaptureManifest.self, from: Data(contentsOf: folder.appendingPathComponent("receipt.json"))).id == id)
    }

    @MainActor static func main() async throws {
        let fm = FileManager.default, suite = UUID().uuidString
        let root = fm.temporaryDirectory.appendingPathComponent(suite)
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? fm.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        try cleanup(root.appendingPathComponent("captures"))
        func make(_ name: String) -> PhoneWorkoutStore {
            let dir = root.appendingPathComponent(name)
            return PhoneWorkoutStore(defaults: defaults, reminderID: suite, watchArchiveURL: dir.appendingPathComponent("history.json"),
                                     snapshotURL: dir.appendingPathComponent("records-v3.json"))
        }
        let store = make("source")
        let large = ProcessInfo.processInfo.environment["GYMCOUNT_LARGE_BACKUP"] == "1"
        let count = large ? 80 : 2
        let v = WorkoutTimeline.Vector(x: 0.123456789, y: -0.987654321, z: 0.1288993387)
        let samples = (0..<(large ? 16_000 : 100)).map {
            WorkoutTimeline.MotionSample(t: Double($0) / 50, gravity: v, userAcceleration: v, rotationRate: v, attitude: v, magneticField: v)
        }
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        var traces = [WorkoutTimeline]()
        for i in 0..<count {
            let start = time.addingTimeInterval(Double(i * 400))
            let source = WorkoutSync.Record(id: UUID(), date: start, exercise: "squat", totalReps: 1, maxWeight: 50, duration: 320)
            let trace = try WorkoutTimeline(source: source, origin: start, acceleration: [], motion: samples, detectedEvents: [1],
                                            feedbackEvents: nil, algorithmVersion: nil)
            traces.append(trace)
        }
        let segment = traces.removeLast()
        let report = WorkoutReport(startedAt: segment.source.date, endedAt: segment.source.date.addingTimeInterval(320),
                                   sets: [.init(id: UUID(), exercise: .squat, repetitions: [.init(id: UUID(), completedAt: segment.source.date.addingTimeInterval(1), weight: 50)])])
        let parent = WorkoutSync.Record(id: UUID(), date: report.startedAt, exercise: "squat", totalReps: 1, maxWeight: 50, duration: 320, workoutReport: report)
        try store.acceptWatchHistory(traces.map(\.source) + [parent])
        let raw = try JSONEncoder().encode(traces[0])
        let file = store.timelineArchive.fileURL(traces[0].id)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try raw.write(to: file)
        check(try store.timeline(for: traces[0].id) == traces[0])
        check(try TrainingStorage.compress(file) > 0)
        let packed = try Data(contentsOf: file)
        check(try SensorStorage.unpack(packed) == raw)
        check(try TrainingStorage.compress(file) == 0)
        var bad = packed; bad[16] ^= 1
        rejected { _ = try SensorStorage.unpack(bad) }
        for t in traces.dropFirst() { try store.timelineArchive.retain(t) }
        try store.reportSensorArchive.retain(segment, for: parent)
        let plan = Data("plan".utf8)
        let output = try await store.exportBackup(trainingPlan: plan)
        let data = try Data(contentsOf: output)
        let target = make("target")
        let preview = try await target.readBackup(output)
        try fm.removeItem(at: output)
        check(preview.backup.trainingPlan == plan)
        check((preview.packed != nil) == large)
        if !large {
            let url = root.appendingPathComponent("packed.json")
            let header = try JSONEncoder().encode(RecordBackup(snapshot: store.state))
            try PackedRecordBackup.write(header: header, to: url) { emit in
                try emit(.timeline(traces[0]))
                try emit(.sensor(.init(workoutID: parent.id, timeline: segment)))
            }
            var encoded = try Data(contentsOf: url)
            let alternate = make("packed")
            try alternate.restore(alternate.previewRestore(encoded))
            check(try alternate.timeline(for: traces[0].id) == traces[0])
            encoded[encoded.count - 10] ^= 1
            rejected { _ = try target.previewRestore(encoded) }
            rejected { _ = try target.previewRestore(encoded.dropLast()) }
        } else { check(raw.count * count > 256 * 1024 * 1024) }
        try await target.mergeBackup(preview)
        check(target.history.count == count)
        for trace in traces { check(try target.timeline(for: trace.id) == trace) }
        check(try await target.loadReportSensor(parent.id, segmentID: segment.id) == segment)
        print("PASS storage, \(count) traces, equivalent raw \(raw.count * count), export \(data.count), segment \(raw.count) -> \(packed.count)")
    }
}
