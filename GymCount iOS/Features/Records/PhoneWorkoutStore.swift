import Foundation
import Combine
import UserNotifications

@MainActor
final class PhoneWorkoutStore: ObservableObject {
    @Published private(set) var state = RecordSnapshot()
    func invalidateTimelines() { timelineRevision &+= 1 }
    func reportStorageFailure() { storageError = String(localized: "记录未能保存，请重试") }

    @Published private(set) var storageError: String?
    @Published private(set) var timelineRevision = 0
    @Published private(set) var historyRevision = 0
    private(set) var storageBusy = false
    private var storageWaiters: [CheckedContinuation<Void, Never>] = []
    var readable = true
    let snapshotURL: URL
    nonisolated static let maximumBackupBytes = 256 * 1024 * 1024
    nonisolated static let maximumTimelineBytes = WorkoutTimeline.maximumFileBytes
    private var timelineFolder: URL { snapshotURL.deletingLastPathComponent().appendingPathComponent("Timelines", isDirectory: true) }
    private let defaults: UserDefaults
    private let reminderID: String
    var history: [PhoneTrainingSession] { state.history }
    func wasDeleted(_ id: UUID) -> Bool { state.deletedIDs.contains(id) }
    var trainingDates: [Date] { state.history.filter { $0.totalReps > 0 }.map(\.startTime) }
    var trainingDurations: [Date: TimeInterval] {
        state.history.reduce(into: [:]) { durations, record in
            if let seconds = record.activeDuration, seconds.isFinite, seconds > 0 {
                durations[record.startTime, default: 0] += seconds
            }
        }
    }
    var onTrainingHistoryChanged: (([Date: TimeInterval]) -> Void)?
    var onTrainingDurationsChanged: (([Date: TimeInterval]) -> Void)?
    var session: PhoneTrainingSession? { state.session }
    var editorDrafts: [RecordEditorDraft] { state.editorDrafts }
    var lastExercise: ExerciseType { state.lastExercise }
    var lastWeight: Double? { state.lastWeight }
    var lastSyncAt: Date? { state.lastSyncAt }
    var requiresRecovery: Bool { !readable }

    func beginFileOperation() async {
        if storageBusy { await withCheckedContinuation { storageWaiters.append($0) } }
        else { storageBusy = true }
    }
    func endFileOperation() {
        if storageWaiters.isEmpty { storageBusy = false }
        else { storageWaiters.removeFirst().resume() }
    }
    func publish(_ snapshot: RecordSnapshot) {
        var next = snapshot
        next.version = 4
        guard state != next else {
            if storageError != nil { storageError = nil }
            return
        }
        let historyChanged = state.history != next.history
        let oldDurations = historyChanged ? trainingDurations : [:]
        if historyChanged { historyRevision &+= 1 }
        state = next
        if storageError != nil { storageError = nil }
        if historyChanged {
            let durations = trainingDurations
            if durations != oldDurations { onTrainingDurationsChanged?(durations) }
            onTrainingHistoryChanged?(durations)
        }
    }

    private struct LegacyState: Codable {
        var session: PhoneTrainingSession?
        var history: [PhoneTrainingSession]
        var restSeconds: Int
        var remindersEnabled: Bool
    }

    init(defaults: UserDefaults = .standard, reminderID: String = "phone.training.rest", watchArchiveURL: URL? = nil, snapshotURL: URL? = nil) {
        self.defaults = defaults; self.reminderID = reminderID
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.snapshotURL = snapshotURL ?? watchArchiveURL?.deletingLastPathComponent().appendingPathComponent("records-v3.json")
            ?? support.appendingPathComponent("Records/records-v3.json")
        do {
            if FileManager.default.fileExists(atPath: self.snapshotURL.path) {
                let original = try Data(contentsOf: self.snapshotURL)
                var decoded = try JSONDecoder().decode(RecordSnapshot.self, from: original)
                try Self.validate(decoded)
                decoded.history.sort { $0.startTime > $1.startTime }
                if decoded.version == 3 {
                    let before = self.snapshotURL.deletingLastPathComponent().appendingPathComponent("before-schema4.json")
                    if !FileManager.default.fileExists(atPath: before.path) {
                        try original.write(to: before, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    }
                    decoded.version = 4
                    try Self.write(decoded, to: self.snapshotURL)
                }
                state = decoded
            } else {
                var next = RecordSnapshot()
                if let data = defaults.data(forKey: "phone.training.v2") {
                    let old = try JSONDecoder().decode(LegacyState.self, from: data)
                    next.history = old.history; next.session = old.session
                } else {
                    if let data = defaults.data(forKey: "phone.workoutHistory") {
                        next.history = try JSONDecoder().decode([WorkoutHistory].self, from: data).map { old in
                            var item = PhoneTrainingSession(id: old.id, startTime: old.date, exercise: old.exerciseType, weight: old.maxWeight)
                            item.endTime = old.date.addingTimeInterval(old.duration); item.legacySummary = old
                            return item
                        }
                    }
                    if let data = defaults.data(forKey: "phone.activeSession") {
                        let old = try JSONDecoder().decode(WorkoutSession.self, from: data)
                        var item = PhoneTrainingSession(id: old.id, startTime: old.startTime, exercise: old.exerciseType, weight: old.weight)
                        for rep in old.repRecords {
                            if let last = item.sets.last, last.weight == rep.weight {
                                item.sets[item.sets.count - 1] = PhoneTrainingSet(id: last.id, exercise: old.exerciseType, weight: rep.weight, reps: last.reps + 1, imported: true)
                            } else { item.sets.append(PhoneTrainingSet(exercise: old.exerciseType, weight: rep.weight, reps: 1, imported: true)) }
                        }
                        next.session = item
                    }
                }
                let archive = try WatchWorkoutArchive(url: watchArchiveURL ?? support.appendingPathComponent("WatchWorkouts/history.json"))
                next.deletedIDs = archive.deletedIDs
                next.history.removeAll { next.deletedIDs.contains($0.id) }
                try Self.merge(archive.records, into: &next)
                try Self.validate(next)
                try Self.write(next, to: self.snapshotURL)
                state = next
            }
        } catch {
            readable = false
            storageError = String(localized: "本地记录无法读取，请从备份恢复")
        }
    }


    nonisolated static func write(_ snapshot: RecordSnapshot, to url: URL) throws {
        var snapshot = snapshot
        snapshot.version = 4
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    @discardableResult
    func commit(_ next: RecordSnapshot) -> Bool {
        guard readable, !storageBusy else {
            storageError = String(localized: "记录未能保存，请重试")
            return false
        }
        do {
            try Self.validate(next)
            try Self.write(next, to: snapshotURL)
            publish(next)
            return true
        } catch {
            storageError = String(localized: "记录未能保存，请重试")
            return false
        }
    }

    nonisolated static func validate(_ snapshot: RecordSnapshot) throws {
        guard (3...4).contains(snapshot.version) else { throw RecordFileError.unsupported }
        guard snapshot.history.count <= 100_000, Set(snapshot.history.map(\.id)).count == snapshot.history.count,
              snapshot.deletedIDs.isDisjoint(with: snapshot.history.map(\.id)),
              snapshot.editorDrafts.count <= 500, Set(snapshot.editorDrafts.map(\.id)).count == snapshot.editorDrafts.count,
              snapshot.lastWeight.map({ $0.isFinite && $0 >= 0 }) ?? true,
              snapshot.lastSyncAt.map({ $0.timeIntervalSince1970.isFinite }) ?? true else { throw RecordFileError.invalid }
        for record in snapshot.history + (snapshot.session.map { [$0] } ?? []) {
            if snapshot.version == 3, record.reportGrouping != nil || record.sourceWorkoutReport != nil { throw RecordFileError.invalid }
            guard record.startTime.timeIntervalSince1970.isFinite, record.weight.isFinite, record.weight >= 0,
                  record.endTime.map({ $0.timeIntervalSince1970.isFinite && $0 >= record.startTime }) ?? true,
                  record.recordedDuration.map({ $0.isFinite && $0 >= 0 && $0 <= 86400 }) ?? true,
                  (record.note?.count ?? 0) <= 2000, record.sets.count <= 10_000,
                  Set(record.sets.map(\.id)).count == record.sets.count,
                  record.sets.allSatisfy({ $0.weight.isFinite && $0.weight >= 0 && (0...1_000_000).contains($0.reps) }),
                  (0...1_000_000).contains(record.reps) else { throw RecordFileError.invalid }
            if let c = record.correction { guard (0...1_000_000).contains(c.reps), c.weight.isFinite, (0...500).contains(c.weight) else { throw RecordFileError.invalid } }
            for summary in [record.legacySummary, record.watchSummary].compactMap({ $0 }) {
                let source = Self.source(summary)
                guard source.valid, summary.id == record.id else { throw RecordFileError.invalid }
            }
            _ = try record.groupedWorkoutReport()
        }
        for draft in snapshot.editorDrafts {
            guard draft.date.timeIntervalSince1970.isFinite, draft.sets.count <= 1_000, draft.note.count <= 2000,
                  Set(draft.sets.map(\.id)).count == draft.sets.count,
                  [draft.duration, draft.summaryReps, draft.summaryWeight].allSatisfy({ $0.count <= 64 }),
                  draft.sets.allSatisfy({ $0.weight.count <= 64 && $0.reps.count <= 64 }) else { throw RecordFileError.invalid }
        }
    }

    nonisolated static func source(_ s: WorkoutHistory) -> WorkoutSync.Record {
        WorkoutSync.Record(id: s.id, date: s.date, exercise: s.exerciseType.rawValue, totalReps: s.totalReps,
            maxWeight: s.maxWeight, duration: s.duration, activeDuration: s.activeDuration, totalWeight: s.totalWeight, workoutReport: s.workoutReport)
    }
    nonisolated static func compatible(_ a: WorkoutSync.Record, _ b: WorkoutSync.Record) -> Bool {
        a.sameSource(as: b) &&
        (a.activeDuration == nil || b.activeDuration == nil || a.activeDuration == b.activeDuration) &&
        (a.totalWeight == nil || b.totalWeight == nil || a.totalWeight == b.totalWeight) &&
        (a.workoutReport == nil || b.workoutReport == nil || a.workoutReport == b.workoutReport)
    }
    nonisolated static func validate(_ timeline: WorkoutTimeline, for record: PhoneTrainingSession) throws {
        guard let summary = record.watchSummary ?? record.legacySummary,
              compatible(source(summary), timeline.source) else { throw WorkoutSync.Failure.conflictingRecord }
    }
    nonisolated static func reportSource(_ record: PhoneTrainingSession) throws -> WorkoutSync.Record {
        guard let summary = record.watchSummary ?? record.legacySummary,
              summary.workoutReport != nil else { throw WorkoutSync.Failure.conflictingRecord }
        return source(summary)
    }
    var timelineArchive: WorkoutTimelineArchive { WorkoutTimelineArchive(folder: timelineFolder) }
    var reportSensorArchive: WorkoutReportSensorArchive {
        WorkoutReportSensorArchive(folder: snapshotURL.deletingLastPathComponent().appendingPathComponent("ReportSensors", isDirectory: true))
    }

    func timeline(for id: UUID) throws -> WorkoutTimeline? {
        guard !state.deletedIDs.contains(id), let record = history.first(where: { $0.id == id }),
              let timeline = try timelineArchive.load(id) else { return nil }
        try Self.validate(timeline, for: record)
        return timeline
    }

    // A file may arrive before its summary. Keep it durably without creating a
    // visible training record; the later summary must match its original source.
    @discardableResult
    func acceptWatchTimeline(_ timeline: WorkoutTimeline) throws -> Bool {
        guard readable else { throw RecordFileError.unavailable }
        try timeline.validate()
        if state.deletedIDs.contains(timeline.id) { return false }
        if let record = history.first(where: { $0.id == timeline.id }) { try Self.validate(timeline, for: record) }
        guard try JSONEncoder().encode(timeline).count <= Self.maximumTimelineBytes else { throw RecordFileError.invalid }
        try timelineArchive.retain(timeline)
        var next = state
        if try Self.enrichDuration(from: timeline, into: &next), !commit(next) { throw RecordFileError.unavailable }
        timelineRevision &+= 1
        return true
    }
    nonisolated static func merge(_ records: [WorkoutSync.Record], into next: inout RecordSnapshot) throws {
        for record in records {
            guard record.valid, let exercise = ExerciseType(rawValue: record.exercise) else { throw WorkoutSync.Failure.invalidPayload }
            if next.deletedIDs.contains(record.id) { continue }
            let summary = WorkoutHistory(id: record.id, date: record.date, exerciseType: exercise, totalReps: record.totalReps,
                maxWeight: record.maxWeight, duration: record.duration, activeDuration: record.activeDuration, totalWeight: record.totalWeight, workoutReport: record.workoutReport)
            if let index = next.history.firstIndex(where: { $0.id == record.id }) {
                guard let old = next.history[index].watchSummary ?? next.history[index].legacySummary,
                      source(old).sameSource(as: record),
                      old.activeDuration == nil || record.activeDuration == nil || old.activeDuration == record.activeDuration,
                      old.totalWeight == nil || record.totalWeight == nil || old.totalWeight == record.totalWeight,
                      old.workoutReport == nil || record.workoutReport == nil || old.workoutReport == record.workoutReport
                else { throw WorkoutSync.Failure.conflictingRecord }
                var merged = old
                if old.activeDuration == nil { merged.activeDuration = summary.activeDuration }
                if old.totalWeight == nil { merged.totalWeight = summary.totalWeight }
                if old.workoutReport == nil { merged.workoutReport = summary.workoutReport }
                next.history[index].watchSummary = merged
            } else {
                var item = PhoneTrainingSession(id: record.id, startTime: record.date, exercise: exercise, weight: record.maxWeight)
                item.endTime = record.date.addingTimeInterval(record.duration); item.watchSummary = summary
                next.history.append(item)
            }
        }
        next.history.sort { $0.startTime > $1.startTime }
    }

    func acceptWatchHistory(_ records: [WorkoutSync.Record]) throws {
        guard readable, !storageBusy else { throw RecordFileError.unavailable }
        let next = try RecordFileWorkspace(snapshot: state, snapshotURL: snapshotURL).acceptHistory(records)
        guard commit(next) else { throw RecordFileError.unavailable }
    }
    nonisolated static func enrichDuration(from timeline: WorkoutTimeline, into snapshot: inout RecordSnapshot) throws -> Bool {
        guard let record = snapshot.history.first(where: { $0.id == timeline.id }),
              let summary = record.watchSummary ?? record.legacySummary, summary.activeDuration == nil else { return false }
        try Self.validate(timeline, for: record)
        guard let measured = timeline.estimatedActiveDuration else { return false }
        var enriched = timeline.source
        enriched.activeDuration = measured
        try Self.merge([enriched], into: &snapshot)
        return true
    }
    @discardableResult func confirmSync() -> Bool {
        var next = state; next.lastSyncAt = Date(); return commit(next)
    }
    func lastSets(for exercise: ExerciseType) -> [PhoneTrainingSet] {
        for record in history {
            let sets: [PhoneTrainingSet]
            if let source = record.workoutReport {
                guard source.hasKnownWeights, record.reportMatchesCorrection,
                      source.sets.contains(where: { $0.exercise == exercise }),
                      let report = record.workoutReport else { continue }
                let matching = report.sets.filter { $0.exercise == exercise }
                sets = matching.compactMap(PhoneTrainingSet.init(uniformSet:))
                guard sets.count == matching.count else { continue }
            } else {
                sets = record.sets.filter { $0.exercise == exercise && !$0.imported }
            }
            if (1...500).contains(sets.count), sets.allSatisfy({ WorkoutWeight.range.contains($0.weight) }) { return sets }
        }
        return []
    }
    func suggestedWeight(for exercise: ExerciseType) -> Double? {
        if exercise.equipment == .bodyweight { return 0 }
        for record in history {
            if let weight = record.lastRecordedWeight(for: exercise), WorkoutWeight.range.contains(weight) { return weight }
        }
        if exercise == lastExercise, let lastWeight, WorkoutWeight.range.contains(lastWeight) { return lastWeight }
        return nil
    }
    @discardableResult func saveDraft(_ draft: RecordEditorDraft) -> Bool {
        var next = state
        next.editorDrafts.removeAll { $0.id == draft.id || ($0.recordID != nil && $0.recordID == draft.recordID) }
        next.editorDrafts.append(draft)
        return commit(next)
    }
    @discardableResult func discardEditorDraft(_ id: UUID) -> Bool {
        guard state.editorDrafts.contains(where: { $0.id == id }) else { return true }
        var next = state; next.editorDrafts.removeAll { $0.id == id }; return commit(next)
    }
    @discardableResult
    func addRecord(date: Date, sets: [PhoneTrainingSet], duration: TimeInterval?, note: String = "", draftID: UUID? = nil) -> Bool {
        guard validRecord(date: date, sets: sets, duration: duration), note.count <= 2000, let first = sets.first else { return false }
        let id = draftID ?? UUID()
        guard !state.history.contains(where: { $0.id == id }), !state.deletedIDs.contains(id) else { return false }
        var record = PhoneTrainingSession(id: id, startTime: date, exercise: first.exercise, weight: first.weight)
        record.sets = sets; record.manualEntry = true; record.recordedDuration = duration; record.note = note.isEmpty ? nil : note
        record.endTime = date.addingTimeInterval(duration ?? 0)
        var next = state; next.history.append(record); next.history.sort { $0.startTime > $1.startTime }
        next.lastExercise = sets.last!.exercise; next.lastWeight = sets.last!.weight
        next.editorDrafts.removeAll { $0.id == draftID }
        return commit(next)
    }
    @discardableResult
    func updateRecord(id: UUID, date: Date, sets: [PhoneTrainingSet], duration: TimeInterval?, summaryReps: Int?, summaryWeight: Double?, note: String? = nil, draftID: UUID? = nil) -> Bool {
        guard let index = history.firstIndex(where: { $0.id == id }), (note?.count ?? 0) <= 2000 else { return false }
        var next = state; var record = next.history[index]
        if record.isSummary, record.sourceReportWithSets != nil {
            do { try record.correctSets(sets) } catch { return false }
        } else if record.isSummary {
            guard let summaryReps, (1...1_000_000).contains(summaryReps), let summaryWeight, WorkoutWeight.range.contains(summaryWeight) else { return false }
            record.correction = .init(reps: summaryReps, weight: summaryWeight)
        } else {
            guard validRecord(date: date, sets: sets, duration: duration), let first = sets.first else { return false }
            let previousDuration = record.duration
            record.sets = sets; record.exercise = first.exercise; record.weight = first.weight; record.startTime = date
            if record.manualEntry == true { record.recordedDuration = duration; record.endTime = date.addingTimeInterval(duration ?? 0) }
            else { record.endTime = date.addingTimeInterval(previousDuration) }
            next.lastExercise = sets.last!.exercise; next.lastWeight = sets.last!.weight
        }
        if let note { record.note = note.isEmpty ? nil : note }
        next.history[index] = record; next.history.sort { $0.startTime > $1.startTime }
        next.editorDrafts.removeAll { $0.id == draftID || $0.recordID == id }
        return commit(next)
    }
    @discardableResult
    func restoreReportValues(id: UUID) -> Bool {
        guard let index = history.firstIndex(where: { $0.id == id }), history[index].sourceReportWithSets != nil else { return false }
        var next = state
        next.history[index].setCorrections = nil
        next.history[index].correction = nil
        return commit(next)
    }
    @discardableResult
    func updateReportGrouping(id: UUID, groups: [[UUID]]?) -> Bool {
        guard let index = history.firstIndex(where: { $0.id == id }), history[index].sourceWorkoutReport != nil, history[index].setCorrections == nil else { return false }
        var next = state
        next.history[index].reportGrouping = groups
        return commit(next)
    }
    private func validRecord(date: Date, sets: [PhoneTrainingSet], duration: TimeInterval?) -> Bool {
        date.timeIntervalSinceReferenceDate.isFinite && date <= Date().addingTimeInterval(60) && !sets.isEmpty && sets.count <= 500 &&
        Set(sets.map(\.id)).count == sets.count && sets.allSatisfy { WorkoutWeight.range.contains($0.weight) && (1...999).contains($0.reps) } &&
        (duration.map { $0.isFinite && $0 >= 0 && $0 <= 86400 } ?? true)
    }
    @discardableResult func deleteRecords(ids: Set<UUID>) -> Bool {
        var next = state
        let actual = ids.intersection(history.map(\.id))
        next.deletedIDs.formUnion(actual); next.history.removeAll { actual.contains($0.id) }
        next.editorDrafts.removeAll { $0.recordID.map(actual.contains) ?? false }
        guard commit(next) else { return false }
        // Durable tombstones take effect before sidecar cleanup. A delayed file
        // is acknowledged and discarded even if cleanup is interrupted.
        for id in actual {
            try? timelineArchive.remove(id)
            try? reportSensorArchive.remove(id)
        }
        if !actual.isEmpty { timelineRevision &+= 1 }
        return true
    }
    func deleteHistory(at offsets: IndexSet) { _ = deleteRecords(ids: Set(offsets.compactMap { history.indices.contains($0) ? history[$0].id : nil })) }
    func deleteRecord(id: UUID) { _ = deleteRecords(ids: [id]) }
    func finish() {
        guard var item = state.session else { return }
        if item.reps > 0 { item.sets.append(PhoneTrainingSet(exercise: item.exercise, weight: item.weight, reps: item.reps)) }
        guard !item.sets.isEmpty else { return }
        item.reps = 0; item.restEndsAt = nil; item.endTime = Date()
        var next = state; next.session = nil; next.history.insert(item, at: 0)
        if commit(next) { cancelLegacyReminder() }
    }
    func cancelEmptyTraining() {
        guard let item = state.session, item.sets.isEmpty, item.reps == 0 else { return }
        var next = state; next.session = nil
        if commit(next) { cancelLegacyReminder() }
    }
    private func cancelLegacyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
    }

}
