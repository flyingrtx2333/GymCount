#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import WatchConnectivity
import WatchKit
import OSLog

@MainActor
extension WatchCaptureLink {
    var acceptsReportSensors: Bool {
        guard acceptsWorkoutReports, let receiver = UserDefaults.standard.string(forKey: "workoutSync.receiver") else { return false }
        return UserDefaults.standard.string(forKey: "reportSensorSync.receiver") == receiver
    }
    func reportSensorKey(_ workoutID: UUID, _ segmentID: UUID) -> String {
        workoutID.uuidString + "/" + segmentID.uuidString
    }
    var pendingReportSensorCount: Int {
        guard acceptsReportSensors else { return 0 }
        let ids = Set(DataManager.shared.workoutHistory.filter { $0.workoutReport != nil }.map(\.id))
        guard indexedReportIDs == ids else { return ids.isEmpty ? 0 : 1 }
        let acknowledged = Set(UserDefaults.standard.stringArray(forKey: "reportSensorSync.received") ?? [])
        return reportSensorIndex.reduce(0) { count, entry in
            count + entry.value.filter { !acknowledged.contains(reportSensorKey(entry.key, $0)) }.count
        }
    }
    private func invalidateReportSensorIndex() {
        reportSensorScanGeneration = UUID()
        reportSensorScanTask?.cancel(); reportSensorScanTask = nil
        indexedReportIDs = nil; reportSensorIndex = [:]; reportSensorReadFailed = false
    }
    func resetReportSensorRetry() {
        submittedReportSensors = []; reportSensorAttempts = [:]
        failedReportSensorTransfers = []
        reportSensorRetries.values.forEach { $0.cancel() }; reportSensorRetries = [:]
        invalidateReportSensorIndex()
    }
    func prepareReportSensorIndex() async {
        let sources = DataManager.shared.workoutHistory.filter { $0.workoutReport != nil }.map {
            WorkoutSync.Record(id: $0.id, date: $0.date, exercise: $0.exerciseType.rawValue,
                totalReps: $0.totalReps, maxWeight: $0.maxWeight, duration: $0.duration,
                activeDuration: $0.activeDuration, totalWeight: $0.totalWeight, workoutReport: $0.workoutReport)
        }
        let ids = Set(sources.map(\.id))
        if indexedReportIDs == ids { return }
        if let task = reportSensorScanTask { await task.value; return }
        // Completed reports are immutable on Watch. An added report only
        // needs its own files indexed. Explicit retry and deletion invalidate the cache.
        let existing = reportSensorIndex
        let archive = DataManager.shared.reportSensorArchive, generation = reportSensorScanGeneration
        let task = Task { @MainActor [weak self] in
            do {
                let result = try await WorkoutFileIO.shared.perform(diagnosticPhase: "sync.sensor_index") { () -> ([UUID: [UUID]], Bool) in
                    var index = existing.filter { ids.contains($0.key) }, failed = false
                    for source in sources where index[source.id] == nil {
                        do { index[source.id] = try archive.index(for: source).map(\.id) }
                        catch { failed = true }
                    }
                    return (index, failed)
                }
                guard !Task.isCancelled, let self, self.reportSensorScanGeneration == generation else { return }
                self.reportSensorIndex = result.0; self.reportSensorReadFailed = result.1
                self.indexedReportIDs = ids; self.reportSensorScanTask = nil
                if result.1 { self.message = String(localized: "部分时间轴读取失败，请重试同步") }
            } catch {
                guard !Task.isCancelled, let self, self.reportSensorScanGeneration == generation else { return }
                self.reportSensorReadFailed = true; self.reportSensorScanTask = nil
                self.message = String(localized: "部分时间轴读取失败，请重试同步")
            }
        }
        reportSensorScanTask = task
        await task.value
    }
    func syncReportSensors() {
        let session = WCSession.default
        guard allowsAutomaticAuthorization, session.activationState == .activated,
              session.isCompanionAppInstalled, acceptsReportSensors,
              let receiver = UserDefaults.standard.string(forKey: "workoutSync.receiver") else { return }
        if reportSensorSyncing { reportSensorSyncRequested = true; return }
        reportSensorSyncing = true
        Task { @MainActor in
            defer {
                reportSensorSyncing = false
                if reportSensorSyncRequested { reportSensorSyncRequested = false; syncReportSensors() }
            }
            await prepareReportSensorIndex()
            guard acceptsReportSensors, receiver == UserDefaults.standard.string(forKey: "workoutSync.receiver") else { return }
            let known = Set(DataManager.shared.workoutHistory.filter {
                $0.workoutReport != nil && WorkoutSync.supports($0, exercises: receiverExercises)
            }.map(\.id))
            let parents = Set((UserDefaults.standard.stringArray(forKey: "workoutSync.received") ?? []).compactMap(UUID.init(uuidString:)))
            let received = Set(UserDefaults.standard.stringArray(forKey: "reportSensorSync.received") ?? [])
            let transfers = session.outstandingFileTransfers.filter { $0.file.metadata?["kind"] as? String == WorkoutReportSensors.fileKind }
            var queued = Set<String>()
            for transfer in transfers {
                let metadata = transfer.file.metadata ?? [:]
                guard metadata["receiver_id"] as? String == receiver,
                      let text = metadata["workout_id"] as? String, let parent = UUID(uuidString: text), known.contains(parent),
                      let childText = metadata["id"] as? String, let child = UUID(uuidString: childText) else { transfer.cancel(); continue }
                queued.insert(reportSensorKey(parent, child))
            }
            var slots = max(0, 3 - queued.count)
            for parent in reportSensorIndex.keys.sorted(by: { $0.uuidString < $1.uuidString }) where known.contains(parent) && parents.contains(parent) {
                for segment in reportSensorIndex[parent] ?? [] {
                    guard slots > 0 else { return }
                    let key = reportSensorKey(parent, segment)
                    guard !received.contains(key), !queued.contains(key), !submittedReportSensors.contains(key),
                          (reportSensorAttempts[key] ?? 0) < 3 else { continue }
                    let url = DataManager.shared.reportSensorArchive.fileURL(workoutID: parent, segmentID: segment)
                    guard FileManager.default.fileExists(atPath: url.path) else { continue }
                    session.transferFile(url, metadata: ["kind": WorkoutReportSensors.fileKind,
                        "id": segment.uuidString, "workout_id": parent.uuidString, "receiver_id": receiver])
                    submittedReportSensors.insert(key); reportSensorAttempts[key, default: 0] += 1; slots -= 1
                }
            }
        }
    }
    func scheduleReportSensorRetry(workoutID: UUID, segmentID: UUID, receiver: String) {
        let key = reportSensorKey(workoutID, segmentID)
        reportSensorRetries[key]?.cancel()
        reportSensorRetries[key] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled, let self, self.acceptsReportSensors,
                  UserDefaults.standard.string(forKey: "workoutSync.receiver") == receiver,
                  DataManager.shared.workoutHistory.contains(where: { $0.id == workoutID }),
                  !(UserDefaults.standard.stringArray(forKey: "reportSensorSync.received") ?? []).contains(key) else { return }
            self.reportSensorRetries.removeValue(forKey: key)
            guard (self.reportSensorAttempts[key] ?? 0) < 3 else {
                self.failedReportSensorTransfers.insert(key)
                self.message = String(localized: "时间轴尚未同步，请重试"); return
            }
            self.submittedReportSensors.remove(key); self.syncReportSensors()
        }
    }
    func cancelReportSensors(workoutIDs: Set<UUID>) {
        failedReportSensorTransfers = failedReportSensorTransfers.filter { key in
            !workoutIDs.contains(where: { key.hasPrefix($0.uuidString + "/") })
        }
        for transfer in WCSession.default.outstandingFileTransfers where transfer.file.metadata?["kind"] as? String == WorkoutReportSensors.fileKind {
            if let text = transfer.file.metadata?["workout_id"] as? String, let id = UUID(uuidString: text), workoutIDs.contains(id) { transfer.cancel() }
        }
        for key in Array(reportSensorRetries.keys) where workoutIDs.contains(where: { key.hasPrefix($0.uuidString + "/") }) {
            reportSensorRetries.removeValue(forKey: key)?.cancel(); reportSensorAttempts.removeValue(forKey: key)
            submittedReportSensors.remove(key)
        }
        let received = UserDefaults.standard.stringArray(forKey: "reportSensorSync.received") ?? []
        UserDefaults.standard.set(received.filter { key in !workoutIDs.contains(where: { key.hasPrefix($0.uuidString + "/") }) }, forKey: "reportSensorSync.received")
        invalidateReportSensorIndex()
    }
}
#endif
