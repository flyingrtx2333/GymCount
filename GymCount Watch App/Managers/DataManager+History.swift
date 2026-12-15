import Foundation
import WatchKit
import os

extension DataManager {
    @discardableResult
    func persistHistory(_ history: [WorkoutHistory]) -> Bool {
        guard !historyReadFailed else {
            saveError = String(localized: "训练记录读取失败，请重新打开 App")
            return false
        }
        do {
            let data = try JSONEncoder().encode(history)
            try FileManager.default.createDirectory(at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: historyURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            encodedHistory = data
            // Keep the original defaults snapshot as a migration fallback.
            return true
        } catch {
            saveError = String(localized: "保存失败，训练仍在本页，请重试")
            WKInterfaceDevice.current().play(.failure)
            return false
        }
    }

    @discardableResult
    @MainActor
    func endWorkout() async -> Bool {
        if isWholeWorkout { return await finishWholeWorkout() }
        guard !isSavingWorkout, !historyReadFailed else { return false }
        isFinishingWorkout = true
        beginWorkoutSave()
        let trace = WorkoutSaveDiagnostics.shared.begin("workout.legacy_save")
        defer {
            isFinishingWorkout = false
            endWorkoutSave()
            trace.end(outcome: currentSession == nil ? "saved" : "retained")
        }
        saveError = nil
        // Stop first so the finalized count and diagnostic events describe the same set.
        await motionDetector.stopDetectionAsync()
        guard var session = currentSession else { return false }
        if session.endTime == nil { session.endSession() }
        updateCurrentSession(session)
        endHKWorkoutSession()
        let history = WorkoutHistory(id: session.id, date: session.startTime,
            exerciseType: session.exerciseType, totalReps: session.totalReps,
            maxWeight: session.repRecords.map(\.weight).max() ?? session.weight,
            duration: session.duration ?? 0, activeDuration: session.activeDuration,
            totalWeight: session.repRecords.reduce(0) { $0 + $1.weight })
        let next = [history] + workoutHistory.filter { $0.id != history.id }
        let diagnostics = self.diagnostics, timelineArchive = self.timelineArchive
        let feedbackArchive = self.feedbackArchive, historyURL = self.historyURL
        let oldHistory = workoutHistory
        do {
            let warning = try await WorkoutFileIO.shared.perform(diagnosticPhase: "save.legacy") { () -> String? in
                if let timeline = try diagnostics?.timeline(for: history) { try timelineArchive.retain(timeline) }
                let data = try JSONEncoder().encode(next)
                try FileManager.default.createDirectory(at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: historyURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                var canPrune = true
                do { try Self.prepareWorkoutTimelines(oldHistory, timelineArchive: timelineArchive, feedbackArchive: feedbackArchive) }
                catch { canPrune = false }
                do { try feedbackArchive.retain(history, recording: diagnostics?.recording(for: history), prune: canPrune) }
                catch { return String(localized: "训练已保存，但反馈采样保存失败") }
                return canPrune ? nil : String(localized: "部分时间轴读取失败，请重试同步")
            }
            encodedHistory = nil
            publishHistory(next)
            saveError = warning
        } catch {
            saveError = String(localized: "保存失败，训练仍在本页，请重试")
            WKInterfaceDevice.current().play(.failure)
            return false
        }
        self.diagnostics = nil
        motionDetector.onRawAcceleration = nil; motionDetector.onRawDeviceMotion = nil
        motionDetector.onRawBenchAnalysis = nil; motionDetector.onRawRepDetected = nil
        clearSessionAfterSave()
        try? draftStore.clear()
        completedWorkout = history
        WKInterfaceDevice.current().play(.success)
        #if DEBUG || GYMCOUNT_CAPTURE
        Task { @MainActor in WatchCaptureLink.shared.syncWorkouts() }
        #endif
        if settings.healthKitSyncEnabled && settings.autoSyncToHealthKit {
            Task { await syncWorkoutToHealthKit(history) }
        }
        return true
    }

    // MARK: - 历史记录管理
    func prepareWorkoutTimelines() async throws {
        let history = workoutHistory, archive = timelineArchive, feedback = feedbackArchive
        try await WorkoutFileIO.shared.perform {
            try Self.prepareWorkoutTimelines(history, timelineArchive: archive, feedbackArchive: feedback)
        }
    }

    private static func prepareWorkoutTimelines(_ history: [WorkoutHistory], timelineArchive: WorkoutTimelineArchive, feedbackArchive: WorkoutFeedbackArchive) throws {
        // Older versions kept real samples only in the bounded feedback outbox.
        // Preserve those that still exist, without inventing a missing time anchor.
        var failure: Error?
        for history in history {
            if FileManager.default.fileExists(atPath: timelineArchive.fileURL(history.id).path) { continue }
            let url = feedbackArchive.folder.appendingPathComponent(history.id.uuidString + ".json")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            do {
                let entry = try feedbackArchive.load(history.id)
                guard let recording = entry.recording else { continue }
                let source = WorkoutSync.Record(id: history.id, date: history.date, exercise: history.exerciseType.rawValue,
                    totalReps: history.totalReps, maxWeight: history.maxWeight, duration: history.duration,
                    activeDuration: history.activeDuration, totalWeight: history.totalWeight)
                try timelineArchive.retain(WorkoutTimeline(captureData: recording, source: source))
            } catch { failure = error }
        }
        if let failure { throw failure }
    }

    func deleteHistoryItem(_ item: WorkoutHistory) {
        guard !isSavingWorkout else { return }
        let next = workoutHistory.filter { $0.id != item.id }
        guard persistHistory(next) else { return }
        publishHistory(next)
        try? feedbackArchive.remove(item.id)
        removeWholeWorkoutSamples([item.id], failure: String(localized: "记录已删除，时间轴清理失败"))
        do { try timelineArchive.remove(item.id) }
        catch { saveError = String(localized: "记录已删除，时间轴清理失败") }
    }

    func clearAllHistory() {
        guard !isSavingWorkout else { return }
        guard persistHistory([]) else { return }
        let ids = workoutHistory.map(\.id)
        publishHistory([])
        for id in ids { try? feedbackArchive.remove(id) }
        removeWholeWorkoutSamples(ids, failure: String(localized: "记录已删除，时间轴清理失败"))
        do { for id in ids { try timelineArchive.remove(id) } }
        catch { saveError = String(localized: "记录已删除，时间轴清理失败") }
    }

    func removeWholeWorkoutSamples(_ ids: [UUID], failure: String) {
        let root = historyURL.deletingLastPathComponent().appendingPathComponent("WholeWorkoutSamples")
        Task { @MainActor in
            #if DEBUG || GYMCOUNT_CAPTURE
            WatchCaptureLink.shared.cancelReportSensors(workoutIDs: Set(ids))
            #endif
            do {
                try await WorkoutFileIO.shared.perform {
                    for id in ids {
                        let url = root.appendingPathComponent(id.uuidString)
                        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                    }
                }
            } catch { saveError = failure }
        }
    }
}
