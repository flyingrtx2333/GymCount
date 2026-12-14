import Foundation
import HealthKit

// MARK: - HKWorkoutSessionDelegate
class WorkoutSessionDelegate: NSObject, HKWorkoutSessionDelegate {
    #if DEBUG || GYMCOUNT_CAPTURE
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        Task { @MainActor in WatchCaptureLink.shared.receiveMirrorRequests(data, from: workoutSession) }
    }
    #endif

    private weak var dataManager: DataManager?
    
    init(dataManager: DataManager) {
        self.dataManager = dataManager
    }
    
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        print("🔄 运动会话状态变化: \(fromState) -> \(toState)")
        
        switch toState {
        case .notStarted:
            print("📋 运动会话未开始")
        case .running:
            print("🏃‍♂️ 运动会话开始运行")
        case .ended:
            print("🏁 运动会话结束")
        case .paused:
            print("⏸️ 运动会话暂停")
        case .prepared:
            print("📋 运动会话准备就绪")
        case .stopped:
            print("🛑 运动会话停止")
        @unknown default:
            print("❓ 未知的运动会话状态: \(toState)")
        }
    }
    
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.dataManager?.reportCountingFailure(String(localized: "训练会话中断，请核对次数"))
        }
    }
}
