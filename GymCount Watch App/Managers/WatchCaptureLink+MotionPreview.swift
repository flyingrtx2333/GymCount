#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

extension WatchCaptureLink {
    private func motionRoute(for state: LiveWorkoutState?) -> MotionPreviewSubscription.Route? {
        guard let state, state.phase != .finished, state.phase != .paused, state.phase != .saving else { return nil }
        let session = WCSession.default
        let reachable = session.activationState == .activated && session.isReachable
        let canMirror = mirroredWorkoutID == state.id && mirrorStatus == .active && mirroredWorkout?.state == .running
        let backingOff = retryMotionMirrorAt.map { $0 > .now } ?? false
        if backingOff, let fallback = motionSubscription.route(mirroring: false, reachable: reachable) { return fallback }
        return motionSubscription.route(mirroring: canMirror, reachable: reachable)
    }

    func updateMotionPreview(for state: LiveWorkoutState?) {
        let buffer = DataManager.shared.motionDetector.liveMotion
        guard let state, motionRoute(for: state) != nil else {
            buffer.selectWorkout(nil)
            motionPreviewTask?.cancel()
            motionPreviewTask = nil
            motionInFlight = nil
            return
        }
        buffer.selectWorkout(state.id)
        guard motionPreviewTask == nil else { return }
        motionPreviewTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
                guard let self else { return }
                guard let route = self.motionRoute(for: self.liveWorkoutUpdate.state) else {
                    self.updateMotionPreview(for: nil)
                    return
                }
                self.sendMotionPreview(from: buffer, via: route)
            }
        }
    }

    private func sendMotionPreview(from buffer: LiveMotionBuffer, via route: MotionPreviewSubscription.Route) {
        let now = ContinuousClock.now
        if route == .mirror, let retryMotionMirrorAt, retryMotionMirrorAt > now { return }
        if let flight = motionInFlight, flight.route == route, flight.sent.duration(to: now) < .seconds(2) { return }
        guard let packet = buffer.drain() else { return }
        let token = UUID()
        motionInFlight = (token, route, now)
        let complete: @Sendable (Bool) -> Void = { [weak self] success in
            Task { @MainActor in
                guard let self, self.motionInFlight?.token == token else { return }
                self.motionInFlight = nil
                if route == .mirror {
                    self.retryMotionMirrorAt = success ? nil : .now.advanced(by: .seconds(2))
                }
            }
        }
        switch route {
        case .mirror:
            guard let workout = mirroredWorkout, let data = packet.mirroredData else { complete(false); return }
            workout.sendToRemoteWorkoutSession(data: data) { success, _ in complete(success) }
        case .connectivity:
            WCSession.default.sendMessage(packet.message, replyHandler: { _ in complete(true) }, errorHandler: { _ in complete(false) })
        }
    }
}
#endif
