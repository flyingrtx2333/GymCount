import Foundation
import WatchKit
import os

extension DataManager {
    private func matchesCheckpoint(_ session: WorkoutSession) -> Bool {
        guard !draftWriteFailed, let saved = checkpointedSession,
           saved.id == session.id, saved.exerciseType == session.exerciseType,
           saved.startTime == session.startTime, saved.endTime == session.endTime,
           saved.weight == session.weight, saved.activeDuration == session.activeDuration,
           saved.durationBeforeResume == session.durationBeforeResume, saved.resumedAt == session.resumedAt,
           saved.wholeDraft == session.wholeDraft,
           saved.repRecords.count == session.repRecords.count,
           zip(saved.repRecords, session.repRecords).allSatisfy({ pair in
               pair.0.id == pair.1.id && pair.0.timestamp == pair.1.timestamp && pair.0.weight == pair.1.weight && pair.0.startedAt == pair.1.startedAt
           }) else { return false }
        return true

    }

    @discardableResult
    func checkpoint(_ session: WorkoutSession) -> Bool {
        if matchesCheckpoint(session) { return true }
        let trace = isSavingWorkout ? WorkoutSaveDiagnostics.shared.begin("draft.persist") : nil
        var traceError: Error?
        defer { trace?.end(outcome: traceError == nil ? "ok" : "error", error: traceError) }
        do {
            try draftStore.save(session)
            checkpointedSession = session
            draftWriteFailed = false
            return true
        } catch {
            traceError = error
            if !draftWriteFailed {
                saveError = String(localized: "训练备份失败，请保持 App 打开并重试保存")
                WKInterfaceDevice.current().play(.failure)
            }
            draftWriteFailed = true
            return false
        }
    }

    func updateCurrentSession(_ session: WorkoutSession) {
        // Prefix replays frequently repeat the same stable result.
        guard !matchesCheckpoint(session) else { return }
        // Keep the newest repetitions in memory even when storage is full.
        publishActiveSession(session)
        checkpoint(session)
    }

    func updateCurrentWeight(_ weight: Double) {
        guard !isSavingWorkout, !wholeWorkoutEndedAfterIdle, !requiresWorkoutRecovery,
              WorkoutWeight.range.contains(weight), var session = currentSession, session.isActive,
              session.exerciseType.equipment != .bodyweight else { return }
        session.weight = weight
        updateCurrentSession(session)
    }
}
