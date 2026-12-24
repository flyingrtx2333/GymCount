#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

// Only failed starts use this gate. An established connection is managed by HealthKit.
struct MirrorStartBackoff {
    private(set) var deadline: ContinuousClock.Instant?
    private var delay = 5

    mutating func failed(at now: ContinuousClock.Instant) {
        deadline = now + .seconds(delay)
        delay = min(30, delay * 2)
    }

    func ready(at now: ContinuousClock.Instant) -> Bool {
        deadline.map { now >= $0 } ?? false
    }
}

extension WatchCaptureLink {
    func mirrorWorkout(_ session: HKWorkoutSession, id: UUID) {
        if mirroredWorkout !== session {
            motionSubscription.set(false, via: .mirror)
            retryMotionMirrorAt = nil
            mirrorBackoff = MirrorStartBackoff()
        }
        mirroredWorkout = session
        mirroredWorkoutID = id
        mirrorStatus = .starting
        observeLiveWorkout()
        session.startMirroringToCompanionDevice { [weak self] started, error in
            Task { @MainActor in
                guard let self, self.mirroredWorkout === session else { return }
                guard started else {
                    guard self.mirrorStatus == .starting else { return }
                    self.captureLog.info("Workout mirroring unavailable: \(error?.localizedDescription ?? "", privacy: .public)")
                    self.mirrorStatus = .unavailable
                    self.mirrorBackoff.failed(at: .now)
                    return
                }
                self.replyToMirror(session)
            }
        }
    }

    // Only retry a failed initial start. HealthKit reconnects an established mirror itself.
    func retryUnavailableMirror() {
        guard mirrorStatus == .unavailable, let session = mirroredWorkout, let id = mirroredWorkoutID,
              session.state == .running || session.state == .paused,
              mirrorBackoff.ready(at: .now) else { return }
        captureLog.info("retrying workout mirror start")
        mirrorWorkout(session, id: id)
    }

    private func replyToMirror(_ session: HKWorkoutSession) {
        guard mirroredWorkout === session else { return }
        mirrorStatus = .active
        publishLiveWorkout(send: false)
        sendMirroredUpdate()
    }

    func receiveMirrorRequests(_ messages: [Data], from session: HKWorkoutSession) {
        guard mirroredWorkout === session else { return }
        for message in messages {
            if message == LiveWorkoutUpdate.mirrorRequest {
                replyToMirror(session)
            } else if message == LiveMotionPacket.subscribe || message == LiveMotionPacket.unsubscribe {
                mirrorStatus = .active
                motionSubscription.set(message == LiveMotionPacket.subscribe, via: .mirror)
                updateMotionPreview(for: liveWorkoutUpdate.state)
            }
        }
    }

    func sendMirroredUpdate(attempt: Int = 0) {
        guard mirrorStatus == .active, let session = mirroredWorkout, session.state != .ended, session.state != .stopped,
              let id = liveWorkoutUpdate.state?.id, id == mirroredWorkoutID,
              let data = try? JSONEncoder().encode(liveWorkoutUpdate) else { return }
        let stamp = liveWorkoutUpdate.sentAt
        session.sendToRemoteWorkoutSession(data: data) { [weak self] ok, error in
            let code = (error as NSError?)?.code ?? 0
            Task { @MainActor in
                guard let self, stamp == self.liveWorkoutUpdate.sentAt else { return }
                if ok {
                    self.confirmLiveDelivery(stamp)
                } else {
                    self.captureLog.info("live mirror send failed code=\(code)")
                    self.retryLiveUpdate(stamp, after: attempt)
                }
            }
        }
    }
}
#endif
