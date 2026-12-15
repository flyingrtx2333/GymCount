#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import WatchConnectivity
import WatchKit
import OSLog

@MainActor
extension WatchCaptureLink {
    // Reuse the existing WCSession delegate. Workout messages never replace the
    // application context used by synchronized video capture.
    func syncWorkouts(retry: Bool = false) {
        if retry {
            submittedWorkouts = []; submittedTimelines = []
            reportAttempts = [:]; reportRetries.values.forEach { $0.cancel() }; reportRetries = [:]
            timelineAttempts = [:]
            timelineReadFailed = false; preparedLegacyTimelines = false
            timelineRetries.values.forEach { $0.cancel() }; timelineRetries = [:]
            resetReportSensorRetry()
        }
        let session = WCSession.default
        guard allowsAutomaticAuthorization, session.activationState == .activated, session.isCompanionAppInstalled else { return }
        syncWorkoutTimelines()
        syncReportSensors()
        let defaults = UserDefaults.standard
        let receiver = defaults.string(forKey: "workoutSync.receiver")
        let acknowledged = Set((defaults.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
        let transfers = session.outstandingUserInfoTransfers.filter { $0.userInfo["kind"] as? String == WorkoutSync.batchKind }
        let reportTransfers = session.outstandingFileTransfers.filter { $0.file.metadata?["kind"] as? String == WorkoutSync.reportFileKind }
        if retry && session.isReachable {
            for transfer in transfers { sendWorkoutBatchImmediately(transfer.userInfo) }
        }
        var queued = transfers.reduce(into: Set<UUID>()) { $0.formUnion(WorkoutSync.ids($1.userInfo)) }
        queued.formUnion(reportTransfers.filter { $0.file.metadata?["receiver_id"] as? String == receiver }
            .compactMap { ($0.file.metadata?["id"] as? String).flatMap(UUID.init(uuidString:)) })
        let pending = DataManager.shared.workoutHistory.filter {
            !acknowledged.contains($0.id) && !queued.contains($0.id) && !submittedWorkouts.contains($0.id) &&
                ($0.workoutReport == nil || acceptsWorkoutReports) && WorkoutSync.supports($0, exercises: receiverExercises)
        }
        let slots = max(0, 3 - transfers.count - reportTransfers.count)
        guard slots > 0 else { return }
        var batch: [WorkoutSync.Record] = []
        var submitted = 0
        func sendBatch() {
            guard !batch.isEmpty, submitted < slots, let payload = try? WorkoutSync.message(batch) else { return }
            submittedWorkouts.formUnion(batch.map(\.id))
            session.transferUserInfo(payload)
            if session.isReachable { sendWorkoutBatchImmediately(payload) }
            submitted += 1; batch = []
        }
        for history in pending {
            guard submitted < slots else { break }
            let record = WorkoutSync.Record(id: history.id, date: history.date, exercise: history.exerciseType.rawValue,
                totalReps: history.totalReps, maxWeight: history.maxWeight, duration: history.duration,
                activeDuration: history.activeDuration, totalWeight: history.totalWeight, workoutReport: history.workoutReport)
            if record.workoutReport != nil || (try? WorkoutSync.message([record])) == nil {
                guard acceptsWorkoutReports, let receiver else { continue }
                sendBatch()
                guard submitted < slots else { break }
                do {
                    var payload = try WorkoutSync.message([record], asFile: true)
                    payload["receiver_id"] = receiver
                    let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("WorkoutReportOutbox").appendingPathComponent(receiver)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let url = folder.appendingPathComponent(record.id.uuidString + ".plist")
                    try PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0).write(to: url, options: .atomic)
                    session.transferFile(url, metadata: ["kind": WorkoutSync.reportFileKind,
                        "id": record.id.uuidString, "receiver_id": receiver])
                    submittedWorkouts.insert(record.id); submitted += 1
                } catch { message = String(localized: "训练报告同步失败，请重试") }
            } else {
                if batch.count == WorkoutSync.maximumBatchSize || (try? WorkoutSync.message(batch + [record])) == nil { sendBatch() }
                guard submitted < slots else { break }
                batch.append(record)
            }
        }
        sendBatch()
    }

    var receiverExercises: Set<String> {
        let defaults = UserDefaults.standard
        guard let receiver = defaults.string(forKey: "workoutSync.receiver"),
              defaults.string(forKey: "workoutSync.exerciseReceiver") == receiver,
              let exercises = defaults.stringArray(forKey: "workoutSync.supportedExercises") else { return WorkoutSync.legacyExercises }
        return Set(exercises)
    }

    var acceptsWorkoutReports: Bool {
        let defaults = UserDefaults.standard
        guard let receiver = defaults.string(forKey: "workoutSync.receiver") else { return false }
        return defaults.string(forKey: "workoutReportSync.receiver") == receiver
    }

    var pendingTimelineCount: Int {
        guard acceptsWorkoutTimelines else { return pendingReportSensorCount }
        if !preparedLegacyTimelines || preparingLegacyTimelines { return 1 + pendingReportSensorCount }
        let acknowledged = Set((UserDefaults.standard.stringArray(forKey: "timelineSync.received") ?? []).compactMap(UUID.init(uuidString:)))
        return DataManager.shared.workoutHistory.filter {
            !acknowledged.contains($0.id) &&
            FileManager.default.fileExists(atPath: DataManager.shared.timelineArchive.fileURL($0.id).path)
        }.count + pendingReportSensorCount
    }

    private var acceptsWorkoutTimelines: Bool {
        let defaults = UserDefaults.standard
        guard let receiver = defaults.string(forKey: "workoutSync.receiver") else { return false }
        return defaults.string(forKey: "timelineSync.receiver") == receiver
    }

    func syncWorkoutTimelines() {
        let session = WCSession.default
        guard allowsAutomaticAuthorization, session.activationState == .activated,
              session.isCompanionAppInstalled, acceptsWorkoutTimelines else { return }
        if !preparedLegacyTimelines {
            guard !preparingLegacyTimelines else { return }
            preparingLegacyTimelines = true
            Task { @MainActor in
                do { try await DataManager.shared.prepareWorkoutTimelines() }
                catch {
                    timelineReadFailed = true
                    message = String(localized: "部分时间轴读取失败，请重试同步")
                }
                preparedLegacyTimelines = true
                preparingLegacyTimelines = false
                syncWorkoutTimelines()
            }
            return
        }
        let defaults = UserDefaults.standard
        let receiver = defaults.string(forKey: "workoutSync.receiver")
        let acknowledged = Set((defaults.stringArray(forKey: "timelineSync.received") ?? []).compactMap(UUID.init(uuidString:)))
        let transfers = session.outstandingFileTransfers.filter { $0.file.metadata?["kind"] as? String == WorkoutTimeline.fileKind }
        let queued = Set(transfers.compactMap { ($0.file.metadata?["id"] as? String).flatMap(UUID.init(uuidString:)) })
        let slots = max(0, 3 - transfers.count)
        guard slots > 0 else { return }
        var submitted = 0
        for workout in DataManager.shared.workoutHistory where !acknowledged.contains(workout.id) &&
            !queued.contains(workout.id) && !submittedTimelines.contains(workout.id) && (timelineAttempts[workout.id] ?? 0) < 3 {
            guard WorkoutSync.supports(workout, exercises: receiverExercises) else { continue }
            guard submitted < slots else { break }
            do {
                let url = DataManager.shared.timelineArchive.fileURL(workout.id)
                guard FileManager.default.fileExists(atPath: url.path) else { continue }
                let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
                guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
                      let size = attributes.fileSize, size <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
                var metadata: [String: Any] = ["kind": WorkoutTimeline.fileKind, "id": workout.id.uuidString]
                if let receiver { metadata["receiver_id"] = receiver }
                session.transferFile(url, metadata: metadata)
                submittedTimelines.insert(workout.id)
                timelineAttempts[workout.id, default: 0] += 1
                submitted += 1
            } catch {
                timelineReadFailed = true
                message = String(localized: "部分时间轴读取失败，请重试同步")
            }
        }
    }

    func scheduleWorkoutReceiptRetry(_ ids: Set<UUID>) {
        guard acceptsWorkoutReports,
              let receiver = UserDefaults.standard.string(forKey: "workoutSync.receiver") else { return }
        for id in ids {
            reportRetries[id]?.cancel()
            guard (reportAttempts[id] ?? 0) < 3 else { continue }
            reportAttempts[id, default: 0] += 1
            reportRetries[id] = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self, self.acceptsWorkoutReports,
                      UserDefaults.standard.string(forKey: "workoutSync.receiver") == receiver else { return }
                self.reportRetries.removeValue(forKey: id)
                let received = UserDefaults.standard.stringArray(forKey: "workoutSync.received") ?? []
                guard !received.contains(id.uuidString) else { return }
                self.submittedWorkouts.remove(id)
                self.syncWorkouts()
            }
        }
    }

    private func sendWorkoutBatchImmediately(_ payload: [String: Any]) {
        WCSession.default.sendMessage(payload, replyHandler: { reply in
            Task { @MainActor in _ = self.handleWorkoutSync(reply) }
        }, errorHandler: { _ in /* Background transfer remains queued. */ })
    }

    func receiveBackgroundUpdates() async {
        let session = WCSession.default
        if session.activationState != .activated { session.activate() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        repeat {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        } while !Task.isCancelled && ContinuousClock.now < deadline &&
            (session.activationState != .activated || session.hasContentPending)
        if !Task.isCancelled { syncWorkouts() }
    }
}
#endif
