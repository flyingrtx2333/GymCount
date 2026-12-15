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
        observeLiveWorkout()
        session.startMirroringToCompanionDevice { [weak self] started, error in
            Task { @MainActor in
                guard let self, self.mirroredWorkout === session else { return }
                guard started else {
                    guard self.mirrorStatus == .starting else { return }
                    self.captureLog.info("Workout mirroring unavailable: \(error?.localizedDescription ?? "", privacy: .public)")
                    self.mirrorStatus = .unavailable
                    return
                }
                self.replyToMirror(session)
            }
        }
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

    func sendMirroredUpdate(retry: Bool = false) {
        guard mirrorStatus == .active, let session = mirroredWorkout, session.state != .ended, session.state != .stopped,
              let id = liveWorkoutUpdate.state?.id, id == mirroredWorkoutID,
              let data = try? JSONEncoder().encode(liveWorkoutUpdate) else { return }
        let stamp = liveWorkoutUpdate.sentAt
        session.sendToRemoteWorkoutSession(data: data) { [weak self] ok, _ in
            if !ok && retry { Task { @MainActor in self?.retryLiveUpdate(stamp) } }
        }
    }
}
#endif
