import Foundation
import WatchConnectivity

@MainActor
extension PhoneCaptureStore {
    func requestWorkoutHistory(force: Bool = false, timelineID: UUID? = nil) {
        guard connectivityEnabled, workoutStore != nil, WCSession.isSupported() else { return }
        if force {
            Task { @MainActor in await self.drainWorkoutInbox(); await self.drainTimelineInbox() }
        }
        let setup = refreshWatchSetup()
        if timelineID == nil && !force && (workoutSyncState == .receiving || workoutSyncState == .connecting) { return }
        let session = WCSession.default
        if setup == .checking {
            let generation = UUID(); workoutRequestGeneration = generation
            publishSyncStatus(.connecting)
            session.activate(); scheduleWorkoutTimeout(generation); return
        }
        guard setup != .unpaired else { publishSyncStatus(.unpaired); return }
        guard setup == .ready else {
            publishSyncStatus(setup == .waiting ? .waiting : .notInstalled)
            return
        }
        guard workoutActivity.beginRequest(force: force || timelineID != nil) else { return }
        let generation = UUID(); workoutRequestGeneration = generation
        var payload: [String: Any] = ["kind": WorkoutSync.requestKind, "receiver_id": workoutReceiverID,
                                      "timeline_version": 1, "workout_report_version": 1, WorkoutReportSensors.capabilityKey: 1,
                                      WorkoutSync.exerciseCapabilityKey: ExerciseType.allCases.map(\.rawValue), "force": force]
        if let timelineID { payload["timeline_id"] = timelineID.uuidString; clearTimelineFailure(timelineID) }
        let pending = session.outstandingUserInfoTransfers.filter { $0.userInfo["kind"] as? String == WorkoutSync.requestKind }
        if force { pending.forEach { $0.cancel() } }
        if force || pending.isEmpty { session.transferUserInfo(payload) }
        // Reachability is for live messages; background transfers can keep
        // receiving while the Watch app is not reachable.
        publishSyncStatus(session.isReachable ? .connecting : .waiting)
        scheduleWorkoutTimeout(generation)
        if session.isReachable {
            session.sendMessage(payload, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    guard let self, self.workoutRequestGeneration == generation else { return }
                    if self.handleTimelineFailure(reply) { return }
                    if reply["exercise_update_required"] as? Bool == true {
                        self.updateSync(.failed, message: String(localized: "请更新手机 App 以同步新增动作"))
                        return
                    }
                    if let timelineID, reply["workout_timeline_id"] as? String == timelineID.uuidString,
                       reply["workout_timeline_available"] as? Bool == false {
                        self.markTimelineUnavailable(timelineID)
                    }
                    if reply["workout_history_ready"] as? Bool != true {
                        self.updateSync(.failed, message: String(localized: "请先更新手表应用，再同步训练记录"))
                    } else if reply["workout_history_pending"] as? Int == 0,
                              (reply["workout_timeline_pending"] as? Int ?? 0) == 0 {
                        let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                        guard self.workoutRequestGeneration == generation else { return }
                        if confirmed {
                            self.publishSyncStatus(.succeeded)
                        } else { self.updateSync(.failed, message: self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试")) }
                    }
                }
            }, errorHandler: { _ in
                // The background request is already queued. Only an inactivity
                // deadline may move an active sync back to waiting.
            })
        }
    }


    func refreshWatchSetup() -> WatchSetupState {
        let session = WCSession.default
        let state: WatchSetupState = session.activationState == .activated
            ? watchAppPresence.state(paired: session.isPaired, installed: session.isWatchAppInstalled,
                                     reachable: session.isReachable, directory: session.watchDirectoryURL)
            : .checking
        if watchSetupState != state { updateWatchSetup(state) }
        return state
    }
    func scheduleWorkoutTimeout(_ generation: UUID) {
        guard workoutSyncState == .receiving || workoutSyncState == .connecting else { return }
        workoutActivity.restartTimeout { [weak self] in
            guard let self, self.workoutRequestGeneration == generation,
                  self.workoutSyncState == .receiving || self.workoutSyncState == .connecting else { return }
            self.publishSyncStatus(.waiting)
        }
    }

    func handleTimelineFailure(_ reply: [String: Any]) -> Bool {
        guard reply["workout_timeline_failed"] as? Bool == true else { return false }
        updateSync(.failed, message: String(localized: "训练时间轴接收失败，请重试同步"))
        return true
    }

    func receiveWorkoutHistory(_ payload: [String: Any]) async -> [String: Any]? {
        guard [WorkoutSync.batchKind, WorkoutSync.reportFileKind].contains(payload["kind"] as? String ?? "") else { return nil }
        do {
            guard let workoutStore else { throw WorkoutSync.Failure.invalidPayload }
            if payload["kind"] as? String == WorkoutSync.reportFileKind {
                guard payload["receiver_id"] as? String == workoutReceiverID else {
                    throw WorkoutSync.Failure.invalidPayload
                }
            }
            let records = try WorkoutSync.decode(payload)
            try await workoutStore.receiveWatchHistory(records)
            #if GYMCOUNT_SYNC
            if let id = liveTraining.workout?.id, records.contains(where: { $0.id == id }),
               let saved = workoutStore.history.first(where: { $0.id == id })?.watchSummary {
                liveTraining.confirmSavedWorkout(saved)
            }
            #endif
            watchAppPresence.confirmPreviousUse()
            if watchSetupState == .notInstalled {
                _ = refreshWatchSetup()
                requestLiveWorkout()
            }
            workoutRequestGeneration = UUID()
            if workoutSyncState != .receiving { updateSync(.receiving) }
            scheduleWorkoutTimeout(workoutRequestGeneration)
            let progress = String(localized: "已接收 \(records.count) 条手表记录")
            publishSyncProgress(progress)
            return ["kind": WorkoutSync.receiptKind, "receiver_id": workoutReceiverID,
                    "workout_report_version": 1, "ids": records.map { $0.id.uuidString }]
        } catch {
            updateSync(.failed, message: String(localized: "手表记录保存失败，原记录仍保留在手表，请稍后重试"))
            return ["error": workoutSyncMessage]
        }
    }

    func queueWorkoutReceipt(_ receipt: [String: Any]) {
        guard receipt["kind"] as? String == WorkoutSync.receiptKind else { return }
        let session = WCSession.default
        let ids = WorkoutSync.ids(receipt)
        let exists = session.outstandingUserInfoTransfers.contains {
            $0.userInfo["kind"] as? String == WorkoutSync.receiptKind && WorkoutSync.ids($0.userInfo) == ids
        }
        if !exists { session.transferUserInfo(receipt) }
        if session.isReachable {
            let generation = workoutRequestGeneration
            session.sendMessage(receipt, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    guard let self, self.workoutRequestGeneration == generation else { return }
                    if self.handleTimelineFailure(reply) { return }
                    guard reply["workout_history_ready"] as? Bool == true,
                          reply["workout_history_pending"] as? Int == 0,
                          (reply["workout_timeline_pending"] as? Int ?? 0) == 0 else { return }
                    let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                    guard self.workoutRequestGeneration == generation else { return }
                    if confirmed {
                        self.publishSyncStatus(.succeeded)
                    } else { self.updateSync(.failed, message: self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试")) }
                }
            }, errorHandler: nil)
        }
        Task { @MainActor in await self.drainTimelineInbox() }
    }

    func receiveWorkoutTimeline(_ file: URL, metadata: [String: Any]) async -> Bool {
        do {
            guard let workoutStore,
                  let text = metadata["id"] as? String, let id = UUID(uuidString: text),
                  metadata["receiver_id"].map({ ($0 as? String) == workoutReceiverID }) ?? true else {
                throw WorkoutSync.Failure.invalidPayload
            }
            // Tombstoned records are intentionally discarded and acknowledged.
            // Every other receipt follows successful atomic persistence.
            let isReportSensor = metadata["kind"] as? String == WorkoutReportSensors.fileKind
            var receipt: [String: Any] = ["kind": isReportSensor ? WorkoutReportSensors.receiptKind : WorkoutTimeline.receiptKind,
                "receiver_id": workoutReceiverID, "ids": [id.uuidString]]
            if isReportSensor {
                guard metadata["receiver_id"] as? String == workoutReceiverID,
                      let parentText = metadata["workout_id"] as? String,
                      let parentID = UUID(uuidString: parentText) else { throw WorkoutSync.Failure.invalidPayload }
                try await workoutStore.receiveWatchReportSensorFile(file, workoutID: parentID, segmentID: id)
                receipt["workout_id"] = parentID.uuidString
                clearTimelineFailure(parentID)
            } else {
                try await workoutStore.receiveWatchTimelineFile(file, id: id)
                clearTimelineFailure(id)
            }
            publishSyncStatus(.receiving)
            scheduleWorkoutTimeout(workoutRequestGeneration)
            let session = WCSession.default
            let queued = session.outstandingUserInfoTransfers.contains {
                $0.userInfo["kind"] as? String == receipt["kind"] as? String && WorkoutSync.ids($0.userInfo) == [id] &&
                    $0.userInfo["workout_id"] as? String == receipt["workout_id"] as? String
            }
            if !queued { session.transferUserInfo(receipt) }
            if session.isReachable {
                let generation = workoutRequestGeneration
                session.sendMessage(receipt, replyHandler: { [weak self] reply in
                    Task { @MainActor in
                        guard let self, self.workoutRequestGeneration == generation else { return }
                        if self.handleTimelineFailure(reply) { return }
                        guard reply["workout_history_ready"] as? Bool == true,
                              reply["workout_history_pending"] as? Int == 0,
                              (reply["workout_timeline_pending"] as? Int ?? 0) == 0 else { return }
                        let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                        guard self.workoutRequestGeneration == generation else { return }
                        if confirmed {
                            self.publishSyncStatus(.succeeded)
                        } else {
                            self.updateSync(.failed, message: self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试"))
                        }
                    }
                }, errorHandler: nil)
            }
            return true
        } catch {
            updateSync(.failed, message: String(localized: "训练时间轴保存失败，请重试同步"))
            return false
        }
    }
}
