#if GYMCOUNT_SYNC
import ActivityKit
import OSLog
import UIKit

@MainActor
final class WorkoutLiveActivity {
    private typealias Session = Activity<WorkoutActivityAttributes>
    private typealias Content = ActivityContent<WorkoutActivityAttributes.ContentState>
    private enum Change {
        case beginMirror(Date)
        case endPendingMirror(Date)
        case show(UUID, Content, canStart: Bool)
        case end(UUID?)
    }

    private let defaults: UserDefaults
    private let presentedKey = "training.liveActivity.presentedWorkout"
    private let presentedStartKey = "training.liveActivity.presentedStart"
    private let logger = Logger(subsystem: "com.flyingrtx.GymCount", category: "WorkoutLiveActivity")
    private var queue: [Change] = []
    private var draining = false
    private var latest: Change?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private struct MirroredStart {
        let startedAt: Date
        let deadline: Date
        var id: UUID?
    }
    private var mirroredStart: MirroredStart?

    init(defaults: UserDefaults) { self.defaults = defaults }

    func receive(_ workout: LiveWorkoutState, at date: Date) {
        if workout.phase == .finished {
            end(workout.id)
            return
        }
        let state = WorkoutActivityAttributes.ContentState(workoutID: workout.id, startedAt: workout.startedAt,
            exercise: workout.exercise.recordName, exerciseIcon: workout.exercise.icon,
            group: workout.group, repetitions: workout.repetitions,
            status: workout.phase.title, symbol: workout.phase.activitySymbol)
        let content = ActivityContent(state: state, staleDate: date.addingTimeInterval(5 * 60))
        let change = Change.show(workout.id, content, canStart: workout.phase != .saving)
        latest = change
        enqueue(change)
    }

    func clear() {
        latest = nil
        mirroredStart = nil
        enqueue(.end(nil))
    }

    func end(_ id: UUID) {
        if case .show(let currentID, _, _) = latest, currentID == id { latest = nil }
        if mirroredStart?.id == id { mirrorEnded() }
        enqueue(.end(id))
    }

    func mirrorBegan(at start: Date, until deadline: Date) {
        mirroredStart = MirroredStart(startedAt: start, deadline: deadline)
        // Use HealthKit's one-time background permission before waiting for Watch radio delivery.
        enqueue(.beginMirror(start))
    }

    func bindMirroredWorkout(_ id: UUID) {
        guard mirroredStart != nil, mirroredStart?.id != id else { return }
        mirroredStart?.id = id
        if case .show(let currentID, _, _) = latest, currentID == id, let latest { enqueue(latest) }
    }

    func mirrorEnded() {
        if let start = mirroredStart?.startedAt { enqueue(.endPendingMirror(start)) }
        mirroredStart = nil
    }

    func connectionLost() {
        guard case .show(let id, let last, _) = latest else { return }
        let stale = ActivityContent(state: last.state, staleDate: .now)
        let change = Change.show(id, stale, canStart: false)
        latest = change
        enqueue(change)
    }

    func foregrounded() {
        if let latest { enqueue(latest) }
    }

    private func enqueue(_ change: Change) {
        // Coalesce successive snapshots of the same workout.
        // A finish or a workout switch must stay ordered even while ActivityKit awaits.
        if case .show(let next, _, _) = change, case .show(let last, _, _) = queue.last, last == next {
            queue[queue.count - 1] = change
        } else {
            queue.append(change)
        }
        guard !draining else { return }
        draining = true
        let app = UIApplication.shared
        if app.applicationState == .background {
            backgroundTask = app.beginBackgroundTask(withName: "WorkoutLiveActivity") { [weak self] in
                self?.releaseBackgroundTask()
            }
        }
        Task {
            defer {
                draining = false
                releaseBackgroundTask()
            }
            while !queue.isEmpty { await apply(queue.removeFirst()) }
        }
    }

    private func releaseBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func apply(_ change: Change) async {
        let activities = Session.activities
        switch change {
        case .beginMirror(let start):
            guard let mirror = mirroredStart, mirror.startedAt == start, mirror.deadline > .now,
                  activities.isEmpty, !alreadyPresented(start) else { return }
            let state = WorkoutActivityAttributes.ContentState(workoutID: nil, startedAt: start,
                exercise: String(localized: "训练"), exerciseIcon: nil, group: 0, repetitions: 0,
                status: String(localized: "等待手表更新"), symbol: "dumbbell.fill")
            request(Content(state: state, staleDate: .now.addingTimeInterval(60)))
        case .endPendingMirror(let start):
            for activity in activities where activity.content.state.workoutID == nil && abs(activity.content.state.startedAt.timeIntervalSince(start)) < 0.001 {
                await activity.end(nil, dismissalPolicy: .immediate)
                if alreadyPresented(start) { defaults.removeObject(forKey: presentedStartKey) }
            }
        case .end(let id):
            for activity in activities where id == nil || activity.content.state.workoutID == id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            // The other transport may still have a pre-finish snapshot for this ID.
            if id == nil {
                defaults.removeObject(forKey: presentedKey)
                defaults.removeObject(forKey: presentedStartKey)
            }
        case .show(let id, let content, let canStart):
            let mirror = mirroredStart.flatMap { $0.id == id ? $0 : nil }
            if let incoming = mirroredStart, incoming.id == nil,
               abs(incoming.startedAt.timeIntervalSince(content.state.startedAt)) >= 0.001,
               activities.contains(where: { $0.content.state.workoutID == nil }) { return }
            let current = activities.first { $0.content.state.workoutID == id } ?? activities.first { activity in
                let state = activity.content.state
                return mirror != nil || (state.workoutID == nil && abs(state.startedAt.timeIntervalSince(content.state.startedAt)) < 0.001)
            }
            for other in activities where other.id != current?.id {
                await other.end(nil, dismissalPolicy: .immediate)
            }
            if let current {
                if current.content.state != content.state || current.content.staleDate != content.staleDate {
                    await current.update(content)
                }
                if defaults.string(forKey: presentedKey) != id.uuidString {
                    defaults.set(id.uuidString, forKey: presentedKey)
                }
                return
            }
            // Once the user dismisses this workout, later reps must not bring it back.
            guard canStart, defaults.string(forKey: presentedKey) != id.uuidString,
                  !alreadyPresented(mirror?.startedAt ?? content.state.startedAt),
                  UIApplication.shared.applicationState != .background || (mirror?.deadline ?? .distantPast) > .now else { return }
            request(content)
        }
    }

    private func alreadyPresented(_ start: Date) -> Bool {
        guard let previous = defaults.object(forKey: presentedStartKey) as? Date else { return false }
        return abs(previous.timeIntervalSince(start)) < 0.001
    }

    private func request(_ content: Content) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Session.request(attributes: .init(), content: content, pushType: nil)
            defaults.set(content.state.startedAt, forKey: presentedStartKey)
            if let id = content.state.workoutID { defaults.set(id.uuidString, forKey: presentedKey) }
        } catch {
            logger.notice("Could not start workout Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }
}

extension LiveWorkoutState.Phase {
    var title: String {
        switch self {
        case .training: String(localized: "训练中")
        case .resting: String(localized: "组间休息")
        case .idle: String(localized: "久未检测到动作")
        case .paused: String(localized: "训练已暂停")
        case .review: String(localized: "请在手表上核对计数")
        case .saving: String(localized: "正在保存…")
        case .finished: String(localized: "训练结束")
        }
    }

    fileprivate var activitySymbol: String {
        switch self {
        case .training: "dumbbell.fill"
        case .resting, .idle: "timer"
        case .paused: "pause.fill"
        case .review: "applewatch"
        case .saving, .finished: "checkmark"
        }
    }
}
#endif
