import Foundation
import HealthKit

extension DataManager {
    // MARK: - HealthKit 集成方法
    @MainActor
    func syncWorkoutToHealthKit(_ workoutHistory: WorkoutHistory) async {
        guard settings.healthKitSyncEnabled else {
            print("❌ HealthKit 同步已禁用")
            return
        }
        
        // 刷新授权状态
        healthKitManager.refreshAuthorizationStatus()
        
        await healthKitManager.saveWorkoutToHealthKit(workoutHistory)
    }
    
    @MainActor
    func syncAllWorkoutsToHealthKit(enabled: Bool? = nil) async {
        guard enabled ?? settings.healthKitSyncEnabled else {
            print("❌ HealthKit 同步已禁用")
            return
        }
        
        // 刷新授权状态
        healthKitManager.refreshAuthorizationStatus()
        
        print("🔄 开始同步所有锻炼记录到 HealthKit...")
        await healthKitManager.syncWorkoutHistory(workoutHistory)
    }
    
    func requestHealthKitPermission() async {
        await healthKitManager.requestAuthorization()
    }
    
    func getHealthKitAuthorizationStatus() -> HKAuthorizationStatus {
        return healthKitManager.authorizationStatus
    }
    
    func isHealthKitAuthorized() -> Bool {
        return healthKitManager.isAuthorized
    }
    
    // MARK: - 每日鼓励消息生成
    func generateDailyEncouragementMessage() -> (title: String, message: String) {
        let calendar = Calendar.current
        let today = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        
        // 获取今日和昨日的运动数据
        let todayWorkouts = getWorkoutsForDate(today)
        let yesterdayWorkouts = getWorkoutsForDate(yesterday)
        
        let todayTotalReps = todayWorkouts.reduce(0) { $0 + $1.totalReps }
        let yesterdayTotalReps = yesterdayWorkouts.reduce(0) { $0 + $1.totalReps }
        
        if todayTotalReps > 0 {
            // 今天有运动
            let exerciseTypes = Set(todayWorkouts.map { $0.exerciseType.displayName })
            let exerciseTypeString = Array(exerciseTypes).joined(separator: "、")
            
            let difference = todayTotalReps - yesterdayTotalReps
            
            if difference > 0 {
                // 比昨天进步
                let title = NSLocalizedString("great_progress", comment: "很棒！")
                let message = String(format: NSLocalizedString("progress_message", comment: "今天完成了%d次%@，比昨天进步了%d个，继续努力！"), 
                                   todayTotalReps, exerciseTypeString, difference)
                return (title, message)
            } else if difference < 0 {
                // 比昨天略低
                let title = NSLocalizedString("keep_going", comment: "继续加油！")
                let message = String(format: NSLocalizedString("slight_decrease_message", comment: "今天完成了%d次%@，比昨天略低%d个，继续加油！"), 
                                   todayTotalReps, exerciseTypeString, abs(difference))
                return (title, message)
            } else {
                // 和昨天一样
                let title = NSLocalizedString("consistent_effort", comment: "坚持得很好！")
                let message = String(format: NSLocalizedString("consistent_message", comment: "今天完成了%d次%@，和昨天一样，坚持得很好！"), 
                                   todayTotalReps, exerciseTypeString)
                return (title, message)
            }
        } else {
            // 今天没有运动
            let title = NSLocalizedString("time_to_move", comment: "该运动了！")
            let message = NSLocalizedString("no_workout_today", comment: "今天还没运动，快来开始你的锻炼吧！")
            return (title, message)
        }
    }
    
    // MARK: - 获取指定日期的运动数据
    private func getWorkoutsForDate(_ date: Date) -> [WorkoutHistory] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? date
        
        return workoutHistory.filter { workout in
            workout.date >= startOfDay && workout.date < endOfDay
        }
    }
    
    // MARK: - 调试方法
    func debugHealthKitStatus() {
        healthKitManager.debugAuthorizationStatus()
    }
    
    // MARK: - Siri Intent 支持
    func canStartWorkout() -> Bool {
        return currentSession == nil && !requiresDraftRecovery && pendingWorkoutWeight == nil
    }
    
    func getCurrentWorkoutStatus() -> String {
        guard let session = currentSession else {
            return NSLocalizedString("no_active_workout", comment: "没有活跃的锻炼")
        }
        
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        let timeString = formatter.string(from: session.startTime)
        
        return String(format: NSLocalizedString("active_workout_status", comment: "正在记录 %@，已做 %d 次，开始时间 %@"), 
                     session.exerciseType.displayName, 
                     session.totalReps, 
                     timeString)
    }
    
    // MARK: - HealthKit 运动会话管理
    func startHKWorkoutSession(exerciseType: ExerciseType) {
        guard settings.healthKitSyncEnabled else { return }
        
        do {
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = exerciseType.hkWorkoutType
            configuration.locationType = .indoor
            
            hkSessionDelegate = WorkoutSessionDelegate(dataManager: self)
            hkWorkoutSession = try HKWorkoutSession(healthStore: healthKitManager.healthStore, configuration: configuration)
            hkWorkoutSession?.delegate = hkSessionDelegate
            
            hkWorkoutSession?.startActivity(with: Date())
            #if DEBUG || GYMCOUNT_CAPTURE
            if let session = hkWorkoutSession, let id = currentSession?.id {
                Task { @MainActor in WatchCaptureLink.shared.mirrorWorkout(session, id: id) }
            }
            #endif
            print("🏃‍♂️ 开始 HealthKit 运动会话")
        } catch {
            reportCountingFailure(String(localized: "训练会话启动失败，请保持 App 打开"))
        }
    }
    
    func endHKWorkoutSession() {
        guard let session = hkWorkoutSession else { return }
        
        session.end()
        hkWorkoutSession = nil
        hkSessionDelegate = nil
        print("🏁 结束 HealthKit 运动会话")
    }
}
