import Foundation
import Combine
import UserNotifications

@MainActor
final class PhoneTrainingReminder: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var enabled: Bool
    @Published private(set) var authorized = false
    @Published private(set) var updating = false
    @Published private(set) var error: TrainingReminderError?
    private let defaults: UserDefaults
    private let prefix: String
    private let scheduler = TrainingReminderScheduler()
    private var refreshCount = 0
    @Published private(set) var goalMinutes: Int
    private var durations: [Date: TimeInterval] = [:]
    var planDays: (() -> (skip: Set<String>, planned: Set<String>))?
    var companionReminder: (() -> CompanionReminder)?
    var shareExclusions: ((Set<String>) -> Void)?
    @Published private(set) var minuteOfDay: Int
    var reminderTime: Date {
        Calendar.current.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: .now) ?? .now
    }
    func setTime(_ date: Date) {
        let c = Calendar.current
        minuteOfDay = c.component(.hour, from: date) * 60 + c.component(.minute, from: date)
        defaults.set(minuteOfDay, forKey: "records.training-reminder.time")
        reschedule()
    }
    private func exclusions() -> (skip: Set<String>, planned: Set<String>) {
        var days = planDays?() ?? (skip: Set<String>(), planned: Set<String>())
        let today = TrainingReminderPlan.dayKey(.now)
        if !days.planned.contains(today),
           DailyTrainingGoal.completedDays(durations: durations, minutes: goalMinutes).contains(Calendar.current.startOfDay(for: .now)) {
            days.skip.insert(today)
        }
        return days
    }

    init(defaults: UserDefaults, prefix: String) {
        self.defaults = defaults
        self.prefix = prefix
        minuteOfDay = min(1439, max(0, defaults.object(forKey: "records.training-reminder.time") as? Int ?? 1200))
        enabled = defaults.object(forKey: "records.training-reminder.enabled") as? Bool ?? true
        goalMinutes = defaults.object(forKey: "records.training-goal.minutes") as? Int ?? 5
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func recordsChanged(durations: [Date: TimeInterval]) {
        self.durations = durations
        reschedule()
    }

    func setGoalMinutes(_ minutes: Int) {
        guard minutes != goalMinutes, (1...240).contains(minutes) else { return }
        goalMinutes = minutes
        defaults.set(minutes, forKey: "records.training-goal.minutes")
        reschedule()
    }

    private var skipToday: Bool {
        exclusions().skip.contains(TrainingReminderPlan.dayKey(.now)) || companionReminder?().fulfilledToday == true
    }

    private func reschedule() {
        if skipToday { scheduler.cancelToday(prefix: prefix) }
        Task { await refresh() }
    }

    func setEnabled(_ value: Bool) async {
        guard !updating else { return }
        enabled = value
        defaults.set(value, forKey: "records.training-reminder.enabled")
        await refresh(requestPermission: value)
    }

    func refresh(requestPermission: Bool = false) async {
        refreshCount += 1
        updating = true
        defer { refreshCount -= 1; updating = refreshCount > 0 }
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        if enabled && requestPermission && settings.authorizationStatus == .notDetermined {
            do { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
            catch { self.error = .scheduling; return }
            settings = await center.notificationSettings()
        }
        authorized = [.authorized, .provisional].contains(settings.authorizationStatus)
        do {
            var days = exclusions()
            shareExclusions?(days.skip)
            let partner = companionReminder?()
            if partner?.fulfilledToday == true { days.skip.insert(TrainingReminderPlan.dayKey(.now)) }
            try await scheduler.replace(dates: [], enabled: enabled, hour: minuteOfDay / 60, minute: minuteOfDay % 60,
                                        prefix: prefix, goalMinutes: goalMinutes, skipping: days.skip, planned: days.planned, replacements: partner?.replacements ?? [:])
            error = nil
        } catch { self.error = error as? TrainingReminderError ?? .scheduling }
        #if GYMCOUNT_SYNC
        if ProcessInfo.processInfo.arguments.contains("--isolated-ui-test"),
           ProcessInfo.processInfo.arguments.contains("--inspect-training-reminders") {
            let requests = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix + ".") }
            let observation: [String: Any] = ["enabled": enabled, "authorized": authorized,
                "error": error?.localizedDescription as Any? ?? NSNull(), "requests": requests.map {
                    ["id": $0.identifier, "body": $0.content.body,
                     "nextDate": ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()?.timeIntervalSince1970 as Any? ?? NSNull(),
                     "repeats": $0.trigger?.repeats ?? false] as [String: Any]
                }]
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            if let data = try? JSONSerialization.data(withJSONObject: observation, options: [.sortedKeys]) {
                try? data.write(to: folder.appendingPathComponent("reminder-\(enabled ? "enabled" : "disabled").json"), options: .atomic)
            }
        }
        #endif
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in
            let isTraining = notification.request.identifier.hasPrefix(prefix + ".")
            let suppressed = isTraining && (!enabled || skipToday)
            completionHandler(suppressed ? [] : [.banner, .sound])
        }
    }
}
