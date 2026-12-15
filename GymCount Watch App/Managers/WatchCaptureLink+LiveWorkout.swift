#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

extension WatchCaptureLink {
    func observeLiveWorkout() {
        guard liveWorkoutObservation == nil else { return }
        let workouts = DataManager.shared
        liveWorkoutObservation = workouts.$currentSession
            .combineLatest(workouts.$requiresWorkoutRecovery, workouts.$countingFailed, workouts.$wholeWorkoutIdlePrompt)
            .combineLatest(workouts.$isSavingWorkout, workouts.healthKitManager.liveWorkout.$currentHeartRate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publishLiveWorkout() }
    }

    private func sendLiveUpdate(retry: Bool) {
        sendMirroredUpdate(retry: retry)
        let session = WCSession.default
        let stamp = liveWorkoutUpdate.sentAt
        guard session.activationState == .activated, session.isReachable else {
            if retry { retryLiveUpdate(stamp) }
            return
        }
        session.sendMessage(liveWorkoutUpdate.message, replyHandler: nil) { [weak self] _ in
            if retry { Task { @MainActor in self?.retryLiveUpdate(stamp) } }
        }
    }

    // Keep the original timestamp so delivery on both transports cannot repeat a cue.
    func retryLiveUpdate(_ stamp: TimeInterval) {
        guard stamp == liveWorkoutUpdate.sentAt, liveRetry == nil,
              let state = liveWorkoutUpdate.state, state.liveRepetition != nil || state.restAdvice != nil else { return }
        liveRetry = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            guard let self, !Task.isCancelled, stamp == self.liveWorkoutUpdate.sentAt,
                  Date().timeIntervalSince1970 - stamp < 3 else { return }
            self.sendLiveUpdate(retry: false)
        }
    }

    func publishLiveWorkout(send: Bool = true) {
        let workouts = DataManager.shared
        let now = Date()
        let snapshot = workouts.liveWorkout(at: now)
        if snapshot?.nextUpdate != liveWorkoutDeadline {
            liveWorkoutTimer?.cancel()
            liveWorkoutDeadline = snapshot?.nextUpdate
            liveWorkoutTimer = nil
            if let deadline = liveWorkoutDeadline {
                liveWorkoutTimer = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow))) }
                    catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.liveWorkoutDeadline = nil
                    self.publishLiveWorkout()
                }
            }
        }
        var state = snapshot?.state
        let metrics = workouts.healthKitManager.liveWorkout
        if let id = state?.id, id == metrics.workoutID {
            let reading = metrics.currentHeartRate
            state?.heartRate = reading?.beatsPerMinute
            state?.heartRateAt = reading?.date
        }
        if state == nil, let previous = liveWorkoutUpdate.state {
            if previous.phase == .finished {
                state = previous
            } else if workouts.currentSession == nil, let saved = workouts.workoutHistory.first(where: { $0.id == previous.id }) {
                state = previous.finishing(with: saved)
            }
        }
        updateMotionPreview(for: state)
        let changed = liveWorkoutUpdate.state != state
        guard changed || liveWorkoutUpdate.sentAt == 0 else { return }
        liveWorkoutUpdate = LiveWorkoutUpdate(sentAt: max(now.timeIntervalSince1970, liveWorkoutUpdate.sentAt + 0.0001), state: state)
        liveRetry?.cancel()
        liveRetry = nil
        if send && changed { sendLiveUpdate(retry: true) }
    }
}
#endif
