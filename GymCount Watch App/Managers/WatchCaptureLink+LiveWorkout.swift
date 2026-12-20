#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

// Scoped to one immutable snapshot. Late callbacks cannot restart an earlier attempt.
struct LiveUpdateDelivery {
    private var attempt = 0
    var delivered = false

    mutating func retryDelay(after failed: Int, age: TimeInterval) -> TimeInterval? {
        let delays = [0.45, 0.8, 1.2]
        guard !delivered, failed == attempt, delays.indices.contains(failed),
              age + delays[failed] < 3 else { return nil }
        attempt += 1
        return delays[failed]
    }
}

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

    private func sendLiveUpdate(attempt: Int = 0) {
        sendMirroredUpdate()
        let session = WCSession.default
        let stamp = liveWorkoutUpdate.sentAt
        guard session.activationState == .activated, session.isReachable else {
            retryLiveUpdate(stamp, after: attempt)
            return
        }
        session.sendMessage(liveWorkoutUpdate.message, replyHandler: nil) { [weak self] error in
            let code = (error as NSError).code
            Task { @MainActor in
                self?.captureLog.info("live wc send failed code=\(code)")
                self?.retryLiveUpdate(stamp, after: attempt)
            }
        }
    }

    // Reuse the original timestamp. A newer snapshot or successful mirror cancels the retry.
    private func retryLiveUpdate(_ stamp: TimeInterval, after attempt: Int) {
        guard stamp == liveWorkoutUpdate.sentAt, let state = liveWorkoutUpdate.state,
              state.liveRepetition != nil || state.restAdvice != nil || state.heartRateAt != nil,
              let delay = liveDelivery.retryDelay(after: attempt, age: Date().timeIntervalSince1970 - stamp)
        else { return }
        liveRetry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled, stamp == self.liveWorkoutUpdate.sentAt,
                  !self.liveDelivery.delivered, Date().timeIntervalSince1970 - stamp < 3 else { return }
            self.sendLiveUpdate(attempt: attempt + 1)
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
        liveDelivery = LiveUpdateDelivery()
        if send && changed { sendLiveUpdate() }
    }
}
#endif
