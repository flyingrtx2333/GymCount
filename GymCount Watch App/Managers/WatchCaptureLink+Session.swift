#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import WatchConnectivity
import WatchKit
import OSLog

@MainActor
extension WatchCaptureLink {
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            guard session.isReachable else {
                self.updateMotionPreview(for: self.liveWorkoutUpdate.state)
                return
            }
            if self.mirrorStatus == .unavailable, let workout = self.mirroredWorkout,
               let id = self.mirroredWorkoutID, workout.state == .running || workout.state == .paused {
                self.mirrorWorkout(workout, id: id)
            }
            self.publishLiveWorkout(send: false)
            session.sendMessage(self.liveWorkoutUpdate.message, replyHandler: nil, errorHandler: nil)
            self.syncWorkouts(retry: true)
        }
    }
    nonisolated func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        Task { @MainActor in
            guard userInfoTransfer.userInfo["kind"] as? String == WorkoutSync.batchKind else { return }
            // A transport completion is not a persisted-app receipt. Keep these
            // IDs submitted until receipt or an explicit foreground retry.
            if error == nil { self.syncWorkouts() }
        }
    }
    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        let metadata = fileTransfer.file.metadata ?? [:]
        if metadata["kind"] as? String == WorkoutReportSensors.fileKind,
           let text = metadata["id"] as? String, let id = UUID(uuidString: text),
           let parentText = metadata["workout_id"] as? String, let parent = UUID(uuidString: parentText),
           let receiver = metadata["receiver_id"] as? String {
            Task { @MainActor [weak self] in
                guard let self, self.acceptsReportSensors,
                      receiver == UserDefaults.standard.string(forKey: "workoutSync.receiver"),
                      DataManager.shared.workoutHistory.contains(where: { $0.id == parent }) else { return }
                let key = self.reportSensorKey(parent, id)
                guard !(UserDefaults.standard.stringArray(forKey: "reportSensorSync.received") ?? []).contains(key) else { return }
                if error != nil { self.message = String(localized: "时间轴同步失败，将自动重试") }
                self.scheduleReportSensorRetry(workoutID: parent, segmentID: id, receiver: receiver)
                self.syncReportSensors()
            }
            return
        }
        if metadata["kind"] as? String == WorkoutSync.reportFileKind,
           let text = metadata["id"] as? String, let id = UUID(uuidString: text) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let receiver = metadata["receiver_id"] as? String,
                      receiver == UserDefaults.standard.string(forKey: "workoutSync.receiver"),
                      self.acceptsWorkoutReports else {
                    self.syncWorkouts()
                    return
                }
                if (UserDefaults.standard.stringArray(forKey: "workoutSync.received") ?? []).contains(id.uuidString) {
                    try? FileManager.default.removeItem(at: fileTransfer.file.fileURL)
                    self.syncWorkouts()
                    return
                }
                if error != nil { self.submittedWorkouts.remove(id); self.message = String(localized: "训练报告同步失败，请重试") }
                // Receipt, rather than file delivery, confirms durable phone storage.
                if error == nil {
                    self.scheduleWorkoutReceiptRetry([id])
                    self.syncWorkouts()
                }
            }
            return
        }
        guard metadata["kind"] as? String == WorkoutTimeline.fileKind,
              let text = metadata["id"] as? String, let id = UUID(uuidString: text) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let defaults = UserDefaults.standard
            let receiver = defaults.string(forKey: "workoutSync.receiver")
            if let expected = metadata["receiver_id"] as? String, expected != receiver { return }
            guard DataManager.shared.workoutHistory.contains(where: { $0.id == id }),
                  !(defaults.stringArray(forKey: "timelineSync.received") ?? []).contains(id.uuidString) else { return }
            if error != nil { self.message = String(localized: "时间轴同步失败，将自动重试") }
            // Delivery is not an app receipt. A failed phone write or a lost
            // receipt leaves this immutable file queued for a bounded retry.
            self.syncWorkoutTimelines()
            self.timelineRetries[id]?.cancel()
            self.timelineRetries[id] = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self,
                      UserDefaults.standard.string(forKey: "workoutSync.receiver") == receiver else { return }
                self.timelineRetries.removeValue(forKey: id)
                guard (self.timelineAttempts[id] ?? 0) < 3 else {
                    self.message = String(localized: "时间轴尚未同步，请重试")
                    return
                }
                self.submittedTimelines.remove(id)
                self.syncWorkoutTimelines()
            }
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        // Complete the app's receipt handling before WCSession drains this item.
        if Thread.isMainThread {
            MainActor.assumeIsolated { _ = self.handleWorkoutSync(userInfo) }
        } else {
            DispatchQueue.main.sync { MainActor.assumeIsolated { _ = self.handleWorkoutSync(userInfo) } }
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            if message["kind"] as? String == LiveMotionPacket.subscription {
                self.motionSubscription.set(message["active"] as? Bool == true, via: .connectivity)
                self.updateMotionPreview(for: self.liveWorkoutUpdate.state)
                return
            }
            if self.handleWorkoutSync(message) { return }
            #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
            guard message["command"] as? String == "feedback" else { return }
            if self.showingCapture || (DataManager.shared.currentSession == nil && !CollectionStore.shared.recording && CollectionStore.shared.draft == nil) {
                self.showCapturePage()
            }
            switch message["event"] as? String {
            case "upload": WKInterfaceDevice.current().play(.click)
            case "success": WKInterfaceDevice.current().play(.success)
            case "failure": WKInterfaceDevice.current().play(.failure)
            default: return
            }
            if let text = message["message"] as? String { self.message = text }
            #endif
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            if message["kind"] as? String == LiveWorkoutUpdate.endKind {
                let workouts = DataManager.shared
                guard let raw = message["id"] as? String, let id = UUID(uuidString: raw),
                      workouts.currentSession?.id == id, !workouts.isSavingWorkout,
                      await workouts.endWorkout() else {
                    replyHandler(["error": String(localized: "训练记录保存失败。")]); return
                }
                self.publishLiveWorkout()
                replyHandler(self.liveWorkoutUpdate.message)
                return
            }
            if message["kind"] as? String == LiveWorkoutUpdate.requestKind {
                self.publishLiveWorkout(send: false)
                var reply = self.liveWorkoutUpdate.message
                reply["supportsEnd"] = true
                reply["supportsStart"] = true
                reply["supportsStartWeight"] = true
                replyHandler(reply)
                return
            }
            if self.handleWorkoutSync(message) {
                await self.prepareReportSensorIndex()
                let acknowledged = Set((UserDefaults.standard.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
                let history = DataManager.shared.workoutHistory
                var response: [String: Any] = ["workout_history_ready": true, "workout_history_count": history.count,
                              "workout_history_pending": history.filter { !acknowledged.contains($0.id) }.count,
                              "workout_timeline_pending": self.pendingTimelineCount,
                              "workout_timeline_failed": self.timelineReadFailed || self.reportSensorReadFailed || !self.failedReportSensorTransfers.isEmpty,
                              "workout_report_version": 1,
                              WorkoutReportSensors.capabilityKey: 1,
                              "workout_report_sensor_pending": self.pendingReportSensorCount,
                              "workout_report_sensor_failed": self.reportSensorReadFailed || !self.failedReportSensorTransfers.isEmpty]
                if history.contains(where: { !acknowledged.contains($0.id) && !WorkoutSync.supports($0, exercises: self.receiverExercises) }) {
                    response["exercise_update_required"] = true
                }
                if message["kind"] as? String == WorkoutSync.requestKind,
                   message["workout_report_version"] as? Int != 1,
                   history.contains(where: { $0.workoutReport != nil && !acknowledged.contains($0.id) }) {
                    response["workout_report_update_required"] = true
                }
                if message["kind"] as? String == WorkoutSync.requestKind,
                   message[WorkoutReportSensors.capabilityKey] as? Int != 1,
                   self.reportSensorIndex.values.contains(where: { !$0.isEmpty }) {
                    response["report_sensors_update_required"] = true
                }
                if let text = message["timeline_id"] as? String, let id = UUID(uuidString: text) {
                    response["workout_timeline_id"] = text
                    response["workout_timeline_available"] = history.first(where: { $0.id == id })?.workoutReport != nil
                        ? !(self.reportSensorIndex[id] ?? []).isEmpty
                        : FileManager.default.fileExists(atPath: DataManager.shared.timelineArchive.fileURL(id).path)
                }
                replyHandler(response)
                return
            }
            await self.handle(message, reply: replyHandler)
        }
    }
}
#endif
