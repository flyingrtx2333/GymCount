#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

extension WatchCaptureLink {
    func mirrorWorkout(_ session: HKWorkoutSession, id: UUID) {
        if mirroredWorkout !== session {
            motionSubscription.set(false, via: .mirror)
            retryMotionMirrorAt = nil
        }
        mirroredWorkout = session
        mirroredWorkoutID = id
        mirrorStatus = .starting
        retryMirrorAfter = nil
        observeLiveWorkout()
        session.startMirroringToCompanionDevice { [weak self] started, error in
            Task { @MainActor in
                guard let self, self.mirroredWorkout === session else { return }
                guard started else {
                    guard self.mirrorStatus == .starting else { return }
                    self.captureLog.info("Workout mirroring unavailable: \(error?.localizedDescription ?? "", privacy: .public)")
                    self.mirrorStatus = .unavailable
                    self.retryMirrorAfter = .now + .seconds(30)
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
              retryMirrorAfter.map({ $0 <= .now }) ?? true else { return }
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

    func sendMirroredUpdate() {
        guard mirrorStatus == .active, let session = mirroredWorkout, session.state != .ended, session.state != .stopped,
              let id = liveWorkoutUpdate.state?.id, id == mirroredWorkoutID,
              let data = try? JSONEncoder().encode(liveWorkoutUpdate) else { return }
        let stamp = liveWorkoutUpdate.sentAt
        session.sendToRemoteWorkoutSession(data: data) { [weak self] ok, error in
            let code = (error as NSError?)?.code ?? 0
            Task { @MainActor in
                guard let self, stamp == self.liveWorkoutUpdate.sentAt else { return }
                if ok {
                    self.liveDelivery.delivered = true
                    self.liveRetry?.cancel()
                } else {
                    self.captureLog.info("live mirror send failed code=\(code)")
                }
            }
        }
    }
}
#endif
