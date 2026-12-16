import Foundation

@main
enum VerifyCompanionJourney {
    @MainActor static func main() async throws {
        let calendar = TrainingPlanCalendar.local
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 21, hour: 10))!
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: now)! }
        func record(_ n: Int, _ reps: Int, weight: Double = 10) -> PhoneTrainingSession {
            let set = PhoneTrainingSet(exercise: .bicepCurl, weight: weight, reps: reps)
            return PhoneTrainingSession(startTime: day(n), endTime: day(n).addingTimeInterval(10),
                                        sets: [set], exercise: .bicepCurl, weight: weight, manualEntry: true)
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults(suiteName: root.lastPathComponent)!
        defer {
            defaults.removePersistentDomain(forName: root.lastPathComponent)
            try? FileManager.default.removeItem(at: root)
        }
        let file = root.appendingPathComponent("memory.json")
        let store = CompanionMemoryStore(url: file, visible: true, now: now)
        precondition(store.error == nil && store.memory.periods.count == 1)
        precondition(!store.arrange(now, now: now))
        precondition(store.arrange(day(1), now: now))
        precondition(store.arrange(day(2), now: now))
        precondition(store.arrange(nil, now: now))
        precondition(store.memory.appointments.days.isEmpty)
        precondition(store.arrange(day(1), now: now))
        precondition(store.arrange(day(6), now: day(2)))
        store.setVisible(false, now: day(3))
        store.setVisible(true, now: day(5))
        let backup = try store.backupData()
        let reload = CompanionMemoryStore(url: file, visible: true, now: day(6))
        precondition(reload.memory == store.memory)
        let old = record(-1, 7), first = record(0, 8), late = record(1, 9), hidden = record(4, 9)
        let recent = record(6, 10), zero = record(2, 0)
        func insights(_ records: [PhoneTrainingSession]) -> CompanionTrainingInsights {
            CompanionTrainingInsights(records: records, memory: store.memory, now: day(7), calendar: calendar)
        }
        let initial = insights([recent, first, old, zero, hidden, recent])
        precondition(initial.days == 2 && initial.journal.count == 2 && initial.fulfilled == [20260427])
        precondition(initial.journal.last?.progress?.previous == 7 && initial.journal.last?.milestone == 1)
        let all = insights([old, first, late, recent, hidden, record(1, 9), record(9, 1)])
        precondition(all.days == 3 && all.journal.count == 4 && all.journal.first?.milestone == 3)
        precondition(all.fulfilled == [20260422, 20260427] && all.journal.filter(\.met).count == 2)
        precondition(insights([first, record(1, 12, weight: 5)]).journal.first?.progress == nil)
        var mixed = late
        mixed.sets.append(PhoneTrainingSet(exercise: .bicepCurl, weight: 11, reps: 12))
        precondition(insights([first, mixed, recent]).journal.first?.progress == nil)
        precondition(insights([first, recent]).journal.first?.returnAfter == 6)
        let engine = CompanionDialogueEngine(memory: store.memory, insights: all, now: day(6))
        precondition(engine.greeting(.daily).scene == .milestone)
        for (elapsed, scene) in [(3, CompanionDialogueEngine.Scene.back), (7, .week), (14, .long)] {
            var returning = engine
            returning.now = day(6 + elapsed)
            precondition(returning.greeting(.plan).scene == scene)
        }
        for lang in ["en","zh-Hans","zh-Hant","ko"] {
            let path = "GymCount iOS/\(lang).lproj/Companion.strings"
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let lines = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
            for actor in CompanionCharacter.allCases {
                for scene in CompanionDialogueEngine.Scene.allCases {
                    let key = actor.rawValue + "." + scene.rawValue
                    let variants = lines[key]!.components(separatedBy: "|")
                    precondition(Set(variants).count == 5 && !variants.contains(""), key)
                    if scene == .progress {
                        precondition(variants.allSatisfy { $0.contains("{a}") && $0.contains("{b}") && $0.contains("{e}") })
                    }
                }
            }
        }
        let tomorrow = CompanionReminder(memory: store.memory, records: [old, first],
                                         character: .xinglan, now: day(6), calendar: calendar)
        precondition(!tomorrow.fulfilledToday && tomorrow.replacements.count == 1)
        let sameDay = CompanionReminder(memory: store.memory, records: [recent],
                                        character: .feiyu, now: day(6), calendar: calendar)
        precondition(sameDay.fulfilledToday && sameDay.replacements.isEmpty)
        var disabled = store.memory
        disabled.setVisible(false, at: day(5))
        let muted = CompanionReminder(memory: disabled, records: [recent], character: .feiyu, now: day(6))
        precondition(muted.replacements.isEmpty && !muted.fulfilledToday)
        var otherZone = calendar
        otherZone.timeZone = TimeZone(secondsFromGMT: -36000)!
        let moved = TrainingPlanCalendar.date(for: 20260427, in: otherZone)!
        precondition(TrainingPlanCalendar.key(moved, in: otherZone) == 20260427)
        let lateDay = calendar.date(bySettingHour: 23, minute: 58, second: 0, of: day(1))!
        var midnight = late
        midnight.startTime = lateDay
        midnight.endTime = lateDay.addingTimeInterval(360)
        precondition(insights([midnight]).fulfilled == [20260422])
        let milestoneRecords = (0..<365).map { record($0, 10) }
        var wholeYear = CompanionMemory()
        wholeYear.setVisible(true, at: now)
        let year = CompanionTrainingInsights(records: milestoneRecords, memory: wholeYear, now: day(366))
        precondition(Set(year.journal.compactMap(\.milestone)) == CompanionTrainingInsights.milestones)
        let records = PhoneWorkoutStore(defaults: defaults, reminderID: root.lastPathComponent,
                                        watchArchiveURL: root.appendingPathComponent("watch-history.json"))
        let watch = WorkoutSync.Record(id: late.id, date: late.startTime, exercise: ExerciseType.bicepCurl.rawValue,
                                       totalReps: 9, maxWeight: 10, duration: 45)
        try records.acceptWatchHistory([watch])
        try records.acceptWatchHistory([watch])
        precondition(insights(records.history).journal.count == 1 && insights(records.history).fulfilled == [20260422])
        precondition(records.deleteRecords(ids: [watch.id]) && insights(records.history).fulfilled.isEmpty)
        precondition(records.addRecord(date: first.startTime, sets: first.sets, duration: nil))
        let id = records.history[0].id
        precondition(records.updateRecord(id: id, date: day(1), sets: late.sets, duration: nil,
                                          summaryReps: nil, summaryWeight: nil))
        precondition(insights(records.history).fulfilled == [20260422])
        let export = try await records.exportBackup(companionMemory: backup)
        defer { try? FileManager.default.removeItem(at: export) }
        let preview = try await records.readBackup(export)
        precondition(preview.backup.companionMemory == backup)
        precondition(records.deleteRecords(ids: [id]))
        try await records.mergeBackup(preview, includeDeleted: true, previousCompanion: backup)
        try await records.mergeBackup(preview, includeDeleted: true, previousCompanion: backup)
        let before = try await records.exportBeforeRestore()
        defer { try? FileManager.default.removeItem(at: before) }
        let undo = try await records.readBackup(before)
        precondition(undo.backup.companionMemory == backup)
        precondition(insights(records.history).journal.count == 1 && insights(records.history).fulfilled == [20260422])

        let points = (1...10).map { i in
            WorkoutReport.Repetition(id: UUID(), completedAt: day(2).addingTimeInterval(Double(i)), weight: 10)
        }
        let set = WorkoutReport.SetRecord(id: UUID(), exercise: .bicepCurl, repetitions: points)
        let report = WorkoutReport(startedAt: day(2), endedAt: day(2).addingTimeInterval(15), sets: [set])
        let full = WorkoutSync.Record(id: UUID(), date: day(2), exercise: set.exercise.rawValue, totalReps: 10,
                                      maxWeight: 10, duration: 15, workoutReport: report)
        try records.acceptWatchHistory([full])
        var grouped = records.history.first { $0.id == full.id }!
        precondition(insights(records.history).journal.first?.progress?.previous == 9)
        let ids = points.map(\.id)
        grouped.reportGrouping = [Array(ids.prefix(5)), Array(ids.suffix(5))]
        let split = insights([late, grouped])
        precondition(split.journal.first?.progress == nil && split.latest[.bicepCurl]?.counts == [5, 5])
        grouped.reportGrouping = [ids]
        precondition(insights([late, grouped]).journal.first?.progress?.last == 10)
        let legacy = try JSONEncoder().encode(RecordBackup(snapshot: RecordSnapshot()))
        let oldBackup = try JSONDecoder().decode(RecordBackup.self, from: legacy)
        precondition(oldBackup.companionMemory == nil)
        precondition(store.personalize(" M ", encouragement: .quiet))
        try store.restore(backup, visible: true)
        precondition(store.memory == reload.memory)
        try Data("broken".utf8).write(to: file)
        let damaged = CompanionMemoryStore(url: file, visible: true)
        precondition(damaged.error != nil && !damaged.personalize("x", encouragement: .quiet))
        try backup.write(to: file)
        damaged.retry(visible: true)
        precondition(damaged.error == nil && damaged.memory == reload.memory)
        print("PASS memory, corrected history, delayed appointments, visibility, backup and recovery")
    }
}
