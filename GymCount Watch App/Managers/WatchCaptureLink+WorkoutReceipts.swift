#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import WatchConnectivity
import WatchKit
import OSLog

@MainActor
extension WatchCaptureLink {
    @discardableResult
    func handleWorkoutSync(_ payload: [String: Any]) -> Bool {
        guard let kind = payload["kind"] as? String,
              kind == WorkoutSync.requestKind || kind == WorkoutSync.receiptKind ||
              kind == WorkoutTimeline.receiptKind || kind == WorkoutReportSensors.receiptKind else { return false }
        guard let receiver = payload["receiver_id"] as? String, UUID(uuidString: receiver) != nil else { return true }
        let defaults = UserDefaults.standard
        let previous = defaults.string(forKey: "workoutSync.receiver")
        if kind == WorkoutReportSensors.receiptKind {
            guard previous == receiver, acceptsReportSensors,
                  let parentText = payload["workout_id"] as? String, let parent = UUID(uuidString: parentText),
                  DataManager.shared.workoutHistory.contains(where: { $0.id == parent && $0.workoutReport != nil }) else { return true }
            let received = WorkoutSync.ids(payload).filter {
                FileManager.default.fileExists(atPath: DataManager.shared.reportSensorArchive.fileURL(workoutID: parent, segmentID: $0).path)
            }
            var acknowledged = Set(defaults.stringArray(forKey: "reportSensorSync.received") ?? [])
            for segment in received {
                let key = reportSensorKey(parent, segment)
                acknowledged.insert(key); submittedReportSensors.remove(key)
                failedReportSensorTransfers.remove(key)
                reportSensorRetries.removeValue(forKey: key)?.cancel(); reportSensorAttempts.removeValue(forKey: key)
            }
            defaults.set(Array(acknowledged), forKey: "reportSensorSync.received")
            for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutReportSensors.fileKind && transfer.file.metadata?["workout_id"] as? String == parent.uuidString {
                if let text = transfer.file.metadata?["id"] as? String, let id = UUID(uuidString: text), received.contains(id) { transfer.cancel() }
            }
            syncReportSensors()
            return true
        }
        if kind == WorkoutTimeline.receiptKind {
            guard previous == nil || previous == receiver else { return true }
            defaults.set(receiver, forKey: "workoutSync.receiver")
            let known = Set(DataManager.shared.workoutHistory.map(\.id))
            let received = WorkoutSync.ids(payload).intersection(known)
            var acknowledged = Set((defaults.stringArray(forKey: "timelineSync.received") ?? []).compactMap(UUID.init(uuidString:)))
            acknowledged.formUnion(received)
            defaults.set(acknowledged.map(\.uuidString), forKey: "timelineSync.received")
            submittedTimelines.subtract(received)
            for id in received {
                timelineRetries.removeValue(forKey: id)?.cancel()
                timelineAttempts.removeValue(forKey: id)
            }
            for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutTimeline.fileKind {
                if let text = transfer.file.metadata?["id"] as? String, let id = UUID(uuidString: text), received.contains(id) { transfer.cancel() }
            }
            syncWorkoutTimelines()
            return true
        }
        if kind == WorkoutSync.requestKind {
            let exercises = WorkoutSync.supportedExercises(in: payload)
            defaults.set(receiver, forKey: "workoutSync.exerciseReceiver")
            defaults.set(Array(exercises), forKey: "workoutSync.supportedExercises")
            submittedWorkouts = []; submittedTimelines = []
            // Never let a new movement in a queued batch poison otherwise
            // compatible old workouts after switching or downgrading the phone.
            for transfer in WCSession.default.outstandingUserInfoTransfers where transfer.userInfo["kind"] as? String == WorkoutSync.batchKind {
                if let records = try? WorkoutSync.decode(transfer.userInfo), records.contains(where: { !exercises.contains($0.exercise) }) {
                    transfer.cancel()
                }
            }
            let unsupported = Set(DataManager.shared.workoutHistory.filter { !WorkoutSync.supports($0, exercises: exercises) }.map(\.id))
            for transfer in WCSession.default.outstandingFileTransfers {
                let metadata = transfer.file.metadata ?? [:]
                let kind = metadata["kind"] as? String
                guard [WorkoutSync.reportFileKind, WorkoutTimeline.fileKind, WorkoutReportSensors.fileKind].contains(kind ?? "") else { continue }
                let id = (metadata[kind == WorkoutReportSensors.fileKind ? "workout_id" : "id"] as? String).flatMap(UUID.init(uuidString:))
                if let id, unsupported.contains(id) { transfer.cancel() }
            }
            timelineAttempts = [:]
            timelineReadFailed = false; preparedLegacyTimelines = false
            timelineRetries.values.forEach { $0.cancel() }; timelineRetries = [:]
            if payload["timeline_version"] as? Int == 1 { defaults.set(receiver, forKey: "timelineSync.receiver") }
            else if previous != receiver { defaults.removeObject(forKey: "timelineSync.receiver") }
            if payload["workout_report_version"] as? Int == 1 {
                defaults.set(receiver, forKey: "workoutReportSync.receiver")
                if message == String(localized: "请更新 iPhone App 以同步训练报告") { message = "" }
            } else {
                defaults.removeObject(forKey: "workoutReportSync.receiver")
                let received = Set((defaults.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
                if DataManager.shared.workoutHistory.contains(where: {
                    $0.workoutReport != nil && (previous != receiver || !received.contains($0.id))
                }) { message = String(localized: "请更新 iPhone App 以同步训练报告") }
            }
            if payload[WorkoutReportSensors.capabilityKey] as? Int == 1, payload["workout_report_version"] as? Int == 1 {
                defaults.set(receiver, forKey: "reportSensorSync.receiver")
            } else { defaults.removeObject(forKey: "reportSensorSync.receiver") }
            let received = Set((defaults.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
            if !unsupported.subtracting(previous == receiver ? received : []).isEmpty {
                message = String(localized: "请更新 iPhone App 以同步新增动作")
            } else if message == String(localized: "请更新 iPhone App 以同步新增动作") { message = "" }
            for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutReportSensors.fileKind {
                if transfer.file.metadata?["receiver_id"] as? String != receiver || payload[WorkoutReportSensors.capabilityKey] as? Int != 1 || payload["workout_report_version"] as? Int != 1 { transfer.cancel() }
            }
            for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutSync.reportFileKind {
                if transfer.file.metadata?["receiver_id"] as? String != receiver || payload["workout_report_version"] as? Int != 1 {
                    transfer.cancel()
                }
            }
            if previous != receiver || payload["force"] as? Bool == true {
                if previous == receiver, let text = payload["timeline_id"] as? String, let id = UUID(uuidString: text) {
                    // A missing phone file can be retried without replaying every workout.
                    let received = defaults.stringArray(forKey: "timelineSync.received") ?? []
                    defaults.set(received.filter { UUID(uuidString: $0) != id }, forKey: "timelineSync.received")
                    let segments = defaults.stringArray(forKey: "reportSensorSync.received") ?? []
                    defaults.set(segments.filter { !$0.hasPrefix(id.uuidString + "/") }, forKey: "reportSensorSync.received")
                } else {
                    defaults.set([String](), forKey: "workoutSync.received")
                    defaults.set([String](), forKey: "timelineSync.received")
                    defaults.set([String](), forKey: "reportSensorSync.received")
                }
                preparedLegacyTimelines = false
                for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutTimeline.fileKind {
                    if transfer.file.metadata?["receiver_id"] as? String != receiver { transfer.cancel() }
                }
            }
            defaults.set(receiver, forKey: "workoutSync.receiver")
        } else {
            guard previous == nil || previous == receiver else { return true }
            defaults.set(receiver, forKey: "workoutSync.receiver")
            let known = Set(DataManager.shared.workoutHistory.filter {
                $0.workoutReport == nil || (acceptsWorkoutReports && payload["workout_report_version"] as? Int == 1)
            }.map(\.id))
            var acknowledged = Set((defaults.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
            acknowledged.formUnion(WorkoutSync.ids(payload).intersection(known))
            defaults.set(acknowledged.map(\.uuidString), forKey: "workoutSync.received")
            for id in WorkoutSync.ids(payload).intersection(known) {
                reportRetries[id]?.cancel(); reportRetries.removeValue(forKey: id); reportAttempts.removeValue(forKey: id)
                let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("WorkoutReportOutbox").appendingPathComponent(receiver).appendingPathComponent(id.uuidString + ".plist")
                let inFlight = WCSession.default.outstandingFileTransfers.contains { $0.file.fileURL == url }
                if !inFlight { try? FileManager.default.removeItem(at: url) }
            }
            for transfer in WCSession.default.outstandingUserInfoTransfers where transfer.userInfo["kind"] as? String == WorkoutSync.batchKind {
                if WorkoutSync.ids(transfer.userInfo).isSubset(of: acknowledged) { transfer.cancel() }
            }
        }
        syncWorkouts(retry: kind == WorkoutSync.requestKind)
        return true
    }
}
#endif
