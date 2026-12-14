//
//  DataManager.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import Foundation
import Combine
import HealthKit
import WatchKit
import os

struct WorkoutWeightRequest: Identifiable {
    let id = UUID()
    let exercise: ExerciseType
    let sessionID: UUID?
}

class DataManager: ObservableObject {
    // Cross-file workout transitions keep session invalidation and history publication here.
    func publishActiveSession(_ session: WorkoutSession) { currentSession = session }
    func updateWeightRequest(_ request: WorkoutWeightRequest?) { pendingWorkoutWeight = request }
    func beginWorkoutSave() { isSavingWorkout = true }
    func endWorkoutSave() { isSavingWorkout = false }
    func markIdleCompletion() { wholeWorkoutEndedAfterIdle = true }

    func commitSavedWorkout(_ next: [WorkoutHistory]) {
        workoutHistory = next
        currentSession = nil; checkpointedSession = nil
        requiresWorkoutRecovery = false; canResumeRecoveredWorkout = false
    }

    static let shared = DataManager()
    
    var cachedSets: [WorkoutReport.SetRecord]?
    @Published private(set) var currentSession: WorkoutSession? {
        didSet {
            cachedSets = nil
            if wholeWorkoutIdlePrompt, let last = currentSession?.repRecords.last?.timestamp,
               Date().timeIntervalSince(last) < Self.wholeIdleWarning {
                wholeWorkoutIdlePrompt = false
            }
        }
    }
    @Published private(set) var requiresWorkoutRecovery = false
    @Published private(set) var canResumeRecoveredWorkout = false
    @Published private(set) var requiresDraftRecovery = false
    @Published private(set) var workoutHistory: [WorkoutHistory] = [] {
        didSet { NotificationManager.shared.scheduleDailyReminder() }
    }
    var trainingDates: [Date] { workoutHistory.filter { $0.totalReps > 0 }.map(\.date) }
    @Published var settings = AppSettings.shared
    @Published private(set) var pendingWorkoutWeight: WorkoutWeightRequest?
    @Published var isFirstLaunch = true
    @Published var countingMessage = String(localized: "检测中")
    @Published var completedWorkout: WorkoutHistory?
    @Published var completedWholeWorkout: WorkoutReport?
    @Published var wholeWorkoutIdlePrompt = false
    private(set) var wholeWorkoutEndedAfterIdle = false
    @Published var wholeWorkoutError: String?
    static let wholeIdleWarning: TimeInterval = 5 * 60
    static let wholeIdleLimit: TimeInterval = 10 * 60
    var wholeIdleTask: Task<Void, Never>?
    var idleAcknowledgedAt = Date.distantPast
    var livePhoneRepetition: UUID?
    var liveHealthObservation: AnyCancellable?
    let workoutSaveLog = Logger(subsystem: "com.flyingrtx.GymCount.watchkitapp", category: "WorkoutSave")
    @Published var saveError: String?
    var isFinishingWorkout = false
    @Published private(set) var isSavingWorkout = false
    var samplingInterrupted = false
    @Published var countingFailed = false
    var sensorWallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
    var diagnostics: WorkoutDiagnostics?
    let historyURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WatchHistory/history-v1.json")
    // Known-good JSON from the last decode or atomic write. Reuse the old
    // array elements when prepending a new record, including legacy fields.
    var encodedHistory: Data?
    var historyReadFailed = false
    let draftStore = WatchWorkoutDraftStore(url: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WatchHistory/current-workout-v1.json"))
    var draftWriteFailed = false
    var checkpointedSession: WorkoutSession?
    private let feedbackArchive = WorkoutFeedbackArchive(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WorkoutFeedback"))
    let timelineArchive = WorkoutTimelineArchive(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WorkoutTimelines"))
    let reportSensorArchive = WorkoutReportSensorArchive(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WatchHistory/WholeWorkoutSamples"))
    var automaticBenchCycles: [UUID: BenchCycle] = [:]
    var automaticSquatCycles: [UUID: SquatCycle] = [:]
    var removedBenchIDs: Set<UUID> = []
    
    let motionDetector = MotionDetector()
    let healthKitManager = HealthKitManager.shared
    
    // HealthKit 运动会话
    var hkWorkoutSession: HKWorkoutSession?
    var hkSessionDelegate: WorkoutSessionDelegate?
    
    private let userDefaults = UserDefaults.standard
    private let historyKey = "workout_history"
    private let settingsKey = "app_settings"
    private let firstLaunchKey = "is_first_launch"
    
    private init() {
        checkFirstLaunch()
        loadData()
        loadCurrentWorkout()
        setupMotionDetector()
        setupHealthKit()
    }
    
    private func setupMotionDetector() {
        motionDetector.onRepDetected = { [weak self] repetition, isLive in
            guard let self, !self.requiresWorkoutRecovery, !self.isWholeWorkoutPaused,
                  var session = self.currentSession, session.isActive,
                  session.exerciseType == repetition.exercise else { return }
            let id = UUID()
            let cycle: (start: Double, end: Double)?
            switch repetition {
            case .benchPress(let value):
                self.automaticBenchCycles[id] = value
                cycle = (value.start, value.end)
            case .squat(_, let value):
                self.automaticSquatCycles[id] = value
                cycle = (value.start, value.end)
            case .deadlift:
                cycle = nil
            case .upperBody(_, let value):
                cycle = (value.start, value.end)
            }
            var rep = RepRecord(id: id, timestamp: cycle.map { Date(timeIntervalSince1970: self.sensorWallAnchor + $0.end) } ?? Date(), weight: session.weight)
            rep.startedAt = cycle.map { Date(timeIntervalSince1970: self.sensorWallAnchor + $0.start) }
            session.repRecords.append(rep)
            switch repetition {
            case .benchPress:
                let cycles = session.repRecords.compactMap { self.automaticBenchCycles[$0.id] }
                session.activeDuration = cycles.count == session.totalReps ? ActionTiming.total(cycles.map {
                    ActionTiming.Interval(start: $0.start, end: $0.end)
                }) : nil
            case .squat: session.activeDuration = self.squatDuration(for: session)
            case .deadlift: session.activeDuration = nil
            case .upperBody:
                session.activeDuration = self.measuredDuration(for: session)
            }
            // Publish and give feedback before potentially slow checkpoint I/O.
            if isLive && self.samplingInterrupted {
                self.samplingInterrupted = false
                self.countingFailed = false
                self.countingMessage = session.exerciseType.initialCountingMessage
            }
            self.livePhoneRepetition = isLive ? id : nil
            self.currentSession = session
            RepCompletionFeedback.play(isLive: isLive) { self.diagnostics?.raw.markFeedback(at: $0) }
            self.checkpoint(session)
        }
        motionDetector.onBenchAnalysis = { [weak self] in self?.applyBenchAnalysis($0) }
        motionDetector.onSamplingInterruption = { [weak self] in self?.reportCountingFailure($0, sampling: true) }
        motionDetector.onCountingError = { [weak self] in self?.reportCountingFailure($0) }
        motionDetector.onActiveDuration = { [weak self] duration in
            guard let self, !self.requiresWorkoutRecovery, var session = self.currentSession, session.isActive else { return }
            let cycles = session.repRecords.compactMap { self.automaticBenchCycles[$0.id] }
            // A manually added rep has no measured start. Removed false positives
            // must not keep contributing time after the next analysis update.
            session.activeDuration = duration != nil && cycles.count == session.totalReps ? ActionTiming.total(cycles.map {
                ActionTiming.Interval(start: $0.start, end: $0.end)
            }) : nil
            self.updateCurrentSession(session)
        }
    }

    func applyBenchAnalysis(_ result: BenchAnalysis) {
        guard !requiresWorkoutRecovery, var session = currentSession, session.isActive, session.exerciseType == .benchPress else { return }
        if result.status == "insufficient_data" {
            reportCountingFailure(String(localized: "采样中断，请手动核对"), sampling: true)
            return
        }
        // A one-rep set may have a valid live completion while V8 still needs a
        // second cycle to qualify a bout. Unknown is not a zero-count correction.
        guard result.count != nil else { return }
        let message = String(localized: "估计中 · 结束时核准")
        if !countingFailed, countingMessage != message { countingMessage = message }
        var activeIDs: Set<UUID> = []
        let anchor = sensorWallAnchor
        for cycle in result.cycles {
            let match = automaticBenchCycles.lazy.filter {
                !activeIDs.contains($0.key) && abs($0.value.turn - cycle.turn) < 0.75
            }.min { abs($0.value.turn - cycle.turn) < abs($1.value.turn - cycle.turn) }
            let id = match?.key ?? UUID()
            automaticBenchCycles[id] = cycle
            activeIDs.insert(id)
            // Keep manual additions, manual removals, and each existing rep's weight.
            if !removedBenchIDs.contains(id) {
                let date = Date(timeIntervalSince1970: anchor + cycle.end)
                if let index = session.repRecords.firstIndex(where: { $0.id == id }) {
                    session.repRecords[index] = RepRecord(id: id, timestamp: date, weight: session.repRecords[index].weight)
                    session.repRecords[index].startedAt = Date(timeIntervalSince1970: anchor + cycle.start)
                } else {
                    var rep = RepRecord(id: id, timestamp: date, weight: session.weight)
                    rep.startedAt = Date(timeIntervalSince1970: anchor + cycle.start)
                    session.repRecords.append(rep)
                }
            }
        }
        session.repRecords.removeAll { automaticBenchCycles[$0.id] != nil && !activeIDs.contains($0.id) }
        session.repRecords.sort { $0.timestamp < $1.timestamp }
        updateCurrentSession(session)
    }
    
    private func setupHealthKit() {
        // 如果启用了 HealthKit 同步，请求权限
        if settings.healthKitSyncEnabled {
            Task {
                await healthKitManager.requestAuthorization()
            }
        }
    }
    
    // MARK: - 首次启动检测
    private func checkFirstLaunch() {
        isFirstLaunch = userDefaults.object(forKey: firstLaunchKey) == nil
        if isFirstLaunch {
            userDefaults.set(false, forKey: firstLaunchKey)
        }
    }
    
    func completeFirstLaunch() {
        isFirstLaunch = false
    }
    
    // MARK: - 数据持久化
    private func loadData() {
        if FileManager.default.fileExists(atPath: historyURL.path) {
            do { try loadHistory(Data(contentsOf: historyURL)) }
            catch { historyReadFailed = true; saveError = String(localized: "训练记录读取失败，请重新打开 App") }
        } else if let historyData = userDefaults.data(forKey: historyKey) {
            do { try loadHistory(historyData) }
            catch { historyReadFailed = true; saveError = String(localized: "训练记录读取失败，请重新打开 App") }
        }

        // 加载设置
        if let settingsData = userDefaults.data(forKey: settingsKey),
           let loadedSettings = try? JSONDecoder().decode(AppSettings.self, from: settingsData) {
            settings = loadedSettings
        }
    }
    
    private func loadHistory(_ data: Data) throws {
        workoutHistory = try JSONDecoder().decode([WorkoutHistory].self, from: data)
        encodedHistory = data
    }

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

    func saveSettings() {
        if let settingsData = try? JSONEncoder().encode(settings) {
            userDefaults.set(settingsData, forKey: settingsKey)
        }
    }

    private func loadCurrentWorkout() {
        do {
            guard let draft = try draftStore.load() else { return }
            // History commits first. A stale checkpoint after a cleanup failure
            // must never restore a second copy of an already-saved workout.
            if workoutHistory.contains(where: { $0.id == draft.session.id }) {
                try draftStore.clear()
                return
            }
            var session = draft.session
            canResumeRecoveredWorkout = session.endTime == nil
            session.pauseForRecovery(at: draft.checkpoint)
            currentSession = session
            requiresWorkoutRecovery = true
        } catch {
            requiresDraftRecovery = true
            saveError = String(localized: "未完成训练读取失败")
        }
    }

    func retryWorkoutDraft() {
        guard requiresDraftRecovery else { return }
        requiresDraftRecovery = false
        saveError = nil
        loadCurrentWorkout()
    }

    func resetUnreadableWorkoutDraft() {
        guard requiresDraftRecovery else { return }
        do {
            try draftStore.preserveForRecovery()
            checkpointedSession = nil
            draftWriteFailed = false
            requiresDraftRecovery = false
            saveError = nil
        } catch {
            saveError = String(localized: "原文件保留失败，请重试")
        }
    }

    private func matchesCheckpoint(_ session: WorkoutSession) -> Bool {
        guard !draftWriteFailed, let saved = checkpointedSession,
           saved.id == session.id, saved.exerciseType == session.exerciseType,
           saved.startTime == session.startTime, saved.endTime == session.endTime,
           saved.weight == session.weight, saved.activeDuration == session.activeDuration,
           saved.durationBeforeResume == session.durationBeforeResume, saved.resumedAt == session.resumedAt,
           saved.wholeDraft == session.wholeDraft,
           saved.repRecords.count == session.repRecords.count,
           zip(saved.repRecords, session.repRecords).allSatisfy({ pair in
               pair.0.id == pair.1.id && pair.0.timestamp == pair.1.timestamp && pair.0.weight == pair.1.weight && pair.0.startedAt == pair.1.startedAt
           }) else { return false }
        return true

    }

    @discardableResult
    func checkpoint(_ session: WorkoutSession) -> Bool {
        if matchesCheckpoint(session) { return true }
        let trace = isSavingWorkout ? WorkoutSaveDiagnostics.shared.begin("draft.persist") : nil
        var traceError: Error?
        defer { trace?.end(outcome: traceError == nil ? "ok" : "error", error: traceError) }
        do {
            try draftStore.save(session)
            checkpointedSession = session
            draftWriteFailed = false
            return true
        } catch {
            traceError = error
            if !draftWriteFailed {
                saveError = String(localized: "训练备份失败，请保持 App 打开并重试保存")
                WKInterfaceDevice.current().play(.failure)
            }
            draftWriteFailed = true
            return false
        }
    }

    func updateCurrentSession(_ session: WorkoutSession) {
        // Prefix replays frequently repeat the same stable result.
        guard !matchesCheckpoint(session) else { return }
        // Keep the newest repetitions in memory even when storage is full.
        currentSession = session
        checkpoint(session)
    }

    func updateCurrentWeight(_ weight: Double) {
        guard !isSavingWorkout, !wholeWorkoutEndedAfterIdle, !requiresWorkoutRecovery,
              WorkoutWeight.range.contains(weight), var session = currentSession, session.isActive,
              session.exerciseType.equipment != .bodyweight else { return }
        session.weight = weight
        updateCurrentSession(session)
    }

    func resumeRecoveredWorkout() {
        guard !isSavingWorkout else { return }
        guard requiresWorkoutRecovery, canResumeRecoveredWorkout, var session = currentSession else { return }
        let resumedAt = Date()
        if var draft = session.wholeDraft {
            draft.completedSets += WorkoutReport.group(session.repRecords, exercise: session.exerciseType)
            draft.pauses.append(.init(startedAt: draft.pausedAt ?? session.endTime ?? resumedAt, endedAt: resumedAt))
            draft.pausedAt = nil; draft.metricsInterrupted = true
            draft.segmentStartedAt = resumedAt; draft.segmentID = UUID()
            session.wholeDraft = draft; session.repRecords = []
        }
        session.resume(at: resumedAt)
        guard checkpoint(session) else { return }
        currentSession = session
        requiresWorkoutRecovery = false
        canResumeRecoveredWorkout = false
        samplingInterrupted = false
        countingFailed = false
        countingMessage = session.exerciseType.initialCountingMessage
        automaticBenchCycles = [:]; automaticSquatCycles = [:]; removedBenchIDs = []
        // Previous raw samples are unavailable after a restart. A resumed set
        // must not offer a partial recording as feedback for the full workout.
        diagnostics = nil
        if session.wholeDraft == nil { startHKWorkoutSession(exerciseType: session.exerciseType) }
        else {
            startWholeIdleMonitor()
            wholeWorkoutError = String(localized: "训练已恢复，健康数据从现在继续")
            isSavingWorkout = true
            Task { @MainActor in
                defer { isSavingWorkout = false }
                observeLiveHealth()
                if settings.healthKitSyncEnabled {
                    do {
                        try await healthKitManager.liveWorkout.begin(id: session.id, startDate: resumedAt)
                        if var active = currentSession, active.id == session.id {
                            active.wholeDraft?.healthSessionStarted = true; updateCurrentSession(active)
                        }
                    } catch { wholeWorkoutError = error.localizedDescription }
                }
            }
        }
        sensorWallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
        motionDetector.configureForExercise(session.exerciseType)
        motionDetector.startDetection()
    }

    func discardRecoveredWorkout() {
        guard requiresWorkoutRecovery else { return }
        resetCurrentWorkout()
    }

    func reportCountingFailure(_ message: String, sampling: Bool = false) {
        guard currentSession != nil, !sampling || !countingFailed || samplingInterrupted else { return }
        samplingInterrupted = sampling
        countingMessage = message
        if !countingFailed { WKInterfaceDevice.current().play(.failure) }
        countingFailed = true
    }

    // MARK: - 锻炼会话管理
    func startWorkout(exerciseType: ExerciseType, weight: Double = 0.0, whole: Bool = false) {
        guard currentSession == nil else { return }
        guard !requiresDraftRecovery else {
            saveError = String(localized: "未完成训练读取失败")
            return
        }
        guard WorkoutWeight.range.contains(weight) else { return }
        wholeWorkoutEndedAfterIdle = false
        completedWorkout = nil; saveError = nil; countingFailed = false; samplingInterrupted = false
        automaticBenchCycles = [:]; automaticSquatCycles = [:]; removedBenchIDs = []
        countingMessage = exerciseType.initialCountingMessage
        if exerciseType == .deadlift { WKInterfaceDevice.current().play(.click) }
        var session = WorkoutSession(
            exerciseType: exerciseType,
            startTime: Date(),
            weight: weight
        )
        if whole { session.wholeDraft = WholeWorkoutDraft(id: session.id, startedAt: session.startTime, segmentID: UUID()) }
        guard checkpoint(session) else { return }
        currentSession = session
        
        let diagnostics = WorkoutDiagnostics()
        self.diagnostics = diagnostics
        motionDetector.onRawAcceleration = { diagnostics.raw.append($0) }
        motionDetector.onRawDeviceMotion = { diagnostics.raw.appendMotion($0) }
        motionDetector.onRawBenchAnalysis = { diagnostics.raw.setBenchAnalysis($0) }
        motionDetector.onRawRepDetected = { diagnostics.raw.markRep(at: $0) }

        // 创建 HealthKit 运动会话
        if !whole { startHKWorkoutSession(exerciseType: exerciseType) }
        
        // 自动开始运动检测
        sensorWallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
        motionDetector.configureForExercise(exerciseType)
        motionDetector.startDetection()
    }
    
    func addRep() {
        guard !isSavingWorkout, !isWholeWorkoutPaused, !wholeWorkoutEndedAfterIdle else { return }
        recordDetectedRep()
    }

    private func recordDetectedRep() {
        guard !requiresWorkoutRecovery, var session = currentSession, session.isActive else { return }
        session.addRep()
        session.activeDuration = nil
        updateCurrentSession(session)
    }
    
    func removeRep() {
        guard !isSavingWorkout, !isWholeWorkoutPaused, !wholeWorkoutEndedAfterIdle,
              !requiresWorkoutRecovery, var session = currentSession, session.isActive else { return }
        if let id = session.repRecords.last?.id, automaticBenchCycles[id] != nil { removedBenchIDs.insert(id) }
        session.removeRep()
        session.activeDuration = nil
        if session.exerciseType == .squat || session.exerciseType == .bulgarianSplitSquat { session.activeDuration = squatDuration(for: session) }
        if session.exerciseType.usesUpperBodyDetector {
            session.activeDuration = measuredDuration(for: session)
        }
        updateCurrentSession(session)
    }

    private func squatDuration(for session: WorkoutSession) -> TimeInterval? {
        let cycles = session.repRecords.compactMap { automaticSquatCycles[$0.id] }
        guard !cycles.isEmpty, cycles.count == session.totalReps else { return nil }
        return ActionTiming.total(cycles.map { ActionTiming.Interval(start: $0.start, end: $0.end) })
    }

    private func measuredDuration(for session: WorkoutSession) -> TimeInterval? {
        guard !session.repRecords.isEmpty, session.repRecords.allSatisfy({ $0.startedAt != nil }) else { return nil }
        return ActionTiming.total(session.repRecords.map {
            ActionTiming.Interval(start: $0.startedAt!.timeIntervalSince1970, end: $0.timestamp.timeIntervalSince1970)
        })
    }
    
    @discardableResult
    @MainActor
    func endWorkout() async -> Bool {
        if isWholeWorkout { return await finishWholeWorkout() }
        guard !isSavingWorkout, !historyReadFailed else { return false }
        isFinishingWorkout = true
        isSavingWorkout = true
        let trace = WorkoutSaveDiagnostics.shared.begin("workout.legacy_save")
        defer {
            isFinishingWorkout = false
            isSavingWorkout = false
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
            workoutHistory = next
            saveError = warning
        } catch {
            saveError = String(localized: "保存失败，训练仍在本页，请重试")
            WKInterfaceDevice.current().play(.failure)
            return false
        }
        self.diagnostics = nil
        motionDetector.onRawAcceleration = nil; motionDetector.onRawDeviceMotion = nil
        motionDetector.onRawBenchAnalysis = nil; motionDetector.onRawRepDetected = nil
        currentSession = nil
        checkpointedSession = nil
        requiresWorkoutRecovery = false
        canResumeRecoveredWorkout = false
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

    func resetCurrentWorkout() {
        guard !isSavingWorkout else { return }
        pendingWorkoutWeight = nil
        motionDetector.stopDetection()
        _ = discardCurrentWorkout()
    }

    func discardCurrentWorkout() -> Bool {
        do { try draftStore.clear() }
        catch {
            saveError = String(localized: "未能放弃训练，请重试")
            return false
        }
        endHKWorkoutSession()
        wholeIdleTask?.cancel(); wholeIdleTask = nil
        wholeWorkoutIdlePrompt = false
        wholeWorkoutEndedAfterIdle = false
        let discardedID = currentSession?.id
        if isWholeWorkout, let discardedID {
            removeWholeWorkoutSamples([discardedID], failure: String(localized: "训练已放弃，采样清理失败"))
        }
        Task { @MainActor in if let discardedID { healthKitManager.liveWorkout.discard(id: discardedID) } }
        diagnostics = nil
        motionDetector.onRawAcceleration = nil; motionDetector.onRawDeviceMotion = nil
        motionDetector.onRawBenchAnalysis = nil; motionDetector.onRawRepDetected = nil
        currentSession = nil
        checkpointedSession = nil
        requiresWorkoutRecovery = false
        canResumeRecoveredWorkout = false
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
        workoutHistory = next
        try? feedbackArchive.remove(item.id)
        removeWholeWorkoutSamples([item.id], failure: String(localized: "记录已删除，时间轴清理失败"))
        do { try timelineArchive.remove(item.id) }
        catch { saveError = String(localized: "记录已删除，时间轴清理失败") }
    }
    
    func clearAllHistory() {
        guard !isSavingWorkout else { return }
        guard persistHistory([]) else { return }
        let ids = workoutHistory.map(\.id)
        workoutHistory = []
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

    // MARK: - 设置管理
    func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        saveSettings()
        
        // 如果启用了 HealthKit 同步，请求权限
        if settings.healthKitSyncEnabled {
            Task {
                await healthKitManager.requestAuthorization()
            }
        }
    }
    
    // MARK: - 获取指定周的日期信息
    func getWeekInfo(for weekStartDate: Date) -> (startDate: Date, endDate: Date, title: String) {
        let calendar = Calendar.current
        
        let interval = WatchWorkoutWeek.interval(containing: weekStartDate, calendar: calendar)
        let weekStart = interval.start
        let weekEnd = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        
        let formatter = DateFormatter()
        // 根据系统语言设置日期格式
        if Locale.current.language.languageCode?.identifier == "zh" {
            formatter.dateFormat = "M月d日"
        } else {
            formatter.dateFormat = "M/d"
        }
        
        let title = "\(formatter.string(from: weekStart)) - \(formatter.string(from: weekEnd))"
        
        return (startDate: weekStart, endDate: weekEnd, title: title)
    }
    
}
