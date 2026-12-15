//
//  SettingsView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import HealthKit

struct SettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @EnvironmentObject var notificationManager: NotificationManager
    @Environment(\.presentationMode) var presentationMode
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var healthKitManager = HealthKitManager.shared
    @State private var tempSettings: AppSettings
    @State private var reminderEnabled: Bool
    @State private var reminderTime: Date
    @State private var healthKitStatus: HKAuthorizationStatus = .notDetermined
    @State private var showingHealthGuide = false
    @State private var showingNotificationGuide = false
    @State private var showingReminderError = false
    @State private var saving = false

    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "--"
    }
    var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "--"
    }

    init() {
        _tempSettings = State(initialValue: DataManager.shared.settings)
        _reminderEnabled = State(initialValue: NotificationManager.shared.dailyReminderEnabled)
        _reminderTime = State(initialValue: NotificationManager.shared.dailyReminderTime)
    }

    private var hasChanges: Bool {
        tempSettings != dataManager.settings || reminderEnabled != notificationManager.dailyReminderEnabled ||
        Calendar.current.dateComponents([.hour, .minute], from: reminderTime) !=
        Calendar.current.dateComponents([.hour, .minute], from: notificationManager.dailyReminderTime)
    }

    private var permissions: WatchPermissionStatus {
        WatchPermissionStatus(healthKitStatus: healthKitStatus, notificationStatus: notificationManager.authorizationStatus)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: GymStyle.spacing) {
                // MARK: 器械重量
                Section {
                    WeightRow(
                        label: ExerciseEquipment.barbell.weightEntryTitle,
                        value: tempSettings.configuredWeight(for: .barbell),
                        step: ExerciseEquipment.barbell.weightStep
                    ) { tempSettings.setWeight($0, for: .barbell) }
                    .accessibilityIdentifier("settings.barbell-weight")
                    WeightRow(
                        label: ExerciseEquipment.dumbbell.weightEntryTitle,
                        value: tempSettings.configuredWeight(for: .dumbbell),
                        step: ExerciseEquipment.dumbbell.weightStep
                    ) { tempSettings.setWeight($0, for: .dumbbell) }
                    .accessibilityIdentifier("settings.dumbbell-weight")
                }

                // MARK: 我的体重
                Section {
                    WeightRow(
                        label: NSLocalizedString("my_weight", comment: "我的体重"),
                        value: tempSettings.userBodyWeight,
                        step: 1.0,
                        minValue: 30,
                        maxValue: 200
                    ) { tempSettings.userBodyWeight = $0 }
                }

                // MARK: 运动圆环
                Section(header: sectionTitle(String(localized: "运动圆环"))) {
                    // 同步开关
                    Toggle(String(localized: "同步训练"), isOn: $tempSettings.healthKitSyncEnabled)
                        .font(GymStyle.body)
                        .toggleStyle(.switch)
                        .frame(minHeight: 44)
                        .accessibilityLabel(NSLocalizedString("sync_to_activity_rings", comment: "同步到运动圆环"))

                    if tempSettings.healthKitSyncEnabled {
                        // 自动同步
                        Toggle(NSLocalizedString("auto_sync", comment: "自动同步"), isOn: $tempSettings.autoSyncToHealthKit)
                            .font(GymStyle.body)
                            .toggleStyle(.switch)
                            .frame(minHeight: 44)

                        // 权限状态
                        StatusRow(
                            icon: permissions.healthKitStatusIcon,
                            iconColor: permissions.healthKitStatusColor,
                            label: NSLocalizedString("permission_status", comment: "权限状态"),
                            value: permissions.healthKitStatusText
                        )

                        // 立即同步
                        Button(action: {
                            Task { await dataManager.syncAllWorkoutsToHealthKit(enabled: tempSettings.healthKitSyncEnabled) }
                        }) {
                            Label(
                                NSLocalizedString("sync_all_records", comment: "立即同步所有记录"),
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            .font(GymStyle.body)
                            .foregroundStyle(GymStyle.accent)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .disabled(healthKitManager.isSyncing || dataManager.workoutHistory.isEmpty)
                        if let message = healthKitManager.syncMessage {
                            Text(message).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("settings.healthSyncResult")
                        }

                        // 请求权限
                        if healthKitStatus == .notDetermined {
                            Button(action: {
                                Task {
                                    await dataManager.requestHealthKitPermission()
                                    healthKitStatus = dataManager.getHealthKitAuthorizationStatus()
                                }
                            }) {
                                Label(
                                    NSLocalizedString("request_healthkit_permission", comment: "请求 HealthKit 权限"),
                                    systemImage: "lock.open"
                                )
                                .font(GymStyle.body)
                                .foregroundStyle(GymStyle.accent)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button { showingHealthGuide = true } label: {
                        Label(String(localized: "健康权限怎么开"), systemImage: "questionmark.circle")
                            .font(GymStyle.body)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain).foregroundStyle(GymStyle.accent)
                    .accessibilityIdentifier("settings.healthGuide")
                }

                // MARK: 通知
                Section(header: sectionTitle(NSLocalizedString("notification_section", comment: "通知设置"))) {
                    StatusRow(
                        icon: permissions.notificationStatusIcon,
                        iconColor: permissions.notificationStatusColor,
                        label: NSLocalizedString("notification_permission", comment: "通知权限"),
                        value: permissions.notificationStatusText
                    )

                    Toggle(String(localized: "每日提醒"), isOn: $reminderEnabled)
                        .font(GymStyle.body)
                        .toggleStyle(.switch)
                        .frame(minHeight: 44)
                    if reminderEnabled {
                        DatePicker(String(localized: "提醒时间"), selection: $reminderTime, displayedComponents: .hourAndMinute)
                        if let error = notificationManager.reminderError {
                            Text(error).font(GymStyle.detail).foregroundStyle(.orange)
                        }
                    }
                    if notificationManager.authorizationStatus == .denied {
                        Button(String(localized: "通知权限怎么开")) { showingNotificationGuide = true }
                            .font(GymStyle.body).foregroundStyle(GymStyle.accent)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).buttonStyle(.plain)
                    } else if !notificationManager.isAuthorized {
                        Button(action: {
                            Task { await notificationManager.requestNotificationPermission() }
                        }) {
                            Label(
                                NSLocalizedString("request_notification_permission", comment: "请求通知权限"),
                                systemImage: "bell.badge"
                            )
                            .font(GymStyle.body)
                            .foregroundStyle(GymStyle.accent)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }

                #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
                NavigationLink { WatchAdvancedSettingsView() } label: {
                    Label(String(localized: "高级"), systemImage: "gearshape.2")
                        .font(GymStyle.body).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain).accessibilityIdentifier("settings.advanced")
                #endif

                NavigationLink { HelpView() } label: {
                    Label(NSLocalizedString("help_title", comment: "使用帮助"), systemImage: "questionmark.circle")
                        .font(GymStyle.body).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain).accessibilityIdentifier("settings.help")

                NavigationLink {
                    WatchPrivacyView()
                } label: {
                    Label(String(localized: "隐私政策"), systemImage: "hand.raised")
                        .font(GymStyle.body).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain).accessibilityIdentifier("settings.privacy")

                // MARK: 应用信息
                Section {
                    HStack {
                        Text(NSLocalizedString("version", comment: "版本"))
                        Spacer()
                        Text("\(appVersion) (\(buildNumber))")
                    }
                    .font(GymStyle.detail).foregroundStyle(GymStyle.muted).padding(.vertical, 6)
                    .accessibilityIdentifier("settings.version")
                }
            }
            .gymPageContent()
            }
            .navigationBarBackButtonHidden(true)
            .gymPage()
            .gymNavigationTitle(String(localized: "设置"), back: { presentationMode.wrappedValue.dismiss() })
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if hasChanges {
                    Button(String(localized: "保存")) {
                        saving = true
                        Task { @MainActor in
                            let reminderChanged = reminderEnabled != notificationManager.dailyReminderEnabled ||
                                Calendar.current.dateComponents([.hour, .minute], from: reminderTime) !=
                                Calendar.current.dateComponents([.hour, .minute], from: notificationManager.dailyReminderTime)
                            if reminderChanged {
                                guard await notificationManager.updateDailyReminder(enabled: reminderEnabled, time: reminderTime) else {
                                    showingReminderError = true
                                    saving = false
                                    return
                                }
                            }
                            dataManager.updateSettings(tempSettings)
                            presentationMode.wrappedValue.dismiss()
                            saving = false
                        }
                    }
                    .buttonStyle(GymActionStyle(primary: true))
                    .disabled(saving)
                    .accessibilityIdentifier("settings.save")
                    .padding(.horizontal, GymStyle.inset)
                    .padding(.bottom, 4)
                    .background(Color.black)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)

        }
        .onAppear {
            healthKitStatus = dataManager.getHealthKitAuthorizationStatus()
            notificationManager.checkAuthorizationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                healthKitManager.refreshAuthorizationStatus()
                healthKitStatus = healthKitManager.authorizationStatus
                notificationManager.checkAuthorizationStatus()
                notificationManager.scheduleDailyReminder()
            }
        }
        .alert(String(localized: "通知权限"), isPresented: $showingNotificationGuide) {
            Button(String(localized: "完成"), role: .cancel) {}
        } message: {
            Text(String(localized: "在 iPhone 的 Watch App → 通知中，允许健身计数器通知。更改后回到这里。"))
        }
        .alert(String(localized: "每日提醒"), isPresented: $showingReminderError) {
            Button(String(localized: "完成"), role: .cancel) {}
        } message: {
            Text(notificationManager.reminderError ?? String(localized: "提醒未能保存，请重试"))
        }
        .sheet(isPresented: $showingHealthGuide) {
            NavigationStack {
                ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(localized: "在手表本机操作")).font(GymStyle.body.bold())
                    Text(WatchHealthPermissionGuide.path)
                    Text(WatchHealthPermissionGuide.instruction)
                    Text(WatchHealthPermissionGuide.alternateName).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                    Text(String(localized: "开启后，回到设置点「立即同步所有记录」。")).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                }
                .padding(.horizontal, GymStyle.inset)
                .padding(.bottom, 12)
                }
            .gymPage().gymNavigationTitle(String(localized: "健康权限"), back: { showingHealthGuide = false }, fullHeightScroll: true)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
    }
}

#Preview {
    SettingsView()
        .environmentObject(DataManager.shared)
        .environmentObject(NotificationManager.shared)
}
