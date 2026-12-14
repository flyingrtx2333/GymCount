import Foundation
import HealthKit
import WatchConnectivity
import UIKit

@MainActor
extension PhoneCaptureStore {
    #if GYMCOUNT_SYNC
    enum WorkoutStartOutcome { case started, alreadyActive }

    func startLiveWorkout(_ exercise: ExerciseType, weight: Double? = nil,
                          willSendStart: () -> Void = {}) async throws -> WorkoutStartOutcome {
        try Task.checkCancellation()
        guard exercise.canStartWorkout else {
            throw CaptureError.text(String(localized: "手表计数仍在校准"))
        }
        guard connectivityEnabled, WCSession.isSupported() else {
            throw CaptureError.text(String(localized: "请打开配套手表应用，并让手机与手表保持连接"))
        }
        let session = WCSession.default
        // A Siri invocation can launch the process before the first WCSession activation finishes.
        for _ in 0..<30 {
            if session.activationState == .activated { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let setup = refreshWatchSetup()
        guard setup == .ready || setup == .waiting else {
            requestLiveWorkout()
            throw CaptureError.text(liveTraining.connection.title)
        }
        if !session.isReachable {
            try await commands.openWatchApp(location: .unknown)
            for _ in 0..<50 {
                if session.isReachable { break }
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        try Task.checkCancellation()
        let status = try await commands.request(["kind": LiveWorkoutUpdate.requestKind])
        try Task.checkCancellation()
        if let update = LiveWorkoutUpdate.decode(status), let state = update.state, state.phase != .finished {
            receiveLiveWorkout(update, from: session, announce: false)
            return .alreadyActive
        }
        guard status["supportsStart"] as? Bool == true else {
            liveTraining.setConnection(.updateRequired)
            throw CaptureError.text(liveTraining.connection.title)
        }
        var command: [String: Any] = ["kind": LiveWorkoutUpdate.startKind, "exercise": exercise.rawValue]
        if let weight {
            // Older Watch builds ignore an unknown weight field and would record a different load.
            guard status["supportsStartWeight"] as? Bool == true else {
                throw CaptureError.text(String(localized: "请更新手表上的健身计数器"))
            }
            command["weight"] = weight
        }
        // This is the point of no return. A WCSession message cannot be recalled.
        try Task.checkCancellation()
        willSendStart()
        let response = try await commands.request(command)
        guard let update = LiveWorkoutUpdate.decode(response), let state = update.state else {
            throw CaptureError.text(String(localized: "手表响应超时"))
        }
        receiveLiveWorkout(update, from: session, announce: true)
        guard state.exercise == exercise, state.phase != .finished, weight == nil || state.weight == weight else {
            throw CaptureError.text(String(localized: "计数未能开始，请在手表重试"))
        }
        return .started
    }

    func endLiveWorkout(_ id: UUID) async throws {
        let status = try await commands.request(["kind": LiveWorkoutUpdate.requestKind])
        guard status["supportsEnd"] as? Bool == true else {
            throw CaptureError.text(String(localized: "请更新手表上的健身计数器"))
        }
        let reply = try await commands.request(["kind": LiveWorkoutUpdate.endKind, "id": id.uuidString])
        if let update = LiveWorkoutUpdate.decode(reply) {
            receiveLiveWorkout(update, from: .default, announce: true)
        }
        requestWorkoutHistory()
    }

    func subscribeToMotionPreview(_ active: Bool) {
        motionPreviewRequested = active
        guard connectivityEnabled else { return }
        mirroredWorkout?.sendToRemoteWorkoutSession(data: active ? LiveMotionPacket.subscribe : LiveMotionPacket.unsubscribe) { _, _ in }
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessage(["kind": LiveMotionPacket.subscription, "active": active], replyHandler: nil, errorHandler: nil)
    }
    #endif

    func requestLiveWorkout() {
        #if GYMCOUNT_SYNC
        guard connectivityEnabled, WCSession.isSupported() else { return }
        let session = WCSession.default
        if mirroredWorkout != nil && (session.activationState != .activated || !session.isReachable) { return }
        switch refreshWatchSetup() {
        case .checking: liveTraining.setConnection(.checking); return
        case .unpaired: liveTraining.setConnection(.unpaired); return
        case .waiting: liveTraining.setConnection(.waiting); return
        case .notInstalled: liveTraining.setConnection(.notInstalled); return
        case .ready: break
        }
        guard session.isReachable else { liveTraining.setConnection(.waiting); return }
        session.sendMessage(["kind": LiveWorkoutUpdate.requestKind], replyHandler: { [weak self] reply in
            let update = LiveWorkoutUpdate.decode(reply)
            let supportsStart = reply["supportsStart"] as? Bool == true
            Task { @MainActor in
                guard let self, session.activationState == .activated, session.isReachable else { return }
                if let update { self.receiveLiveWorkout(update, from: session, announce: false) }
                if update == nil || (!supportsStart && self.liveTraining.workout == nil) {
                    self.liveTraining.setConnection(.updateRequired)
                }
            }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in
                if !session.isReachable, self?.mirroredWorkout == nil { self?.liveTraining.setConnection(.waiting) }
            }
        })
        #endif
    }

    #if GYMCOUNT_SYNC
    func receiveLiveWorkout(_ update: LiveWorkoutUpdate, from session: WCSession, announce: Bool) {
        guard session.activationState == .activated, session.isPaired else { return }
        if let state = update.state { matchMirroredStart(state) }
        receiveConfirmedWorkout(update, announce: announce)
    }

    func receiveConfirmedWorkout(_ update: LiveWorkoutUpdate, announce: Bool) {
        watchAppPresence.confirmLiveReply()
        if watchSetupState != .ready { updateWatchSetup(.ready) }
        liveTraining.receive(update, announce: announce)
    }
    #endif
}
