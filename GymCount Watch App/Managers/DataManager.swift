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

    func publishHistory(_ history: [WorkoutHistory]) { workoutHistory = history }

    func clearSessionAfterSave() {
        currentSession = nil; checkpointedSession = nil
        requiresWorkoutRecovery = false; canResumeRecoveredWorkout = false
    }

    func commitSavedWorkout(_ next: [WorkoutHistory]) {
        publishHistory(next)
        clearSessionAfterSave()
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
    let feedbackArchive = WorkoutFeedbackArchive(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WorkoutFeedback"))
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
