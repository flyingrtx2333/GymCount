import Foundation

// From the repository root, run via: ./scripts/check.sh fast
// Or directly with the macOS SDK:
// xcrun swiftc -D GYMCOUNT_SYNC -parse-as-library "GymCount Watch App"/{Models,WorkoutSession,WatchWorkoutDraft,AppSettings,WorkoutReport,WorkoutSync,WorkoutTimeline,WorkoutSensorArchives,LiveWorkoutState,LiveMotionPacket,TrainingActivity,ActionTiming}.swift \
//   "GymCount Watch App/Detectors"/{SquatAnalysis,BenchPressAnalysis}.swift "GymCount iOS/Features/Records"/{PhoneWorkoutModels,RecordFilter,RecordTrendMetrics,RecordEditorDraft,RecordBackup,PackedRecordBackup,PhoneWorkoutStore,PhoneWorkoutStore+BackupExport}.swift \
//   "GymCount iOS/Features/TrainingPlan/TrainingPlan.swift" scripts/verify-training-plan.swift -o /tmp/verify-training-plan && /tmp/verify-training-plan
@main
enum VerifyTrainingPlan {
    static let upper = PlannedTrainingDay(theme: .upper, exercises: [
        PlannedExercise(exercise: .benchPress, sets: 3, reps: 8),
        PlannedExercise(exercise: .dumbbellShoulderPress, sets: 3, reps: 10),
        PlannedExercise(exercise: .lateralRaise, sets: 2, reps: 12)
    ])

    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults(suiteName: root.lastPathComponent)!
        defer {
            defaults.removePersistentDomain(forName: root.lastPathComponent)
            try? FileManager.default.removeItem(at: root)
        }
        let calendar = TrainingPlanCalendar.local
        let now = Date()
        let weekday = calendar.component(.weekday, from: now)
        let plans = TrainingPlanStore(url: root.appendingPathComponent("training-plan-v1.json"))
        let records = PhoneWorkoutStore(defaults: defaults, reminderID: root.lastPathComponent,
                                       watchArchiveURL: root.appendingPathComponent("watch-history.json"))
        precondition(plans.error == nil && plans.adopt([weekday: upper], now: now))
        let start = max(calendar.startOfDay(for: now), now.addingTimeInterval(-240))
        let bench = (0..<5).map { _ in PhoneTrainingSet(exercise: .benchPress, weight: 20, reps: 8) }
        precondition(records.addRecord(date: start, sets: bench, duration: 180))
        let manualID = records.history[0].id
        // Unknown or varying load is still a measured group. Duplicate Watch delivery
        // must not turn that one group into two.
        let rep = WorkoutReport.Repetition(id: UUID(), completedAt: start.addingTimeInterval(1), weight: 10)
        let second = WorkoutReport.Repetition(id: UUID(), completedAt: start.addingTimeInterval(2), weight: 12)
        let set = WorkoutReport.SetRecord(id: UUID(), exercise: .dumbbellShoulderPress, repetitions: [rep, second])
        var report = WorkoutReport(startedAt: start, endedAt: start.addingTimeInterval(4), sets: [set])
        report.weightsRecorded = false
        let watch = WorkoutSync.Record(id: UUID(), date: start, exercise: set.exercise.rawValue, totalReps: 2,
                                       maxWeight: 12, duration: 4, workoutReport: report)
        try records.acceptWatchHistory([watch])
        try records.acceptWatchHistory([watch])
        func day() -> TrainingPlanActivity.Day { TrainingPlanActivity(records: records.history, now: now).day(on: now, in: calendar) }
        precondition(day().completed(upper) == 3 && day().duration == 180)
        precondition(upper.exercises.first { day().completed($0) < $0.sets }?.exercise == .dumbbellShoulderPress)
        let reopened = TrainingPlanStore(url: root.appendingPathComponent("training-plan-v1.json"))
        precondition(reopened.schedule.day(on: now, in: calendar) == upper)
        if CommandLine.arguments.count == 2 {
            let target = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for filename in ["training-plan-v1.json", "records-v3.json"] {
                try FileManager.default.copyItem(at: root.appendingPathComponent(filename), to: target.appendingPathComponent(filename))
            }
        }
        let oldSummary = WorkoutSync.Record(id: UUID(), date: start, exercise: ExerciseType.lateralRaise.rawValue,
                                            totalReps: 24, maxWeight: 5, duration: 45)
        try records.acceptWatchHistory([oldSummary])
        precondition(day().completed(upper) == 3)
        precondition(records.updateReportGrouping(id: watch.id, groups: [[rep.id], [second.id]]))
        precondition(day().completed(upper) == 3)
        let singleRepGoal = PlannedExercise(exercise: set.exercise, sets: 2, reps: 1)
        precondition(day().completed(singleRepGoal) == 2)
        let curls = PlannedExercise(exercise: .bicepCurl, sets: 2, reps: 10)
        for (counts, expected) in [([1, 1], 0), ([5, 5], 0), ([9, 10], 1), ([11, 10], 2)] {
            var entry = PhoneTrainingSession(startTime: start, exercise: .bicepCurl, weight: 5)
            entry.sets = counts.map { PhoneTrainingSet(exercise: .bicepCurl, weight: 5, reps: $0) }
            let activity = TrainingPlanActivity(records: [entry], now: now)
            precondition(activity.day(on: now, in: calendar).completed(curls) == expected)
        }
        #if GYMCOUNT_SYNC
        let plan = PlannedTrainingDay(exercises: [curls])
        let prior = TrainingPlanActivity.Day(repsPerSet: [.bicepCurl: [1, 10]])
        let id = UUID()
        func live(_ reps: Int, _ phase: LiveWorkoutState.Phase = .training) -> LiveWorkoutState {
            LiveWorkoutState(id: id, startedAt: start, exercise: .bicepCurl, weight: 5, group: 2,
                             repetitions: reps, total: 1 + reps, activityAt: now, phase: phase,
                             closedPlanSets: ["bicep_curl": [1]])
        }
        precondition(prior.planMilestone(plan, previous: live(8), current: live(9)) == nil)
        precondition(prior.remainingTarget(plan, current: live(8)) == 10)
        var closed = live(8)
        closed.closedPlanSets = ["bicep_curl": [10]]
        precondition(prior.remainingTarget(plan, current: closed) == nil)
        closed.closedPlanSets = nil
        precondition(prior.remainingTarget(plan, current: closed) == nil)
        precondition(prior.planMilestone(plan, previous: live(9), current: live(10)) == .dailyGoal)
        precondition(prior.planMilestone(plan, previous: live(10), current: live(11)) == nil)
        precondition(TrainingPlanActivity.Day().planMilestone(plan, previous: live(9), current: live(10)) == .plannedSet)
        let mixed = PlannedTrainingDay(exercises: [curls, PlannedExercise(exercise: .squat, sets: 1, reps: 8)])
        precondition(prior.planMilestone(mixed, previous: live(9), current: live(10)) == .plannedExercise)
        let done = TrainingPlanActivity.Day(repsPerSet: [.bicepCurl: [10, 10]])
        precondition(done.planMilestone(mixed, previous: live(9), current: live(10)) == nil)
        let resting = live(10, .resting)
        let intervals: [(ExerciseType, Int)] = [
            (.benchPress, 180), (.squat, 180), (.dumbbellShoulderPress, 120), (.bulgarianSplitSquat, 120),
            (.lateralRaise, 90), (.frontRaise, 90), (.bicepCurl, 90), (.hammerCurl, 90),
            (.crunch, 60), (.russianTwist, 60)
        ]
        precondition(Set(intervals.map(\.0)) == Set(ExerciseType.trainingOptions.filter(\.canStartWorkout)))
        for (exercise, seconds) in intervals {
            precondition(exercise.recommendedRestSeconds == seconds)
            var prior = LiveWorkoutState(id: resting.id, startedAt: now, exercise: exercise, weight: 0,
                group: 1, repetitions: 10, total: 10, activityAt: now, phase: .training)
            for (delay, stage) in [(15, RestAdvice.suggest), (seconds - 15, .prepare), (seconds, .ready)] {
                let date = now.addingTimeInterval(Double(delay))
                let before = RestAdvice.schedule(after: now, for: exercise, at: date.addingTimeInterval(-0.01))
                precondition(before.next == date && before.due != stage)
                let due = RestAdvice.schedule(after: now, for: exercise, at: date)
                precondition(due.due == stage)
                let current = LiveWorkoutState(id: prior.id, startedAt: now, exercise: exercise, weight: 0,
                    group: 1, repetitions: 10, total: 10, activityAt: now, phase: .resting, restAdvice: stage)
                let update = LiveWorkoutUpdate(sentAt: date.timeIntervalSince1970, state: current)
                let restored = LiveWorkoutUpdate.decode(update.message)?.state
                precondition(restored == current)
                precondition(LiveWorkoutCue.transition(from: prior, to: current) == .restAdvice(stage, seconds: seconds))
                precondition(LiveWorkoutCue.transition(from: current, to: current) == nil)
                prior = current
            }
        }
        var reminder = resting
        reminder.restReminderAt = now.addingTimeInterval(30)
        precondition(LiveWorkoutCue.transition(from: resting, to: reminder) == .continueAfterRest)
        precondition(LiveWorkoutCue.transition(from: reminder, to: reminder) == nil)
        precondition(LiveWorkoutCue.transition(from: reminder, to: live(10, .paused)) == .pause)
        for (seconds, expected) in [(60, LiveWorkoutCue.rest60), (90, .rest90), (120, .rest120)] {
            let previous = reminder
            reminder.restReminderAt = now.addingTimeInterval(Double(seconds))
            reminder.restReminderSeconds = seconds
            precondition(LiveWorkoutCue.transition(from: previous, to: reminder) == expected)
            precondition(LiveWorkoutCue.transition(from: reminder, to: reminder) == nil)
        }
        #endif
        precondition(!records.updateRecord(id: watch.id, date: start, sets: [], duration: nil, summaryReps: 1, summaryWeight: 12))
        precondition(!records.updateRecord(id: oldSummary.id, date: start, sets: [], duration: nil, summaryReps: 0, summaryWeight: 12))
        let corrected = [PhoneTrainingSet(id: rep.id, exercise: set.exercise, weight: 14, reps: 9),
                         PhoneTrainingSet(id: second.id, exercise: set.exercise, weight: 10, reps: 1)]
        precondition(records.updateRecord(id: watch.id, date: start, sets: corrected, duration: nil, summaryReps: nil, summaryWeight: nil))
        try records.acceptWatchHistory([watch])
        let revised = records.history.first { $0.id == watch.id }!
        let filter = RecordFilter(exercise: set.exercise)
        precondition(filter.includes(revised) && filter.reps(revised) == 10 && filter.weight(revised) == 14)
        precondition(revised.sourceWorkoutReport == report && revised.volume == 136 && revised.measuredSets == corrected)
        precondition(!records.updateReportGrouping(id: watch.id, groups: nil))
        precondition(day().completed(.init(exercise: set.exercise, sets: 2, reps: 8)) == 1)
        precondition(records.csv(records: [revised], sets: true, filter: filter).contains("\"1\",\"9\",\"14.0\""))
        let draft = RecordEditorDraft(recordID: watch.id, date: start, sets: revised.reportDrafts!)
        precondition(records.saveDraft(draft))
        let backupURL = try await records.exportBackup(trainingPlan: plans.backupData())
        defer { try? FileManager.default.removeItem(at: backupURL) }
        let beforeDelete = try await records.readBackup(backupURL)
        let restoredPlan = try JSONDecoder().decode(TrainingPlanSchedule.self, from: beforeDelete.backup.trainingPlan!)
        precondition(restoredPlan == plans.schedule)
        precondition(records.deleteRecords(ids: [watch.id]))
        let afterDelete = try await records.readBackup(backupURL)
        precondition(afterDelete.added == 0 && afterDelete.recoverable == 1)
        precondition(afterDelete.drafts == 0 && afterDelete.draftsIncludingDeleted == 1)
        try await records.mergeBackup(afterDelete)
        precondition(records.wasDeleted(watch.id) && !records.editorDrafts.contains(draft))
        try await records.mergeBackup(afterDelete, includeDeleted: true, previousPlan: plans.backupData())
        precondition(records.editorDrafts.contains(draft))
        precondition(!records.wasDeleted(watch.id) && records.history.contains(revised))
        precondition(records.restoreReportValues(id: watch.id))
        let restoredSource = records.history.first { $0.id == watch.id }!
        precondition(restoredSource.sourceWorkoutReport == report && restoredSource.setCorrections == nil && restoredSource.totalReps == 2)
        precondition(records.updateReportGrouping(id: watch.id, groups: nil))
        let complete = TrainingPlanActivity.Day(repsPerSet: [.benchPress: [8,8,8], .dumbbellShoulderPress: [10,10,10], .lateralRaise: [12,12]])
        let remindersForWeek = plans.schedule.reminderDays(today: complete, now: now, calendar: calendar)
        let today = TrainingReminderPlan.dayKey(now, calendar: calendar)
        let tomorrow = TrainingReminderPlan.dayKey(calendar.date(byAdding: .day, value: 1, to: now)!, calendar: calendar)
        precondition(remindersForWeek.skip.contains(today) && remindersForWeek.skip.contains(tomorrow))
        precondition(plans.schedule.reminderDays(today: day(), now: now, calendar: calendar).planned.contains(today))
        let scheduled = TrainingReminderPlan(dates: [], now: now, calendar: calendar, hour: 17, minute: 35,
                                             prefix: "test", skipping: remindersForWeek.skip)
        precondition(!scheduled.entries.isEmpty && scheduled.entries.allSatisfy {
            remindersForWeek.planned.contains(TrainingReminderPlan.dayKey($0.date, calendar: calendar))
                && calendar.component(.hour, from: $0.date) == 17 && calendar.component(.minute, from: $0.date) == 35
        })
        let reps = [RepRecord(id: UUID(), timestamp: start, weight: 0), RepRecord(id: UUID(), timestamp: start.addingTimeInterval(114), weight: 0)]
        precondition(WorkoutReport.group(reps, exercise: .russianTwist).count == 2)
        precondition(WorkoutReport.group(reps, exercise: .squat).count == 1)
        var partialReport = report
        partialReport.sets[0].repetitions[0].startedAt = start
        precondition(partialReport.activeDuration == nil && partialReport.measuredDuration == 1)
        precondition(ExerciseType.liveOptions.count == 10 && !ExerciseType.liveOptions.contains(.deadlift))
        precondition(day().completed(upper) == 3)
        precondition(records.deleteRecords(ids: [manualID]))
        precondition(day().completed(upper) == 0)

        var imported = PhoneTrainingSession(startTime: start, exercise: .benchPress, weight: 10)
        imported.sets = [PhoneTrainingSet(exercise: .benchPress, weight: 10, reps: 8, imported: true)]
        precondition(TrainingPlanActivity(records: [imported], now: now).day(on: now, in: calendar).completed(upper) == 0)
        var earlier = imported
        earlier.sets[0].imported = false
        earlier.startTime = calendar.date(byAdding: .day, value: -7, to: now)!
        var older = earlier
        older.startTime = calendar.date(byAdding: .day, value: -28, to: now)!
        let recentOnly = TrainingPlanActivity(records: [earlier, older], now: now, calendar: calendar,
                                              countingFrom: TrainingPlanCalendar.key(now, in: calendar))
        precondition(recentOnly.recent == [.benchPress: 1] && !recentOnly.day(on: earlier.startTime, in: calendar).hasRecords)
        let broken = root.appendingPathComponent("damaged.json")
        let original = Data("broken".utf8)
        try original.write(to: broken)
        let unreadable = TrainingPlanStore(url: broken)
        precondition(unreadable.error != nil && !unreadable.adopt([weekday: upper]))
        let preserved = try Data(contentsOf: broken)
        precondition(preserved == original)
        try verifySchedule()
        let core = TrainingPlanRecommendations.week(weekdays: [2], equipment: [.bodyweight], recent: [:])
        precondition(core[2]?.exercises.map(\.exercise) == [.crunch, .russianTwist])
        for gear in [[ExerciseEquipment.barbell], [.dumbbell], [.dumbbell, .barbell], [.bodyweight], [.bodyweight, .dumbbell]] {
            let selected = Set(gear)
            for weekdays in [Set([1]), [2, 5], [2, 4, 6], Set(1...7)] {
                let week = TrainingPlanRecommendations.week(weekdays: weekdays, equipment: selected, recent: [:])
                for level in TrainingVolume.allCases {
                    let adjusted = TrainingPlanRecommendations.week(weekdays: weekdays, equipment: selected, recent: [:], volume: level)
                    for (day, original) in week {
                        var expected = original
                        for i in expected.exercises.indices { expected.exercises[i].sets += level.rawValue }
                        precondition(adjusted[day] == expected && expected.isValid)
                    }
                }
                precondition(Set(week.keys) == weekdays)
                precondition(week.values.allSatisfy { !$0.isRest && $0.exercises.allSatisfy {
                    $0.exercise.canStartWorkout && selected.contains($0.exercise.equipment)
                } })
            }
        }
        let familiar = TrainingPlanRecommendations.week(weekdays: [2, 4, 6], equipment: [.dumbbell, .barbell], recent: [.frontRaise: 2])
        precondition(familiar[4]?.exercises.first?.exercise == .frontRaise)
        print("PASS: per-exercise caps, next movement, sync deduplication, corrected and historical records, plan persistence, local dates, weekly versions, exceptions and eligible recommendations")
    }

    static func verifySchedule() throws {
        var calendar = TrainingPlanCalendar.local
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let friday = TrainingPlanCalendar.date(for: 20260306, in: calendar)!
        let next = calendar.date(byAdding: .weekOfYear, value: 1, to: friday)!
        var schedule = TrainingPlanSchedule()
        schedule.adopt([6: upper], today: friday, in: calendar)
        precondition(schedule.day(on: friday.addingTimeInterval(-1), in: calendar) == nil)
        schedule.set(PlannedTrainingDay(), on: next, repeating: false, today: friday, in: calendar)
        precondition(schedule.day(on: friday, in: calendar) == upper)
        precondition(schedule.day(on: next, in: calendar)?.isRest == true)
        precondition(schedule.nextTraining(after: friday, in: calendar)?.0 == calendar.date(byAdding: .weekOfYear, value: 2, to: friday))
        let later = calendar.date(byAdding: .weekOfYear, value: 2, to: friday)!
        schedule.set(PlannedTrainingDay(), on: later, repeating: true, today: next, in: calendar)
        precondition(schedule.nextTraining(after: friday, in: calendar) == nil)
        schedule.adopt([2: upper], today: later, in: calendar)
        precondition(schedule.day(on: friday, in: calendar) == upper && schedule.day(on: next, in: calendar)?.isRest == true)
        precondition(TrainingPlanCalendar.week(of: next, in: calendar).map { calendar.component(.weekday, from: $0) } == [2, 3, 4, 5, 6, 7, 1])
        var other = calendar
        other.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        precondition(schedule.day(on: TrainingPlanCalendar.date(for: 20260306, in: other)!, in: other) == upper)
    }
}
