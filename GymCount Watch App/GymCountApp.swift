//
//  GymCountApp.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import WatchKit
import HealthKit

#if DEBUG || GYMCOUNT_CAPTURE
final class GymCountWatchDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        // A normal workout launch waits for the phone's exercise selection over WCSession.
        #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
        guard workoutConfiguration.activityType == .traditionalStrengthTraining,
              workoutConfiguration.locationType == .indoor else { return }
        Task { @MainActor in
            guard DataManager.shared.currentSession == nil, !CollectionStore.shared.recording,
                  CollectionStore.shared.draft == nil else { return }
            WatchCaptureLink.shared.showCapturePage()
        }
        #endif
    }
}
#endif

@main
struct GymCount_Watch_AppApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var dataManager = DataManager.shared
    @StateObject private var notificationManager = NotificationManager.shared
    #if DEBUG || GYMCOUNT_CAPTURE
    // The companion Release build also uses this object for normal workout sync.
    @StateObject private var captureLink = WatchCaptureLink.shared
    #endif
    #if DEBUG || GYMCOUNT_CAPTURE
    @WKApplicationDelegateAdaptor(GymCountWatchDelegate.self) private var watchDelegate
    #endif
    
    init() {
        // 注册快捷指令
        GymCountShortcutsProvider.updateAppShortcutParameters()
    }
    
    var body: some Scene {
        WindowGroup {
            Group {
            #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
            if captureLink.showingCapture {
                NavigationStack { CollectionView(onClose: { captureLink.showingCapture = false }) }
            } else {
                mainContent
            }
            #else
            mainContent
            #endif
            }
            .modifier(WorkoutVoiceLaunch { exercise in
                try await StartWorkoutIntent.startOnWatch(exercise)
            })
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    notificationManager.scheduleDailyReminder()
                    Task { await dataManager.checkWholeWorkoutIdle() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                notificationManager.scheduleDailyReminder()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                notificationManager.scheduleDailyReminder()
            }
            #if DEBUG || GYMCOUNT_CAPTURE
            .onAppear { _ = captureLink }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { captureLink.syncWorkouts(retry: true) }
            }
            #endif
        }
        #if DEBUG || GYMCOUNT_CAPTURE
        .backgroundTask(.watchConnectivity) { await WatchCaptureLink.shared.receiveBackgroundUpdates() }
        #endif
    }

    private var mainContent: some View {
        Group {
            if let request = dataManager.pendingWorkoutWeight {
                WeightInputView(equipment: request.exercise.equipment, value: nil,
                                actionTitle: request.sessionID == nil ? String(localized: "开始训练") : String(localized: "切换动作"),
                                onCancel: { dataManager.cancelWorkoutWeight(request) }) { weight in
                    Task { await dataManager.confirmWorkoutWeight(request, value: weight) }
                }
                .id(request.id)
            } else if dataManager.isFirstLaunch {
                SplashView()
                    .environmentObject(dataManager)
                    .environmentObject(notificationManager)
                    .onAppear {
                        // 应用启动时请求通知权限
                        Task {
                            await requestInitialPermissions()
                        }
                    }
            } else {
                ContentView()
                    .environmentObject(dataManager)
                    .environmentObject(notificationManager)
                    .onAppear {
                        // 应用启动时请求通知权限
                        Task {
                            await requestInitialPermissions()
                        }
                    }
            }
            }
    }
    
    // MARK: - 请求初始权限
    private func requestInitialPermissions() async {
        print("🔔 开始请求初始权限...")
        
        if notificationManager.dailyReminderEnabled {
            _ = await notificationManager.requestNotificationPermission()
        }
        notificationManager.scheduleDailyReminder()
        
        // 请求 HealthKit 权限（如果启用）
        if dataManager.settings.healthKitSyncEnabled {
            print("🔔 开始请求 HealthKit 权限...")
            await dataManager.requestHealthKitPermission()
        }
        
        print("🔔 初始权限请求完成")
    }
}
