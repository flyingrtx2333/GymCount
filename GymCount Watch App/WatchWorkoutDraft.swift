import Foundation

// Checkpoints contain only the known repetitions. Loading never starts sensors.
struct WatchWorkoutDraft: Codable {
    let session: WorkoutSession
    let checkpoint: Date
}

struct WatchWorkoutDraftStore {
    let url: URL

    func load() throws -> WatchWorkoutDraft? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let draft = try JSONDecoder().decode(WatchWorkoutDraft.self, from: Data(contentsOf: url))
        let session = draft.session
        guard draft.checkpoint.timeIntervalSinceReferenceDate.isFinite,
              session.startTime.timeIntervalSinceReferenceDate.isFinite,
              draft.checkpoint >= session.startTime,
              session.weight.isFinite, session.weight >= 0,
              Set(session.repRecords.map(\.id)).count == session.repRecords.count,
              session.repRecords.allSatisfy({ rep in rep.weight.isFinite && rep.weight >= 0 && rep.timestamp.timeIntervalSinceReferenceDate.isFinite && (rep.startedAt.map { $0.timeIntervalSinceReferenceDate.isFinite && $0 >= session.startTime && $0 <= rep.timestamp } ?? true) }),
              session.endTime.map({ $0 >= session.startTime && $0 <= draft.checkpoint }) ?? true,
              session.durationBeforeResume.map({ $0.isFinite && $0 >= 0 }) ?? true,
              session.resumedAt.map({ $0 >= session.startTime && $0 <= draft.checkpoint }) ?? true,
              session.activeDuration.map({ $0.isFinite && $0 >= 0 }) ?? true else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try session.wholeDraft?.validate(checkpoint: draft.checkpoint)
        return draft
    }

    func save(_ session: WorkoutSession, at checkpoint: Date = Date()) throws {
        let data = try JSONEncoder().encode(WatchWorkoutDraft(session: session, checkpoint: checkpoint))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    @discardableResult
    func preserveForRecovery() throws -> URL? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let folder = url.deletingLastPathComponent().appendingPathComponent("Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let preserved = folder.appendingPathComponent("current-workout-" + UUID().uuidString + ".json")
        // The destination stays on the same volume. Moving preserves the exact
        // unreadable file (or directory) before a new draft can replace it.
        try FileManager.default.moveItem(at: url, to: preserved)
        return preserved
    }
}

enum WatchWorkoutWeek {
    static func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        let daysFromMonday = (calendar.component(.weekday, from: day) + 5) % 7
        let start = calendar.date(byAdding: .day, value: -daysFromMonday, to: day) ?? day
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    static func contains(_ date: Date, in week: DateInterval) -> Bool {
        date >= week.start && date < week.end
    }
}
