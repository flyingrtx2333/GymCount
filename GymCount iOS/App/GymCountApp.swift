import SwiftUI
#if GYMCOUNT_SYNC
import AppIntents
import HealthKit
import UIKit

final class GymCountPhoneDelegate: NSObject, UIApplicationDelegate {
    private let health = HKHealthStore()

    func applicationShouldRequestHealthAuthorization(_ application: UIApplication) {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        // Complete authorization requested by the companion Watch app.
        // The completion Boolean is not a grant; the Watch checks write status itself.
        health.handleAuthorizationForExtension { _, error in
            if error != nil { print("手表健康授权未完成，请重新请求权限") }
        }
    }
}
#endif

@main
struct GymCountPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: PhoneWorkoutStore
    @StateObject private var trainingPlans: TrainingPlanStore
    @StateObject private var journey: CompanionMemoryStore
    @StateObject private var trainingReminder: PhoneTrainingReminder
    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
    @StateObject private var weeklyBoard: WeeklyLeaderboard
    #endif
    private let trainingDefaults: UserDefaults
    private let companionSpeaker: CompanionSpeaker
    #if GYMCOUNT_SYNC
    @UIApplicationDelegateAdaptor(GymCountPhoneDelegate.self) private var appDelegate
    @State private var capture: PhoneCaptureStore
    #endif

    init() {
        var defaults = UserDefaults.standard
        var reminderID = "phone.training.rest"
        var watchArchiveURL: URL?
        #if GYMCOUNT_SYNC
        if ProcessInfo.processInfo.arguments.contains("--isolated-ui-test") {
            let storageID = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--ui-test-storage-id=") })?
                .replacingOccurrences(of: "--ui-test-storage-id=", with: "") ?? UUID().uuidString
            defaults = UserDefaults(suiteName: "GymCountUITest." + storageID)!
            if ProcessInfo.processInfo.arguments.contains("--reset-record-view-preferences") {
                for key in ["records.history", "records.time-chart", "records.trends"] { defaults.removeObject(forKey: key) }
            }
            reminderID += ".uitest." + storageID
            watchArchiveURL = FileManager.default.temporaryDirectory.appendingPathComponent("GymCountUITest/\(storageID)/watch-history.json")
        }
        #endif
        CompanionCharacter.migrateSelection(in: defaults)
        trainingDefaults = defaults
        let workoutStore = PhoneWorkoutStore(defaults: defaults, reminderID: reminderID, watchArchiveURL: watchArchiveURL)
        let plans = TrainingPlanStore(
            url: workoutStore.snapshotURL.deletingLastPathComponent().appendingPathComponent("training-plan-v1.json"))
        _trainingPlans = StateObject(wrappedValue: plans)
        #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
        _weeklyBoard = StateObject(wrappedValue: WeeklyLeaderboard(defaults: defaults, store: workoutStore))
        #endif
        _store = StateObject(wrappedValue: workoutStore)
        let reminders = PhoneTrainingReminder(defaults: defaults, prefix: reminderID + ".daily")
        reminders.planDays = { [weak plans, weak workoutStore] in
            guard let plans, let workoutStore else { return ([], []) }
            let now = Date(), calendar = TrainingPlanCalendar.local
            let records = workoutStore.history.filter { calendar.isDate($0.startTime, inSameDayAs: now) }
            let today = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
            return plans.schedule.reminderDays(today: today, now: now, calendar: calendar)
        }
        let partner = CompanionMemoryStore(
            url: workoutStore.snapshotURL.deletingLastPathComponent().appendingPathComponent("companion-v1.json"),
            visible: defaults.object(forKey: "training.companion.visible") as? Bool ?? true)
        _journey = StateObject(wrappedValue: partner)
        reminders.plannedMessage = {
            guard defaults.object(forKey: "training.companion.visible") as? Bool ?? true else { return nil }
            let role = defaults.string(forKey: CompanionCharacter.selectionKey).flatMap(CompanionCharacter.init(rawValue:))
            return (role ?? .defaultCharacter) == .xinglan ? String(localized: "星澜：今天有训练计划，我陪你。")
                : String(localized: "绯羽：搭档，今天的训练计划准备好啦！")
        }
        partner.didChange = { [weak workoutStore, weak partner, weak reminders] in
            guard let workoutStore else { return }
            partner?.update(records: workoutStore.history)
            reminders?.recordsChanged(durations: workoutStore.trainingDurations)
        }
        workoutStore.onTrainingHistoryChanged = { [weak workoutStore, weak partner, weak reminders] durations in
            if let workoutStore { partner?.update(records: workoutStore.history) }
            reminders?.recordsChanged(durations: durations)
        }
        partner.update(records: workoutStore.history)
        reminders.recordsChanged(durations: workoutStore.trainingDurations)
        _trainingReminder = StateObject(wrappedValue: reminders)
        #if GYMCOUNT_SYNC
        let captureStore = PhoneCaptureStore(workoutStore: workoutStore, defaults: defaults,
            activateConnectivity: !ProcessInfo.processInfo.arguments.contains("--isolated-ui-test"))
        reminders.shareExclusions = { [weak captureStore] in captureStore?.shareReminderExclusions($0) }
        captureStore.liveTraining.companionContext = { [weak partner] current, now in
            let calendar = TrainingPlanCalendar.local
            var context = CompanionTraining.Context(best: partner?.insights.bestSets[current.exercise]?[current.weight])
            guard calendar.isDate(current.startedAt, inSameDayAs: now),
                  let plan = plans.schedule.day(on: now, in: calendar),
                  plan.exercises.contains(where: { $0.exercise == current.exercise && $0.reps == current.repetitions+2 })
            else { return context }
            let records = workoutStore.history.filter { $0.id != current.id && calendar.isDate($0.startTime, inSameDayAs: now) }
            let day = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
            context.target = day.remainingTarget(plan, current: current)
            return context
        }
        captureStore.liveTraining.planMilestone = { previous, current, now in
            let calendar = TrainingPlanCalendar.local
            guard calendar.isDate(current.startedAt, inSameDayAs: now) else { return nil }
            let records = workoutStore.history.filter { $0.id != current.id && calendar.isDate($0.startTime, inSameDayAs: now) }
            let day = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
            if let plan = plans.schedule.day(on: now, in: calendar) {
                guard !plan.isRest else { return nil }
                return day.planMilestone(plan, previous: previous, current: current)
            }
            let remaining = Double(reminders.goalMinutes * 60) - (day.duration ?? 0)
            return remaining > (previous?.currentMovementDuration ?? 0) && (current.currentMovementDuration ?? 0) >= remaining ? .dailyGoal : nil
        }
        companionSpeaker = captureStore.liveTraining.companionSpeaker
        _capture = State(initialValue: captureStore)
        AppDependencyManager.shared.add(dependency: captureStore)
        GymCountShortcutsProvider.updateAppShortcutParameters()
        #else
        companionSpeaker = CompanionSpeaker(defaults: defaults)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            content
                #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
                .environmentObject(weeklyBoard)
                .task(id: weeklyBoard.week?.end) {
                    guard let end = weeklyBoard.week?.end, end > Date() else { return }
                    do {
                        try await Task.sleep(for: .seconds(end.timeIntervalSinceNow + 1))
                        weeklyBoard.refresh()
                    } catch {}
                }
                .task(id: store.historyRevision) { weeklyBoard.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { weeklyBoard.refresh() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in weeklyBoard.refresh() }
                #endif
                .environmentObject(store)
                .environmentObject(journey)
                .environment(\.companionSpeaker, companionSpeaker)
                .environmentObject(trainingPlans)
                .environmentObject(trainingReminder)
                .defaultAppStorage(trainingDefaults)
                .task { await store.enrichRetainedDurations() }
                .onChange(of: trainingPlans.schedule) { _, _ in
                    trainingReminder.recordsChanged(durations: store.trainingDurations)
                }
                .task {
                    await trainingReminder.refresh(
                        requestPermission: !ProcessInfo.processInfo.arguments.contains("--isolated-ui-test"))
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { refreshCalendar() }
                    else { companionSpeaker.stop() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                    refreshCalendar()
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    refreshCalendar()
                }
                #if GYMCOUNT_SYNC
                .environmentObject(capture)
                .modifier(WorkoutVoiceLaunch { exercise in
                    try await StartWorkoutIntent.startOnPhone(exercise, capture: capture)
                })
                #endif
        }
    }

    private func refreshCalendar() {
        journey.update(records: store.history)
        Task { await trainingReminder.refresh() }
    }

    private var content: PhoneContentView {
        #if GYMCOUNT_SYNC
        PhoneContentView(capture: capture)
        #else
        PhoneContentView()
        #endif
    }
}
