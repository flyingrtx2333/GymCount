import Foundation

enum WorkoutSync {
    static let reportFileKind = "gymcount.workouts.file.v2"
    static let maximumReportFileBytes = 4 * 1024 * 1024
    static let batchKind = "gymcount.workouts.v1"
    static let requestKind = "gymcount.workouts.request.v1"
    static let receiptKind = "gymcount.workouts.receipt.v1"
    static let maximumBatchSize = 40
    static let maximumPayloadBytes = 48 * 1024
    static let exerciseCapabilityKey = "supported_exercises"
    static let legacyExercises: Set<String> = ["bench_press", "squat", "deadlift"]

    static func supportedExercises(in request: [String: Any]) -> Set<String> {
        guard let names = request[exerciseCapabilityKey] as? [String], names.count <= 100 else { return legacyExercises }
        return Set(names).intersection(ExerciseType.allCases.map(\.rawValue))
    }

    static func supports(_ workout: WorkoutHistory, exercises: Set<String>) -> Bool {
        exercises.contains(workout.exerciseType.rawValue) &&
            (workout.workoutReport?.sets.allSatisfy { exercises.contains($0.exercise.rawValue) } ?? true)
    }

    struct Record: Codable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let exercise: String
        let totalReps: Int
        let maxWeight: Double
        let duration: TimeInterval
        var activeDuration: TimeInterval? = nil
        var totalWeight: Double? = nil
        var workoutReport: WorkoutReport? = nil

        var valid: Bool {
            ExerciseType(rawValue: exercise) != nil &&
            date.timeIntervalSinceReferenceDate.isFinite && duration.isFinite && duration >= 0 &&
            maxWeight.isFinite && maxWeight >= 0 && (0...1_000_000).contains(totalReps) &&
            (activeDuration.map { $0.isFinite && $0 >= 0 && $0 <= duration } ?? true) &&
            (totalWeight.map { $0.isFinite && $0 >= 0 } ?? true) && validReport
        }

        private var validReport: Bool {
            guard let report = workoutReport else { return true }
            guard (try? report.validate()) != nil else { return false }
            return report.startedAt == date && report.duration == duration && report.totalReps == totalReps &&
                report.maxWeight == maxWeight && (report.sets.first?.exercise.rawValue ?? exercise) == exercise &&
                (activeDuration == nil || activeDuration == report.activeDuration) &&
                (totalWeight == nil || totalWeight == report.totalWeight)
        }

        func sameSource(as other: Record) -> Bool {
            id == other.id && date == other.date && exercise == other.exercise &&
            totalReps == other.totalReps && maxWeight == other.maxWeight && duration == other.duration
        }
    }

    static func decode(_ message: [String: Any]) throws -> [Record] {
        let kind = message["kind"] as? String
        guard kind == batchKind || kind == reportFileKind,
              let data = message["payload"] as? Data, data.count <= (kind == reportFileKind ? maximumReportFileBytes : maximumPayloadBytes) else {
            throw Failure.invalidPayload
        }
        let records = try JSONDecoder().decode([Record].self, from: data)
        guard !records.isEmpty, records.count <= maximumBatchSize,
              records.allSatisfy(\.valid), Set(records.map(\.id)).count == records.count else {
            throw Failure.invalidPayload
        }
        return records
    }

    static func message(_ records: [Record], asFile: Bool = false) throws -> [String: Any] {
        let data = try JSONEncoder().encode(records)
        let message: [String: Any] = ["kind": asFile ? reportFileKind : batchKind, "payload": data,
                                      "ids": records.map { $0.id.uuidString }]
        _ = try decode(message)
        return message
    }

    static func ids(_ message: [String: Any]) -> Set<UUID> {
        Set((message["ids"] as? [String] ?? []).compactMap(UUID.init(uuidString:)))
    }

    enum Failure: Error { case invalidPayload, conflictingRecord }
}

// A separate atomic journal is saved before acknowledging the Watch. If the
// process exits before UserDefaults is flushed, the next launch restores these
// records. Phone deletions are durable tombstones, so retries cannot resurrect them.
final class WatchWorkoutArchive {
    private struct State: Codable {
        var records: [WorkoutSync.Record] = []
        var deletedIDs: Set<UUID> = []
    }
    private let url: URL
    private var state: State
    var records: [WorkoutSync.Record] { state.records.filter { !state.deletedIDs.contains($0.id) } }
    var deletedIDs: Set<UUID> { state.deletedIDs }

    init(url: URL) throws {
        self.url = url
        if FileManager.default.fileExists(atPath: url.path) {
            state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
            guard state.records.allSatisfy(\.valid), Set(state.records.map(\.id)).count == state.records.count else {
                throw WorkoutSync.Failure.invalidPayload
            }
        } else { state = State() }
    }

    func accept(_ records: [WorkoutSync.Record]) throws {
        guard records.allSatisfy(\.valid) else { throw WorkoutSync.Failure.invalidPayload }
        var next = state
        for record in records {
            if next.deletedIDs.contains(record.id) { continue }
            if let index = next.records.firstIndex(where: { $0.id == record.id }) {
                let existing = next.records[index]
                guard existing.sameSource(as: record),
                      existing.activeDuration == nil || record.activeDuration == nil ||
                      existing.activeDuration == record.activeDuration,
                      existing.totalWeight == nil || record.totalWeight == nil ||
                      existing.totalWeight == record.totalWeight,
                      existing.workoutReport == nil || record.workoutReport == nil || existing.workoutReport == record.workoutReport else { throw WorkoutSync.Failure.conflictingRecord }
                var merged = existing
                if merged.activeDuration == nil { merged.activeDuration = record.activeDuration }
                if merged.totalWeight == nil { merged.totalWeight = record.totalWeight }
                if merged.workoutReport == nil { merged.workoutReport = record.workoutReport }
                next.records[index] = merged
            } else { next.records.append(record) }
        }
        try persist(next)
    }

    func remove(_ ids: Set<UUID>) throws {
        var next = state
        next.deletedIDs.formUnion(ids)
        next.records.removeAll { ids.contains($0.id) }
        try persist(next)
    }

    private func persist(_ next: State) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(next)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        state = next
    }
}

// One ordered file lane per process. Heavy JSON and atomic writes never need
// the UI executor; app receipts are sent only after this lane completes.
final class WorkoutFileIO: @unchecked Sendable {
    static let shared = WorkoutFileIO(label: "PowerReps.files", qos: .utility)
    #if os(watchOS)
    static let workoutSave = WorkoutFileIO(label: "PowerReps.save", qos: .userInitiated)
    #endif
    private let queue: DispatchQueue

    private init(label: String, qos: DispatchQoS) {
        queue = DispatchQueue(label: label, qos: qos)
    }
    func perform<T>(diagnosticPhase: String = #function, _ operation: @escaping () throws -> T) async throws -> T {
        #if os(watchOS)
        let span = WorkoutSaveDiagnostics.shared.begin("file." + diagnosticPhase)
        #endif
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                #if os(watchOS)
                span.running()
                #endif
                do {
                    let value = try operation()
                    #if os(watchOS)
                    span.end()
                    #endif
                    continuation.resume(returning: value)
                } catch {
                    #if os(watchOS)
                    span.end(outcome: "error", error: error)
                    #endif
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
