import Foundation
import WatchConnectivity
import HealthKit
import UIKit

@MainActor
extension PhoneCaptureStore {
    func shareReminderExclusions(_ keys: Set<String>) {
        guard connectivityEnabled, WCSession.isSupported() else { return }
        pendingReminderExclusions = keys
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        var context = session.applicationContext
        let name = TrainingReminderPlan.exclusionsKey
        guard context[name] as? [String] != keys.sorted() else { return }
        context[name] = keys.sorted()
        try? session.updateApplicationContext(context)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if activationState == .activated {
                if let keys = self.pendingReminderExclusions { self.shareReminderExclusions(keys) }
            #if GYMCOUNT_SYNC
                if self.motionPreviewRequested && session.isReachable { self.subscribeToMotionPreview(true) }
            #endif
                self.requestLiveWorkout()
                self.workoutSyncState = .idle
                await self.drainWorkoutInbox(); await self.drainTimelineInbox(); self.requestWorkoutHistory()
            }
            else if error != nil { self.workoutSyncState = .failed; self.workoutSyncMessage = String(localized: "连接手表失败，请重试") }
        }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            #if GYMCOUNT_SYNC
                if self.motionPreviewRequested && session.isReachable { self.subscribeToMotionPreview(true) }
            #endif
            self.requestLiveWorkout()
            if session.isReachable { self.requestWorkoutHistory() }
        }
    }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.requestLiveWorkout(); self.requestWorkoutHistory() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
    #if GYMCOUNT_SYNC
        Task { @MainActor in
            self.watchAppPresence.endActivation()
            self.mirroredWorkout?.delegate = nil
            self.mirroredWorkout = nil
            self.mirroredWorkoutID = nil
            self.watchSetupState = .checking
            self.liveTraining.setConnection(.checking)
            self.liveTraining.reset()
        }
    #endif
    }
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
    #if GYMCOUNT_SYNC
            if message["kind"] as? String == LiveWorkoutUpdate.kind {
                if let update = LiveWorkoutUpdate.decode(message) { self.receiveLiveWorkout(update, from: session, announce: true) }
                return
            }
    #endif
            if let receipt = await self.receiveWorkoutHistory(message) { self.queueWorkoutReceipt(receipt); return }
            self.status(message)
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard userInfo["kind"] as? String == WorkoutSync.batchKind else { return }
        // WC removes a delivered item when this callback returns. Journal its
        // bounded payload first; heavy parsing/merging follows on the file lane.
        do {
            try WorkoutMessageInbox(directory: workoutInbox, receiverID: workoutReceiverID).stage(userInfo)
            Task { @MainActor in await self.drainWorkoutInbox() }
        } catch {
            Task { @MainActor in
                self.workoutSyncState = .failed
                self.workoutSyncMessage = String(localized: "手表记录保存失败，原记录仍保留在手表，请稍后重试")
            }
        }
    }
    func drainWorkoutInbox() async {
        workoutInboxRevision &+= 1
        guard !drainingInbox else { return }
        drainingInbox = true; defer { drainingInbox = false }
        let inbox = WorkoutMessageInbox(directory: workoutInbox, receiverID: workoutReceiverID)
        var attempted: Set<URL> = []
        while true {
            let revision = workoutInboxRevision
            let excluded = attempted
            let scan: WorkoutMessageInbox.Scan
            do {
                scan = try await WorkoutFileIO.shared.perform { try inbox.pending(excluding: excluded) }
            } catch {
                workoutSyncState = .failed
                workoutSyncMessage = String(localized: "训练报告接收失败，请重试同步")
                break
            }
            if scan.unreadableFiles > 0 {
                workoutSyncState = .failed
                workoutSyncMessage = String(localized: "训练报告接收失败，请重试同步")
            }
            if scan.entries.isEmpty {
                if revision != workoutInboxRevision { continue }
                break
            }
            for entry in scan.entries {
                attempted.formUnion(entry.files)
                do {
                    guard let receipt = await receiveWorkoutHistory(entry.payload),
                          receipt["kind"] as? String == WorkoutSync.receiptKind else { continue }
                    queueWorkoutReceipt(receipt)
                    try await WorkoutFileIO.shared.perform { try inbox.remove(entry) }
                } catch { workoutSyncState = .failed }
            }
        }
    }
    func drainTimelineInbox() async {
        timelineInboxRevision &+= 1
        guard !drainingTimelines else { return }
        drainingTimelines = true; defer { drainingTimelines = false }
        let directory = workoutInbox.deletingLastPathComponent().appendingPathComponent("IncomingTimelines").appendingPathComponent(workoutReceiverID)
        var attempted: Set<URL> = []
        var attemptedRevision = timelineInboxRevision
        while true {
            let revision = timelineInboxRevision
            if revision != attemptedRevision {
                // A parent may have persisted while this drain was awaiting IO.
                // Retry earlier files once for each new inbox revision.
                attempted.removeAll(); attemptedRevision = revision
            }
            let files = (try? await WorkoutFileIO.shared.perform {
                try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
            }) ?? []
            let pending = files.filter { !attempted.contains($0) }
            if pending.isEmpty {
                if revision != timelineInboxRevision { continue }
                break
            }
            for file in pending {
                attempted.insert(file)
                let parts = file.deletingPathExtension().lastPathComponent.split(separator: "_", maxSplits: 1)
                var metadata: [String: Any] = ["receiver_id": workoutReceiverID]
                if parts.count == 2 {
                    guard let parentID = UUID(uuidString: String(parts[0])),
                          let segmentID = UUID(uuidString: String(parts[1].prefix(36))) else { continue }
                    metadata["kind"] = WorkoutReportSensors.fileKind
                    metadata["id"] = segmentID.uuidString; metadata["workout_id"] = parentID.uuidString
                } else {
                    guard let id = UUID(uuidString: String(file.lastPathComponent.prefix(36))) else { continue }
                    metadata["kind"] = WorkoutTimeline.fileKind; metadata["id"] = id.uuidString
                }
                if await receiveWorkoutTimeline(file, metadata: metadata) {
                    try? await WorkoutFileIO.shared.perform { try FileManager.default.removeItem(at: file) }
                }
            }
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        #if GYMCOUNT_SYNC
        if message["kind"] as? String == LiveMotionPacket.kind {
            let packet = LiveMotionPacket.decode(message)
            replyHandler([:])
            if let packet {
                Task { @MainActor in
                    if self.motionPreviewRequested { self.liveTraining.motion.accept(packet) }
                }
            }
            return
        }
        #endif
        Task { @MainActor in
            if let receipt = await self.receiveWorkoutHistory(message) {
                self.queueWorkoutReceipt(receipt); replyHandler(receipt); return
            }
            #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
            guard message["command"] as? String == "startFromWatch", let exercise = message["exercise"] as? String,
                  (ExerciseType(rawValue: exercise) != nil || ["rest", "walking", "other"].contains(exercise)),
                  self.captureScreenToken != nil, self.cameraReady, UIApplication.shared.applicationState == .active, !self.busy, !self.recording else {
                replyHandler(["error": String(localized: "请先在手机打开设置 → 开发者工具 → 同步录像与采样")]); return
            }
            // Reply immediately: start() performs its own readiness/clock/start handshake.
            replyHandler(["accepted": true])
            await self.start(exercise: exercise)
            #else
            replyHandler(["error": String(localized: "无效指令")])
            #endif
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { Task { @MainActor in self.status(applicationContext) } }
    private func status(_ status: [String: Any]) {
        guard let text = status["id"] as? String, let id = UUID(uuidString: text) else { return }
        guard var item = active?.id == id ? active : history.first(where: { $0.id == id }) else { return }
        guard lastCaptureStatus[id] != (status as NSDictionary) else { return }
        if let count = status["count"] as? Int { item.detectedCount = count; if active?.id == id { self.count = count } }
        if let origin = status["sample_origin"] as? Double, origin > 0 { item.sampleOriginOnPhone = origin - item.watchClockOffset }
        if let error = status["error"] as? String { item.error = error }
        if active?.id == id { active = item }
        if save(item) { lastCaptureStatus[id] = status as NSDictionary }
        if status["recording"] as? Bool == false, active?.id == id, recording || busy { Task { await stop() } }
    }
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // WCSession removes its temporary file after this delegate returns.
        let metadata = file.metadata ?? [:]
        if metadata["kind"] as? String == WorkoutSync.reportFileKind {
            // A transfer from a previous phone installation must not acknowledge
            // this installation's history. The Watch retains and resends its source.
            guard metadata["receiver_id"] as? String == workoutReceiverID else { return }
            do {
                let values = try file.fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      let size = values.fileSize, size <= WorkoutSync.maximumReportFileBytes + 4096 else { throw WorkoutSync.Failure.invalidPayload }
                guard let payload = try PropertyListSerialization.propertyList(from: Data(contentsOf: file.fileURL),
                    format: nil) as? [String: Any] else { throw WorkoutSync.Failure.invalidPayload }
                try WorkoutMessageInbox(directory: workoutInbox, receiverID: workoutReceiverID).stage(payload)
                Task { @MainActor in await self.drainWorkoutInbox() }
            } catch {
                Task { @MainActor in
                    self.workoutSyncState = .failed
                    self.workoutSyncMessage = String(localized: "训练报告接收失败，请重试同步")
                }
            }
            return
        }
        if [WorkoutTimeline.fileKind, WorkoutReportSensors.fileKind].contains(metadata["kind"] as? String ?? "") {
            do {
                let values = try file.fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      let size = values.fileSize, size <= WorkoutTimeline.maximumFileBytes,
                      let text = metadata["id"] as? String, let id = UUID(uuidString: text),
                      metadata["receiver_id"].map({ ($0 as? String) == workoutReceiverID }) ?? true else { throw WorkoutSync.Failure.invalidPayload }
                var prefix = id.uuidString
                if metadata["kind"] as? String == WorkoutReportSensors.fileKind {
                    guard metadata["receiver_id"] as? String == workoutReceiverID,
                          let text = metadata["workout_id"] as? String, let parentID = UUID(uuidString: text) else {
                        throw WorkoutSync.Failure.invalidPayload
                    }
                    prefix = parentID.uuidString + "_" + id.uuidString
                }
                let directory = workoutInbox.deletingLastPathComponent().appendingPathComponent("IncomingTimelines").appendingPathComponent(workoutReceiverID)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(prefix + "-" + UUID().uuidString + ".json")
                let staged = directory.appendingPathComponent(".incoming-" + UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: staged) }
                try FileManager.default.copyItem(at: file.fileURL, to: staged)
                try FileManager.default.moveItem(at: staged, to: destination)
                Task { @MainActor in await self.drainTimelineInbox() }
            } catch {
                Task { @MainActor in
                    self.workoutSyncState = .failed
                    self.workoutSyncMessage = String(localized: "训练时间轴接收失败，请重试同步")
                }
            }
            return
        }
        let data = try? Data(contentsOf: file.fileURL)
        Task { @MainActor in
            guard let data, let text = metadata["id"] as? String, let id = UUID(uuidString: text),
                  var item = self.active?.id == id ? self.active : self.history.first(where: { $0.id == id }),
                  var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  (json["session_id"] as? String)?.lowercased() == text.lowercased() else { return }
            do {
                if let actual = item.actualCount { json["actual_count"] = actual }
                try JSONSerialization.data(withJSONObject: json).write(to: self.sensorURL(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                item.sensorComplete = true
                if let error = item.error, [
                    "手表结束未确认；可在记录页重试接收数据",
                    "The Watch did not confirm completion. Retry receiving data from the recording page."
                ].contains(error) { item.error = nil }
                if let origin = metadata["sample_origin"] as? Double, origin > 0 { item.sampleOriginOnPhone = origin - item.watchClockOffset }
                if let detected = json["detected_count"] as? Int { item.detectedCount = detected }
                if self.active?.id == id { self.active = item }
                guard self.save(item) else {
                    self.sampleReceiveStates[id] = .failed(self.message)
                    return
                }
                self.message = String(localized: "已保存")
                self.sampleReceiveStates[id] = .succeeded
                await self.reviewBench(id)
            } catch {
                self.message = String(localized: "手表采样保存失败，请重试接收")
                self.sampleReceiveStates[id] = .failed(self.message)
            }
        }
    }
}

#if GYMCOUNT_SYNC
extension PhoneCaptureStore: HKWorkoutSessionDelegate {
    func attachMirroredWorkout(_ session: HKWorkoutSession, until deadline: Date) {
        guard session.type == .mirrored, session.state != .ended, session.state != .stopped else { return }
        mirroredWorkout?.delegate = nil
        mirroredWorkout = session
        mirroredWorkoutID = nil
        session.delegate = self
        liveTraining.liveActivity.mirrorBegan(at: session.startDate ?? .now, until: deadline)
        if let state = liveTraining.workout { matchMirroredStart(state) }
        session.sendToRemoteWorkoutSession(data: LiveWorkoutUpdate.mirrorRequest) { _, _ in }
        if motionPreviewRequested {
            session.sendToRemoteWorkoutSession(data: LiveMotionPacket.subscribe) { _, _ in }
        }
    }

    func matchMirroredStart(_ state: LiveWorkoutState) {
        // The count packet and the HealthKit launch can arrive on either channel first.
        guard mirroredWorkoutID == nil, let start = mirroredWorkout?.startDate,
              abs(start.timeIntervalSince(state.startedAt)) < 0.001, state.phase != .finished else { return }
        mirroredWorkoutID = state.id
        liveTraining.liveActivity.bindMirroredWorkout(state.id)
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        let messages = data.compactMap(MirroredWorkoutPayload.init)
        Task { @MainActor in
            guard mirroredWorkout === workoutSession else { return }
            for message in messages {
                switch message {
                case .state(let update):
                    guard let state = update.state, mirroredWorkoutID == nil || mirroredWorkoutID == state.id else { continue }
                    mirroredWorkoutID = state.id
                    liveTraining.liveActivity.bindMirroredWorkout(state.id)
                    receiveConfirmedWorkout(update, announce: true)
                case .motion(let packet):
                    guard motionPreviewRequested, mirroredWorkoutID == packet.workoutID else { continue }
                    liveTraining.motion.accept(packet)
                }
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        Task { @MainActor in detachMirroredWorkout(workoutSession, ended: true) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in detachMirroredWorkout(workoutSession, ended: false) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        Task { @MainActor in detachMirroredWorkout(workoutSession, ended: false) }
    }

    private func detachMirroredWorkout(_ session: HKWorkoutSession, ended: Bool) {
        guard mirroredWorkout === session else { return }
        liveTraining.liveActivity.mirrorEnded()
        if ended, let id = mirroredWorkoutID {
            liveTraining.liveActivity.end(id)
        } else if !WCSession.default.isReachable {
            liveTraining.setConnection(.waiting)
        }
        session.delegate = nil
        mirroredWorkout = nil
        mirroredWorkoutID = nil
    }
}
#endif

enum CaptureError: LocalizedError {
    case text(String)
    var errorDescription: String? { if case let .text(text) = self { return text }; return nil }
}
final class ReplyGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<[String: Any], Error>?
    @MainActor
    static func wait(cancellable: Bool, send: (ReplyGate) -> Void) async throws -> [String: Any] {
        let gate = ReplyGate()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.install(continuation)
                if cancellable && Task.isCancelled { gate.finish(.failure(CancellationError())) }
                else { send(gate) }
            }
        } onCancel: {
            if cancellable { gate.finish(.failure(CancellationError())) }
        }
    }

    private func install(_ value: CheckedContinuation<[String: Any], Error>) {
        lock.lock()
        continuation = value
        lock.unlock()
    }
    func finish(_ result: Result<[String: Any], Error>) {
        lock.lock(); let pending = continuation; continuation = nil; lock.unlock()
        pending?.resume(with: result)
    }
}
