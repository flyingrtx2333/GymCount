import Foundation
import HealthKit
import OSLog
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
        let status = try await commands.request(LiveWorkoutUpdate.statusRequest)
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
        let status = try await commands.request(LiveWorkoutUpdate.statusRequest)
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
        case .checking:
            if liveMonitor != nil { watchUnreachable() } else { liveTraining.setConnection(.checking) }
            return
        case .unpaired: liveTraining.setConnection(.unpaired); return
        case .waiting: watchUnreachable(); return
        case .notInstalled: liveTraining.setConnection(.notInstalled); return
        case .ready: break
        }
        guard session.isReachable else { watchUnreachable(); return }
        session.sendMessage(LiveWorkoutUpdate.statusRequest, replyHandler: { [weak self] reply in
            let update = LiveWorkoutUpdate.decode(reply)
            let supportsStart = reply["supportsStart"] as? Bool == true
            Task { @MainActor in
                // A wrist drop can change reachability while a valid reply is in flight.
                guard let self, session.activationState == .activated, session.isPaired else { return }
                if let update { self.receiveLiveWorkout(update, from: session, announce: false) }
                if update == nil || (!supportsStart && self.liveTraining.workout == nil) {
                    self.liveTraining.setConnection(.updateRequired)
                }
            }
        }, errorHandler: { [weak self] error in
            LiveWorkoutLink.log.info("status request failed wc_code=\((error as NSError).code)")
            Task { @MainActor in
                if !session.isReachable, self?.mirroredWorkout == nil { self?.watchUnreachable() }
            }
        })
        #endif
    }

    #if GYMCOUNT_SYNC
    func receiveLiveWorkout(_ update: LiveWorkoutUpdate, from session: WCSession, announce: Bool) {
        guard session.activationState == .activated, session.isPaired else { return }
        if let state = update.state { matchMirroredStart(state) }
        receiveConfirmedWorkout(update, announce: announce, viaMirror: false)
    }

    func receiveConfirmedWorkout(_ update: LiveWorkoutUpdate, announce: Bool, viaMirror: Bool) {
        watchAppPresence.confirmLiveReply()
        if watchSetupState != .ready { updateWatchSetup(.ready) }
        guard liveTraining.receive(update, announce: announce), connectivityEnabled else { return }
        guard let state = liveTraining.workout, state.phase != .finished else { stopLiveMonitor(); return }
        let now = ProcessInfo.processInfo.systemUptime
        if monitoredWorkoutID == state.id {
            if let gap = liveLink?.contact(now: now) {
                LiveWorkoutLink.log.notice("live link recovered mirror=\(viaMirror) gap_seconds=\(gap)")
            }
            return
        }
        stopLiveMonitor()
        monitoredWorkoutID = state.id
        liveLink = LiveWorkoutLink(now: now)
        liveMonitor = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.checkLiveLink()
            }
        }
    }

    func stopLiveMonitor() {
        liveMonitor?.cancel()
        liveMonitor = nil
        liveLink = nil
        monitoredWorkoutID = nil
    }

    private func watchUnreachable() {
        guard mirroredWorkout == nil else { return }
        guard liveLink != nil else { liveTraining.setConnection(.waiting); return }
        // Start the grace interval at the reachability callback, not at the next timer tick.
        checkLiveLink()
    }

    private func checkLiveLink() {
        guard let state = liveTraining.workout, state.id == monitoredWorkoutID, state.phase != .finished else {
            stopLiveMonitor()
            return
        }
        let wc = WCSession.default
        let reachable = wc.activationState == .activated && wc.isReachable
        let mirror = mirroredWorkout
        let staleHeart = (state.phase == .training || state.phase == .resting)
            && (liveTraining.heartRateSamples.last.map { -$0.date.timeIntervalSinceNow >= 15 } ?? false)
        guard let action = liveLink?.poll(now: ProcessInfo.processInfo.systemUptime,
                                          reachable: reachable || mirror != nil, staleHeart: staleHeart) else { return }
        switch action {
        case .none: return
        case .lost:
            LiveWorkoutLink.log.notice("live link timeout wc=\(reachable) mirror=\(mirror != nil)")
            liveTraining.setConnection(.waiting)
        case .probe, .heartProbe:
            LiveWorkoutLink.log.info("request snapshot stale_heart=\(staleHeart) wc=\(reachable) mirror=\(mirror != nil)")
            mirror?.sendToRemoteWorkoutSession(data: LiveWorkoutUpdate.mirrorRequest) { ok, error in
                if !ok { LiveWorkoutLink.log.info("mirror request failed code=\((error as NSError?)?.code ?? 0)") }
            }
            if reachable { requestLiveWorkout() }
        }
    }
    #endif
}
