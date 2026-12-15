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
                self.automaticBenchCycles[id] = value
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
            case .benchPress:
                let cycles = session.repRecords.compactMap { self.automaticBenchCycles[$0.id] }
                session.activeDuration = cycles.count == session.totalReps ? ActionTiming.total(cycles.map {
                    ActionTiming.Interval(start: $0.start, end: $0.end)
                }) : nil
            case .squat: session.activeDuration = self.squatDuration(for: session)
            case .deadlift: session.activeDuration = nil
            case .upperBody:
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
            self.checkpoint(session)
        }
        motionDetector.onBenchAnalysis = { [weak self] in self?.applyBenchAnalysis($0) }
        motionDetector.onSamplingInterruption = { [weak self] in self?.reportCountingFailure($0, sampling: true) }
        motionDetector.onCountingError = { [weak self] in self?.reportCountingFailure($0) }
        motionDetector.onActiveDuration = { [weak self] duration in
            guard let self, !self.requiresWorkoutRecovery, var session = self.currentSession, session.isActive else { return }
            let cycles = session.repRecords.compactMap { self.automaticBenchCycles[$0.id] }
            // A manually added rep has no measured start. Removed false positives
            // must not keep contributing time after the next analysis update.
            session.activeDuration = duration != nil && cycles.count == session.totalReps ? ActionTiming.total(cycles.map {
                ActionTiming.Interval(start: $0.start, end: $0.end)
            }) : nil
            self.updateCurrentSession(session)
        }
    }

    func applyBenchAnalysis(_ result: BenchAnalysis) {
        guard !requiresWorkoutRecovery, var session = currentSession, session.isActive, session.exerciseType == .benchPress else { return }
        if result.status == "insufficient_data" {
            reportCountingFailure(String(localized: "采样中断，请手动核对"), sampling: true)
            return
        }
        // A one-rep set may have a valid live completion while V8 still needs a
        // second cycle to qualify a bout. Unknown is not a zero-count correction.
        guard result.count != nil else { return }
        let message = String(localized: "估计中 · 结束时核准")
        if !countingFailed, countingMessage != message { countingMessage = message }
        var activeIDs: Set<UUID> = []
        let anchor = sensorWallAnchor
        for cycle in result.cycles {
            let match = automaticBenchCycles.lazy.filter {
                !activeIDs.contains($0.key) && abs($0.value.turn - cycle.turn) < 0.75
            }.min { abs($0.value.turn - cycle.turn) < abs($1.value.turn - cycle.turn) }
            let id = match?.key ?? UUID()
            automaticBenchCycles[id] = cycle
            activeIDs.insert(id)
            // Keep manual additions, manual removals, and each existing rep's weight.
            if !removedBenchIDs.contains(id) {
                let date = Date(timeIntervalSince1970: anchor + cycle.end)
                if let index = session.repRecords.firstIndex(where: { $0.id == id }) {
                    session.repRecords[index] = RepRecord(id: id, timestamp: date, weight: session.repRecords[index].weight)
                    session.repRecords[index].startedAt = Date(timeIntervalSince1970: anchor + cycle.start)
                } else {
                    var rep = RepRecord(id: id, timestamp: date, weight: session.weight)
                    rep.startedAt = Date(timeIntervalSince1970: anchor + cycle.start)
                    session.repRecords.append(rep)
                }
            }
        }
        session.repRecords.removeAll { automaticBenchCycles[$0.id] != nil && !activeIDs.contains($0.id) }
        session.repRecords.sort { $0.timestamp < $1.timestamp }
        updateCurrentSession(session)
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
        if let id = session.repRecords.last?.id, automaticBenchCycles[id] != nil { removedBenchIDs.insert(id) }
        session.removeRep()
        session.activeDuration = nil
        if session.exerciseType == .squat || session.exerciseType == .bulgarianSplitSquat { session.activeDuration = squatDuration(for: session) }
        if session.exerciseType.usesUpperBodyDetector {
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
