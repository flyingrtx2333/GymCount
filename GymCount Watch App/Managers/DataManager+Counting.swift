import Foundation
import WatchKit
import os

extension DataManager {
    func setupMotionDetector() {
        motionDetector.onRepDetected = { [weak self] repetition, isLive in
            guard let self, !self.requiresWorkoutRecovery, !self.isWholeWorkoutPaused,
                  var session = self.currentSession, session.isActive,
                  session.exerciseType == repetition.exercise else { return }
            let id = UUID()
            let cycle: (start: Double, end: Double)?
            switch repetition {
            case .benchPress(let value):
                cycle = (value.start, value.end)
            case .squat(_, let value):
                self.automaticSquatCycles[id] = value
                cycle = (value.start, value.end)
            case .deadlift:
                cycle = nil
            case .upperBody(_, let value):
                cycle = (value.start, value.end)
            }
            var rep = RepRecord(id: id, timestamp: cycle.map { Date(timeIntervalSince1970: self.sensorWallAnchor + $0.end) } ?? Date(), weight: session.weight)
            rep.startedAt = cycle.map { Date(timeIntervalSince1970: self.sensorWallAnchor + $0.start) }
            session.repRecords.append(rep)
            switch repetition {
            case .squat: session.activeDuration = self.squatDuration(for: session)
            case .deadlift: session.activeDuration = nil
            case .benchPress, .upperBody:
                session.activeDuration = self.measuredDuration(for: session)
            }
            // Publish and give feedback before potentially slow checkpoint I/O.
            if isLive && self.samplingInterrupted {
                self.samplingInterrupted = false
                self.countingFailed = false
                self.countingMessage = session.exerciseType.initialCountingMessage
            }
            self.livePhoneRepetition = isLive ? id : nil
            self.publishActiveSession(session)
            RepCompletionFeedback.play(isLive: isLive) { self.diagnostics?.raw.markFeedback(at: $0) }
            #if DEBUG || GYMCOUNT_CAPTURE
            // Live detections arrive on the main queue. Do not wait for the
            // Combine hop behind synchronous draft I/O. Identical snapshots coalesce.
            if isLive {
                MainActor.assumeIsolated { WatchCaptureLink.shared.publishLiveWorkout() }
            }
            #endif
            self.checkpoint(session)
        }
        motionDetector.onSamplingInterruption = { [weak self] in self?.reportCountingFailure($0, sampling: true) }
        motionDetector.onCountingError = { [weak self] in self?.reportCountingFailure($0) }
    }

    func reportCountingFailure(_ message: String, sampling: Bool = false) {
        guard currentSession != nil, !sampling || !countingFailed || samplingInterrupted else { return }
        samplingInterrupted = sampling
        countingMessage = message
        if !countingFailed { WKInterfaceDevice.current().play(.failure) }
        countingFailed = true
    }

    func addRep() {
        guard !isSavingWorkout, !isWholeWorkoutPaused, !wholeWorkoutEndedAfterIdle else { return }
        recordDetectedRep()
    }

    private func recordDetectedRep() {
        guard !requiresWorkoutRecovery, var session = currentSession, session.isActive else { return }
        session.addRep()
        session.activeDuration = nil
        updateCurrentSession(session)
    }

    func removeRep() {
        guard !isSavingWorkout, !isWholeWorkoutPaused, !wholeWorkoutEndedAfterIdle,
              !requiresWorkoutRecovery, var session = currentSession, session.isActive else { return }
        session.removeRep()
        session.activeDuration = nil
        if session.exerciseType == .squat || session.exerciseType == .bulgarianSplitSquat { session.activeDuration = squatDuration(for: session) }
        if session.exerciseType == .benchPress || session.exerciseType.usesUpperBodyDetector {
            session.activeDuration = measuredDuration(for: session)
        }
        updateCurrentSession(session)
    }

    private func squatDuration(for session: WorkoutSession) -> TimeInterval? {
        let cycles = session.repRecords.compactMap { automaticSquatCycles[$0.id] }
        guard !cycles.isEmpty, cycles.count == session.totalReps else { return nil }
        return ActionTiming.total(cycles.map { ActionTiming.Interval(start: $0.start, end: $0.end) })
    }

    private func measuredDuration(for session: WorkoutSession) -> TimeInterval? {
        guard !session.repRecords.isEmpty, session.repRecords.allSatisfy({ $0.startedAt != nil }) else { return nil }
        return ActionTiming.total(session.repRecords.map {
            ActionTiming.Interval(start: $0.startedAt!.timeIntervalSince1970, end: $0.timestamp.timeIntervalSince1970)
        })
    }
}
