import Foundation

@MainActor
extension PhoneWorkoutStore {
    func backupData() throws -> Data {
        guard readable else { throw RecordFileError.unavailable }
        return try RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL).backupData()
    }
    @discardableResult
    nonisolated static func validateBackup(_ backup: RecordBackup) throws -> Int {
        guard backup.format == "com.flyingrtx.powerreps.records", (1...4).contains(backup.version) else { throw RecordFileError.unsupported }
        guard backup.version >= 3 || backup.snapshot.version <= 3 else { throw RecordFileError.invalid }
        try validate(backup.snapshot)
        let timelines = backup.timelines ?? []
        guard (backup.version >= 2 || timelines.isEmpty), timelines.count <= backup.snapshot.history.count,
              Set(timelines.map(\.id)).count == timelines.count else { throw RecordFileError.invalid }
        let records = Dictionary(uniqueKeysWithValues: backup.snapshot.history.map { ($0.id, $0) })
        let reportSensors = backup.reportSensors ?? []
        guard backup.version >= 4 || reportSensors.isEmpty else { throw RecordFileError.invalid }
        var sensorIDs = Set<UUID>()
        var sensorCounts: [UUID: Int] = [:]
        var header = backup; header.timelines = nil; header.reportSensors = nil
        var bytes = try JSONEncoder().encode(header).count
        if backup.timelines != nil { bytes += ",\"timelines\":[]".utf8.count + max(0, timelines.count - 1) }
        for timeline in timelines {
            try timeline.validate()
            let size = try JSONEncoder().encode(timeline).count
            guard let record = records[timeline.id], size <= maximumTimelineBytes else { throw RecordFileError.invalid }
            bytes += size
            guard bytes <= maximumBackupBytes else { throw RecordFileError.tooLarge }
            try validate(timeline, for: record)
        }
        if backup.reportSensors != nil { bytes += ",\"reportSensors\":[]".utf8.count + max(0, reportSensors.count - 1) }
        for sensor in reportSensors {
            guard sensorIDs.insert(sensor.timeline.id).inserted,
                  let record = records[sensor.workoutID] else { throw RecordFileError.invalid }
            sensorCounts[sensor.workoutID, default: 0] += 1
            guard sensorCounts[sensor.workoutID, default: 0] <= WorkoutReportSensors.maximumSegments else { throw RecordFileError.invalid }
            let source = try reportSource(record)
            try WorkoutReportSensorArchive.validate(sensor.timeline, for: source)
            guard try JSONEncoder().encode(sensor.timeline).count <= maximumTimelineBytes else { throw RecordFileError.invalid }
            bytes += try JSONEncoder().encode(sensor).count
            guard bytes <= maximumBackupBytes else { throw RecordFileError.tooLarge }
        }
        guard bytes <= maximumBackupBytes else { throw RecordFileError.tooLarge }
        return bytes
    }
    func previewRestore(_ data: Data) throws -> RecordRestorePreview {
        let (backup, packed) = try PackedRecordBackup.read(data)
        return preview(backup, packed: packed)
    }
    func restore(_ preview: RecordRestorePreview, includeDeleted: Bool = false) throws {
        guard !storageBusy else { throw RecordFileError.unavailable }
        let next = try RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL).restore(preview, readable: readable, includeDeleted: includeDeleted)
        readable = true; publish(next); invalidateTimelines()
    }

    func confirmReceivedSync() async -> Bool {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { return false }
        var next = state; next.lastSyncAt = Date()
        let url = snapshotURL
        do {
            try await WorkoutFileIO.shared.perform { try Self.validate(next); try Self.write(next, to: url) }
            publish(next); return true
        } catch { reportStorageFailure(); return false }
    }

    func exportBeforeRestore() async throws -> URL {
        let directory = snapshotURL.deletingLastPathComponent()
        return try await WorkoutFileIO.shared.perform {
            let full = directory.appendingPathComponent("before-restore-training-records.json")
            let result = FileManager.default.temporaryDirectory.appendingPathComponent("PowerReps-BeforeRestore-" + UUID().uuidString + ".json")
            if FileManager.default.fileExists(atPath: full.path) {
                _ = try Self.decodeBackup(at: full)
                try FileManager.default.copyItem(at: full, to: result)
            } else {
                let state = try JSONDecoder().decode(RecordSnapshot.self, from: Data(contentsOf: directory.appendingPathComponent("before-restore.json")))
                try Self.validate(state)
                try JSONEncoder().encode(RecordBackup(snapshot: state)).write(to: result, options: .atomic)
            }
            return result
        }
    }

    func loadTimeline(_ id: UUID) async throws -> WorkoutTimeline? {
        let archive = timelineArchive
        let result = try await WorkoutFileIO.shared.perform { try archive.load(id) }
        guard !state.deletedIDs.contains(id), let record = history.first(where: { $0.id == id }), let result else { return nil }
        try Self.validate(result, for: record)
        return result
    }

    func loadReportSensorIndex(_ id: UUID) async throws -> [WorkoutReportSensorSummary] {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        guard !state.deletedIDs.contains(id), let record = history.first(where: { $0.id == id }) else { return [] }
        let source = try Self.reportSource(record), archive = reportSensorArchive
        return try await WorkoutFileIO.shared.perform { try archive.index(for: source) }
    }

    func loadReportSensor(_ id: UUID, segmentID: UUID) async throws -> WorkoutTimeline? {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        guard !state.deletedIDs.contains(id), let record = history.first(where: { $0.id == id }) else { return nil }
        let source = try Self.reportSource(record), archive = reportSensorArchive
        return try await WorkoutFileIO.shared.perform {
            guard let timeline = try archive.load(workoutID: id, segmentID: segmentID) else { return nil }
            try WorkoutReportSensorArchive.validate(timeline, for: source)
            return timeline
        }
    }

    func receiveWatchReportSensorFile(_ url: URL, workoutID: UUID, segmentID: UUID) async throws {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        // A durable deletion wins over late files. Otherwise keep the transport
        // inbox retryable until its immutable parent report has arrived.
        if state.deletedIDs.contains(workoutID) { return }
        guard let record = history.first(where: { $0.id == workoutID }) else { throw RecordFileError.unavailable }
        let source = try Self.reportSource(record), archive = reportSensorArchive
        try await WorkoutFileIO.shared.perform {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size <= Self.maximumTimelineBytes else { throw RecordFileError.invalid }
            let data = try Data(contentsOf: url)
            guard data.count <= Self.maximumTimelineBytes else { throw RecordFileError.invalid }
            let timeline = try JSONDecoder().decode(WorkoutTimeline.self, from: data)
            guard timeline.id == segmentID else { throw WorkoutSync.Failure.invalidPayload }
            try archive.retain(timeline, for: source)
        }
        invalidateTimelines()
    }

    func receiveWatchHistory(_ records: [WorkoutSync.Record]) async throws {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL)
        let next = try await WorkoutFileIO.shared.perform {
            let next = try files.acceptHistory(records)
            var isDirectory: ObjCBool = false
            let persisted = FileManager.default.fileExists(atPath: files.snapshotURL.path, isDirectory: &isDirectory)
            if next != files.snapshot || !persisted || isDirectory.boolValue {
                try Self.validate(next); try Self.write(next, to: files.snapshotURL)
            }
            return next
        }
        publish(next)
    }

    func receiveWatchTimeline(_ data: Data, id: UUID) async throws {
        try await receiveTimeline(loading: { data }, id: id)
    }
    func receiveWatchTimelineFile(_ url: URL, id: UUID) async throws {
        try await receiveTimeline(loading: { try Data(contentsOf: url) }, id: id)
    }
    private func receiveTimeline(loading: @escaping () throws -> Data, id: UUID) async throws {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL)
        let next = try await WorkoutFileIO.shared.perform { try files.acceptTimeline(try loading(), id: id) }
        publish(next); invalidateTimelines()
    }

    func exportBackup(trainingPlan: Data? = nil, companionMemory: Data? = nil) async throws -> URL {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { throw RecordFileError.unavailable }
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL)
        return try await WorkoutFileIO.shared.perform {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("PowerReps-Backup-" + UUID().uuidString + ".json")
            do { try files.writeBackup(to: url, trainingPlan: trainingPlan, companionMemory: companionMemory); return url }
            catch { try? FileManager.default.removeItem(at: url); throw error }
        }
    }

    func readBackup(_ url: URL) async throws -> RecordRestorePreview {
        let (backup, packed) = try await WorkoutFileIO.shared.perform { try Self.decodeBackup(at: url) }
        return preview(backup, packed: packed)
    }
    nonisolated private static func decodeBackup(at url: URL) throws -> (RecordBackup, PackedRecordBackup?) {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw RecordFileError.invalid }
        guard let size = values.fileSize, size <= PackedRecordBackup.maxFile else { throw RecordFileError.tooLarge }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: url, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        return try PackedRecordBackup.read(Data(contentsOf: copy, options: .alwaysMapped))
    }
    private func preview(_ backup: RecordBackup, packed: PackedRecordBackup?) -> RecordRestorePreview {
        let existing = Set(history.map(\.id))
        let missing = Set(backup.snapshot.history.map(\.id)).subtracting(existing)
        let recoverable = missing.intersection(state.deletedIDs)
        let added = missing.count - recoverable.count
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL)
        func draftCount(restoring ids: Set<UUID>) -> Int {
            files.mergedDrafts(backup.snapshot.editorDrafts, restoring: ids).count - state.editorDrafts.count
        }
        let drafts = draftCount(restoring: [])
        return RecordRestorePreview(backup: backup, packed: packed, added: added, skipped: backup.snapshot.history.count - added,
                                    drafts: drafts, recoverable: recoverable.count,
                                    draftsIncludingDeleted: recoverable.isEmpty ? drafts : draftCount(restoring: recoverable))
    }

    func mergeBackup(_ preview: RecordRestorePreview, includeDeleted: Bool = false, previousPlan: Data? = nil, previousCompanion: Data? = nil) async throws {
        await beginFileOperation(); defer { endFileOperation() }
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL), canRead = readable
        let next = try await WorkoutFileIO.shared.perform { try files.restore(preview, readable: canRead, includeDeleted: includeDeleted, previousPlan: previousPlan, previousCompanion: previousCompanion) }
        readable = true; publish(next); invalidateTimelines()
    }

    func enrichRetainedDurations() async {
        await beginFileOperation(); defer { endFileOperation() }
        guard readable else { return }
        let files = RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL)
        do {
            let next = try await WorkoutFileIO.shared.perform { try files.enrichRetainedDurations() }
            if next.history != state.history { publish(next) }
        } catch { /* A failed enrichment never overwrites a readable record. */ }
    }

    func csv(records: [PhoneTrainingSession], sets: Bool, filter: RecordFilter = .init()) -> String {
        func escaped(_ value: String) -> String {
            let safe = ["=", "+", "-", "@", "\t", "\r"].contains(where: value.hasPrefix) ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let number: (Double) -> String = { String($0) }
        var rows = [sets ? ["record_id", "date", "exercise", "set", "reps", "weight_kg", "note"] : ["record_id", "date", "exercise", "reps", "max_weight_kg", "duration_seconds", "note"]]
        for item in records {
            let exercises = item.exercises.filter(filter.matchesExercise)
            if filter.hasExerciseSelection && (exercises.isEmpty || !item.canAttributeTotalsToExercises) { continue }
            let prefix = [item.id.uuidString, item.startTime.ISO8601Format()]
            if sets {
                if let report = item.workoutReport, item.reportMatchesCorrection {
                    for (index, set) in report.sets.enumerated() where filter.matchesExercise(set.exercise) {
                        let weights = Set(set.repetitions.map(\.weight))
                        rows.append(prefix + [set.exercise.rawValue, String(index + 1), String(set.totalReps), report.hasKnownWeights && weights.count == 1 ? number(weights.first!) : "", item.note ?? ""])
                    }
                } else {
                    for (index, set) in item.measuredSets.enumerated() where filter.matchesExercise(set.exercise) {
                        rows.append(prefix + [set.exercise.rawValue, String(index + 1), String(set.reps), number(set.weight), item.note ?? ""])
                    }
                }
            } else {
                let reps = filter.reps(item)
                let weight = filter.weight(item)
                rows.append(prefix + [exercises.map(\.rawValue).joined(separator: ";"), String(reps), item.hasKnownWeight ? number(weight) : "", filter.activeDuration(item).map(number) ?? "", item.note ?? ""])
            }
        }
        return "\u{FEFF}" + rows.map { $0.map(escaped).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }
}

struct RecordFileWorkspace {
    let snapshot: RecordSnapshot
    let snapshotURL: URL
    private var state: RecordSnapshot { snapshot }
    private var history: [PhoneTrainingSession] { snapshot.history }
    var timelineArchive: WorkoutTimelineArchive {
        WorkoutTimelineArchive(folder: snapshotURL.deletingLastPathComponent().appendingPathComponent("Timelines"))
    }
    var reportSensorArchive: WorkoutReportSensorArchive {
        WorkoutReportSensorArchive(folder: snapshotURL.deletingLastPathComponent().appendingPathComponent("ReportSensors", isDirectory: true))
    }
    private func timeline(for id: UUID) throws -> WorkoutTimeline? {
        guard !snapshot.deletedIDs.contains(id), let record = history.first(where: { $0.id == id }),
              let result = try timelineArchive.load(id) else { return nil }
        try PhoneWorkoutStore.validate(result, for: record)
        return result
    }
    func backupData() throws -> Data {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeBackup(to: url)
        return try Data(contentsOf: url)
    }
    func writeBackup(to destination: URL, trainingPlan: Data? = nil, companionMemory: Data? = nil) throws {
        let url = destination.deletingLastPathComponent().appendingPathComponent(".backup-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let header = try JSONEncoder().encode(RecordBackup(snapshot: snapshot, trainingPlan: trainingPlan, companionMemory: companionMemory))
        guard header.count <= PhoneWorkoutStore.maximumBackupBytes else { throw RecordFileError.tooLarge }
        do {
            try writeLegacy(header, to: url)
        } catch RecordFileError.tooLarge {
            try PackedRecordBackup.write(header: header, to: url) { append in
                try enumerateTraces(append)
            }
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: url)
        } else { try FileManager.default.moveItem(at: url, to: destination) }
    }
    private func enumerateTraces(_ append: (PackedRecordBackup.Block) throws -> Void) throws {
        for record in history {
            try autoreleasepool {
                if let trace = try timeline(for: record.id) { try append(.timeline(trace)) }
            }
        }
        for record in history where record.sourceWorkoutReport != nil {
            let source = try PhoneWorkoutStore.reportSource(record)
            for segment in try reportSensorArchive.index(for: source) {
                try autoreleasepool {
                    guard let trace = try reportSensorArchive.load(workoutID: record.id, segmentID: segment.id) else {
                        throw RecordFileError.invalid
                    }
                    try WorkoutReportSensorArchive.validate(trace, for: source)
                    try append(.sensor(.init(workoutID: record.id, timeline: trace)))
                }
            }
        }
    }

    private func writeLegacy(_ header: Data, to url: URL) throws {
        guard header.last == 125 else { throw RecordFileError.invalid }
        try header.dropLast().write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        var count = header.count - 1
        func append(_ data: Data) throws {
            count += data.count
            guard count <= 32 * 1024 * 1024 else { throw RecordFileError.tooLarge }
            try handle.write(contentsOf: data)
        }
        try append(Data(",\"timelines\":[".utf8))
        var first = true, sensors = false
        func beginSensors() throws {
            try append(Data("],\"reportSensors\":[".utf8))
            first = true
            sensors = true
        }
        try enumerateTraces { block in
            if case .sensor = block, !sensors { try beginSensors() }
            if !first { try append(Data([44])) }
            first = false
            switch block {
            case .timeline(let trace): try append(JSONEncoder().encode(trace))
            case .sensor(let sensor): try append(JSONEncoder().encode(sensor))
            }
        }
        if !sensors { try beginSensors() }
        try append(Data("]}".utf8))
        try handle.synchronize()
        try handle.close()
    }

    func mergedDrafts(_ incoming: [RecordEditorDraft], restoring: Set<UUID>) -> [RecordEditorDraft] {
        var result = snapshot.editorDrafts
        for draft in incoming {
            if let id = draft.recordID, snapshot.deletedIDs.contains(id), !restoring.contains(id) { continue }
            if !result.contains(where: { $0.id == draft.id || ($0.recordID != nil && $0.recordID == draft.recordID) }) { result.append(draft) }
        }
        return result
    }
    func acceptHistory(_ records: [WorkoutSync.Record]) throws -> RecordSnapshot {
        var traces: [UUID: WorkoutTimeline] = [:]
        for record in records where !snapshot.deletedIDs.contains(record.id) {
            if let trace = try timelineArchive.load(record.id) {
                guard PhoneWorkoutStore.compatible(trace.source, record) else { throw WorkoutSync.Failure.conflictingRecord }
                traces[record.id] = trace
            }
        }
        var next = snapshot
        try PhoneWorkoutStore.merge(records, into: &next)
        for trace in traces.values { _ = try PhoneWorkoutStore.enrichDuration(from: trace, into: &next) }
        return next
    }
    func acceptTimeline(_ data: Data, id: UUID) throws -> RecordSnapshot {
        guard data.count <= WorkoutTimeline.maximumFileBytes else { throw RecordFileError.invalid }
        let trace = try JSONDecoder().decode(WorkoutTimeline.self, from: data)
        try trace.validate()
        guard trace.id == id else { throw WorkoutSync.Failure.invalidPayload }
        if snapshot.deletedIDs.contains(id) { return snapshot }
        if let record = history.first(where: { $0.id == id }) { try PhoneWorkoutStore.validate(trace, for: record) }
        try timelineArchive.retain(trace)
        var next = snapshot
        if try PhoneWorkoutStore.enrichDuration(from: trace, into: &next) {
            try PhoneWorkoutStore.validate(next)
            try PhoneWorkoutStore.write(next, to: snapshotURL)
        }
        return next
    }
    private struct DurationCache: Codable {
        var version = BenchAnalysis.version + "/" + SquatStream.version + "/timing-1"
        var attempts: [UUID: String] = [:]
    }
    func enrichRetainedDurations() throws -> RecordSnapshot {
        let url = snapshotURL.deletingLastPathComponent().appendingPathComponent("duration-attempts-v1.json")
        let expected = DurationCache().version
        var cache = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(DurationCache.self, from: $0) } ?? DurationCache()
        if cache.version != expected { cache = DurationCache() }
        let old = cache.attempts
        var next = snapshot
        for record in history {
            guard let source = record.watchSummary ?? record.legacySummary, source.activeDuration == nil else { continue }
            let file = timelineArchive.fileURL(record.id)
            do {
                let attributes = try file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                let signature = "\(attributes.fileSize ?? 0)/\(attributes.contentModificationDate?.timeIntervalSince1970 ?? 0)/\(source.totalReps)/\(source.duration)"
                if cache.attempts[record.id] == signature { continue }
                guard let trace = try timelineArchive.load(record.id) else { continue }
                _ = try PhoneWorkoutStore.enrichDuration(from: trace, into: &next)
                cache.attempts[record.id] = signature
            } catch { /* Missing or unreadable traces remain retryable. */ }
        }
        if next.history != snapshot.history { try PhoneWorkoutStore.validate(next); try PhoneWorkoutStore.write(next, to: snapshotURL) }
        let present = Set(next.history.map(\.id))
        cache.attempts = cache.attempts.filter { present.contains($0.key) }
        if old != cache.attempts { try? JSONEncoder().encode(cache).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        return next
    }
    func restore(_ preview: RecordRestorePreview, readable: Bool, includeDeleted: Bool, previousPlan: Data? = nil, previousCompanion: Data? = nil) throws -> RecordSnapshot {
        // Recompute from current state: Watch batches may have arrived during preview.
        try PhoneWorkoutStore.validateBackup(preview.backup)
        var next = state
        let existing = Set(history.map(\.id)), blocked = includeDeleted ? existing : existing.union(state.deletedIDs)
        let added = preview.backup.snapshot.history.filter { !blocked.contains($0.id) }
        let addedIDs = Set(added.map(\.id))
        next.history += added
        next.deletedIDs.subtract(addedIDs)
        next.deletedIDs.formUnion(preview.backup.snapshot.deletedIDs.subtracting(existing))
        next.editorDrafts = mergedDrafts(preview.backup.snapshot.editorDrafts, restoring: addedIDs)
        if next.session == nil { next.session = preview.backup.snapshot.session }
        next.history.sort { $0.startTime > $1.startTime }
        try PhoneWorkoutStore.validate(next)
        if readable {
            try PhoneWorkoutStore.write(state, to: snapshotURL.deletingLastPathComponent().appendingPathComponent("before-restore.json"))
            try writeBackup(to: snapshotURL.deletingLastPathComponent().appendingPathComponent("before-restore-training-records.json"), trainingPlan: previousPlan, companionMemory: previousCompanion)
        } else if FileManager.default.fileExists(atPath: snapshotURL.path) {
            // Preserve the exact unreadable file before explicitly confirmed recovery.
            let original = snapshotURL.deletingLastPathComponent().appendingPathComponent("before-recovery-" + UUID().uuidString + ".json")
            try FileManager.default.copyItem(at: snapshotURL, to: original)
        }
        var newFiles: [UUID] = []
        var newSensorFiles: [URL] = []
        do {
            func addTrace(_ timeline: WorkoutTimeline) throws {
                guard addedIDs.contains(timeline.id) else { return }
                if let current = try timelineArchive.load(timeline.id) {
                    // A file received before its summary remains authoritative.
                    guard PhoneWorkoutStore.compatible(current.source, timeline.source) else { throw WorkoutSync.Failure.conflictingRecord }
                } else {
                    try timelineArchive.retain(timeline)
                    newFiles.append(timeline.id)
                }
            }
            let parents = Dictionary(uniqueKeysWithValues: added.map { ($0.id, $0) })
            var indexes = [UUID: [WorkoutReportSensorSummary]]()
            func addSensor(_ sensor: RecordReportSensorBackup) throws {
                guard addedIDs.contains(sensor.workoutID) else { return }
                guard let record = parents[sensor.workoutID] else { throw RecordFileError.invalid }
                let source = try PhoneWorkoutStore.reportSource(record)
                if let current = try reportSensorArchive.load(workoutID: sensor.workoutID, segmentID: sensor.timeline.id) {
                    // Retained local data stays authoritative during a merge.
                    try WorkoutReportSensorArchive.validate(current, for: source)
                    guard PhoneWorkoutStore.compatible(current.source, sensor.timeline.source) else { throw WorkoutSync.Failure.conflictingRecord }
                } else {
                    if indexes[sensor.workoutID] == nil {
                        indexes[sensor.workoutID] = try reportSensorArchive.index(for: source)
                    }
                    try reportSensorArchive.retain(sensor.timeline, for: source, existing: indexes[sensor.workoutID] ?? [])
                    indexes[sensor.workoutID]?.append(.init(source: sensor.timeline.source, origin: sensor.timeline.origin))
                    newSensorFiles.append(reportSensorArchive.fileURL(workoutID: sensor.workoutID, segmentID: sensor.timeline.id))
                }
            }
            try preview.backup.timelines?.forEach(addTrace)
            try preview.backup.reportSensors?.forEach(addSensor)
            try preview.packed?.enumerate(preview.backup) { block in
                switch block {
                case .timeline(let trace): try addTrace(trace)
                case .sensor(let segment): try addSensor(segment)
                }
            }
            try PhoneWorkoutStore.write(next, to: snapshotURL)
            return next
        } catch {
            for id in newFiles { try? timelineArchive.remove(id) }
            for url in newSensorFiles { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }
}
