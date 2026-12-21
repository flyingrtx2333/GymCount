import Foundation

@main enum VerifyEquipmentWeights {
    @MainActor static func main() throws {
        checkJournalBests()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "GymCount.EquipmentWeights." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        func store(_ name: String) -> PhoneWorkoutStore {
            PhoneWorkoutStore(defaults: defaults, reminderID: suite,
                              watchArchiveURL: root.appendingPathComponent(name + "/watch.json"),
                              snapshotURL: root.appendingPathComponent(name + "/records.json"))
        }

        let legacy = Data(#"{"autoDetectionEnabled":false,"defaultWeight":72.5,"userBodyWeight":83,"healthKitSyncEnabled":false,"autoSyncToHealthKit":false}"#.utf8)
        let earliest = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"autoDetectionEnabled":false,"defaultWeight":35}"#.utf8))
        precondition(earliest.barbellWeight == 35 && !earliest.autoDetectionEnabled && earliest.dumbbellWeight == 0)
        precondition(earliest.healthKitSyncEnabled == AppSettings.shared.healthKitSyncEnabled && earliest.userBodyWeight == AppSettings.shared.userBodyWeight)
        var settings = try JSONDecoder().decode(AppSettings.self, from: legacy)
        precondition(settings.barbellWeight == 72.5 && settings.dumbbellWeight == 0)
        precondition(settings.userBodyWeight == 83 && !settings.healthKitSyncEnabled && !settings.autoSyncToHealthKit && !settings.autoDetectionEnabled)
        settings.dumbbellWeight = 8
        let encoded = try JSONEncoder().encode(settings)
        let legacyKeys = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        precondition(legacyKeys["defaultWeight"] as? Double == 72.5)
        let readBack = try JSONDecoder().decode(AppSettings.self, from: encoded)
        precondition(readBack == settings)
        for exercise in [ExerciseType.squat, .benchPress, .barbellRow, .deadlift, .overheadPress] {
            precondition(readBack.defaultWeight(for: exercise) == 72.5)
        }
        for exercise in [ExerciseType.lateralRaise, .bicepCurl, .hammerCurl, .dumbbellShoulderPress] {
            precondition(readBack.defaultWeight(for: exercise) == 8)
        }
        precondition(WorkoutWeight.range.contains(0) && WorkoutWeight.range.contains(500))
        for invalid in [-0.1, 500.1, .nan, .infinity] { precondition(!WorkoutWeight.range.contains(invalid)) }
        for id in ["en_US", "fr_FR", "zh_Hans_CN", "ko_KR"] {
            let locale = Locale(identifier: id)
            let value = 12.3456789
            precondition(WorkoutWeight.parse(WorkoutWeight.inputText(value, locale: locale), locale: locale) == value)
            precondition(WorkoutWeight.parse("12.5x", locale: locale) == nil)
        }

        let date = Date().addingTimeInterval(-120)
        let sets: [WorkoutReport.SetRecord] = [(ExerciseType.benchPress, 70.0), (.bicepCurl, 12.5), (.bicepCurl, 10.0)].enumerated().map { index, entry in
            .init(id: UUID(), exercise: entry.0, repetitions: [
                .init(id: UUID(), completedAt: date.addingTimeInterval(Double(index + 1)), weight: entry.1)
            ])
        }
        let report = WorkoutReport(startedAt: date, endedAt: date.addingTimeInterval(4), sets: sets)
        var legacySession = WorkoutSession(exerciseType: .benchPress, startTime: date, weight: 70)
        legacySession.wholeDraft = WholeWorkoutDraft(id: legacySession.id, startedAt: date, completedSets: sets)
        let checkpoint = WatchWorkoutDraftStore(url: root.appendingPathComponent("checkpoint.json"))
        try checkpoint.save(legacySession, at: report.endedAt)
        let recovered = try checkpoint.load()!.session
        precondition(recovered.weightForSwitch(to: .hammerCurl, settings: settings) == 10)
        precondition(recovered.weightForSwitch(to: .squat, settings: settings) == 70)

        let source = WorkoutSync.Record(id: UUID(), date: date, exercise: "bench_press", totalReps: 3,
                                        maxWeight: 70, duration: 4, totalWeight: 92.5, workoutReport: report)
        let phone = store("phone")
        try phone.acceptWatchHistory([source])
        try phone.acceptWatchHistory([source])
        precondition(phone.history.count == 1)
        precondition(phone.suggestedWeight(for: .benchPress) == 70 && phone.suggestedWeight(for: .bicepCurl) == 10)
        precondition(phone.suggestedWeight(for: .hammerCurl) == nil)
        precondition(phone.lastSets(for: .bicepCurl).map(\.weight) == [12.5, 10])
        let dumbbells = RecordFilter(tags: ExerciseTagFilter(equipment: .dumbbell))
        precondition(dumbbells.exerciseForNewRecord(lastExercise: .benchPress).equipment == .dumbbell)
        precondition(dumbbells.exerciseForNewRecord(lastExercise: .bicepCurl) == .bicepCurl)
        let stats = RecordTrainingInsights(records: phone.history, filter: dumbbells)
        precondition(stats.totalReps == 2 && stats.totalKnownVolume == 22.5)
        precondition(stats.maximumWeightBreakdown.map(\.weight) == [12.5])
        let csv = phone.csv(records: phone.history, sets: true, filter: dumbbells)
        precondition(csv.contains("\"12.5\"") && csv.contains("\"10.0\"") && !csv.contains("bench_press"))
        precondition(phone.addRecord(date: date.addingTimeInterval(-86400),
                                     sets: [.init(exercise: .bicepCurl, weight: 5, reps: 5)], duration: nil))
        precondition(phone.suggestedWeight(for: .bicepCurl) == 10)
        var unordered = try JSONDecoder().decode(RecordSnapshot.self, from: Data(contentsOf: phone.snapshotURL))
        unordered.history.reverse()
        try JSONEncoder().encode(unordered).write(to: phone.snapshotURL, options: .atomic)
        precondition(store("phone").suggestedWeight(for: .bicepCurl) == 10)
        let restored = store("restored")
        try restored.restore(restored.previewRestore(phone.backupData()))
        precondition(restored.suggestedWeight(for: .bicepCurl) == 10)
        precondition(restored.history.first?.sourceWorkoutReport == report)
        precondition(!restored.updateRecord(id: source.id, date: date, sets: [], duration: nil, summaryReps: 3, summaryWeight: 99))
        var changes = sets.compactMap(PhoneTrainingSet.init(uniformSet:))
        changes[0] = PhoneTrainingSet(id: sets[0].id, exercise: .benchPress, weight: 99, reps: 8)
        precondition(restored.updateRecord(id: source.id, date: date, sets: changes, duration: nil, summaryReps: nil, summaryWeight: nil))
        precondition(restored.suggestedWeight(for: .bicepCurl) == 10 && restored.suggestedWeight(for: .benchPress) == 99)
        precondition(restored.history.first?.sourceWorkoutReport == report)

        let rowStore = store("empty-row")
        let empty = WorkoutReport(startedAt: date, endedAt: date.addingTimeInterval(4), sets: [])
        let rowSource = WorkoutSync.Record(id: UUID(), date: date, exercise: ExerciseType.barbellRow.rawValue,
                                           totalReps: 0, maxWeight: 0, duration: empty.duration, workoutReport: empty)
        try rowStore.acceptWatchHistory([rowSource])
        let rowFilter = RecordFilter(exercise: .barbellRow)
        let initial = rowStore.history[0]
        precondition(initial.exercises == [.barbellRow] && !RecordFilter().includes(initial) && !rowFilter.includes(initial))
        precondition(RecordTrainingInsights(records: rowStore.history, filter: RecordFilter()).trainingDays == 0)
        precondition(rowStore.updateRecord(id: initial.id, date: date, sets: [], duration: nil, summaryReps: 4, summaryWeight: 30))
        try rowStore.acceptWatchHistory([rowSource])
        let savedRows = store("empty-row").history
        precondition(savedRows.count == 1 && savedRows[0].sourceWorkoutReport == empty && rowFilter.includes(savedRows[0]))
        precondition(savedRows[0].exercises == [.barbellRow] && !RecordFilter(exercise: .benchPress).includes(savedRows[0]))
        let rowStats = RecordTrainingInsights(records: savedRows, filter: rowFilter)
        precondition(rowStats.totalReps == 4 && rowStats.maximumWeightBreakdown.first?.weight == 30)
        precondition(rowStats.exerciseBreakdown.first?.exercise == .barbellRow && rowStats.weightBreakdown.isEmpty)
        let mixed = PhoneTrainingSession(sets: [.init(exercise: .barbellRow, weight: 30, reps: 0),
                                              .init(exercise: .benchPress, weight: 70, reps: 5)], exercise: .barbellRow, weight: 30)
        precondition(RecordFilter().includes(mixed) && mixed.exercises == [.benchPress] && !rowFilter.includes(mixed))

        var unknown = report
        unknown.weightsRecorded = false
        let unweighed = store("unweighed")
        for index in unknown.sets.indices { unknown.sets[index].repetitions[0].weight = 0 }
        try unweighed.acceptWatchHistory([.init(id: UUID(), date: date, exercise: "bench_press", totalReps: 3,
                                               maxWeight: 0, duration: 4, workoutReport: unknown)])
        precondition(unweighed.suggestedWeight(for: .bicepCurl) == nil && unweighed.lastSets(for: .bicepCurl).isEmpty)
        precondition(unweighed.addRecord(date: date, sets: [.init(exercise: .bicepCurl, weight: 0, reps: 1)], duration: nil))
        precondition(unweighed.suggestedWeight(for: .bicepCurl) == 0)

        var draft = RecordEditorDraft(sets: [.init(exercise: .benchPress, weight: "70")])
        let row = draft.sets[0].id
        draft.sets[0].reps = "6"
        draft.selectExercise(.bicepCurl, for: row, suggestedWeight: phone.suggestedWeight(for:))
        precondition(draft.sets[0].weight == "10" && draft.sets[0].reps == "6")
        draft.sets[0].weight = "8.25"
        draft.selectExercise(.hammerCurl, for: row, suggestedWeight: phone.suggestedWeight(for:))
        precondition(draft.sets[0].parsed?.weight == 8.25)
        draft.sets.append(.init(exercise: .benchPress, weight: "70"))
        draft.selectExercise(.lateralRaise, for: draft.sets[1].id, suggestedWeight: phone.suggestedWeight(for:))
        precondition(draft.sets[1].parsed == nil && draft.sets[1].weight == "8.25")
        draft.selectExercise(.squat, for: row, suggestedWeight: phone.suggestedWeight(for:))
        precondition(draft.sets[0].weight.isEmpty && draft.sets[0].reps == "6")
        for action in [ExerciseType.crunch, .russianTwist] {
            precondition(phone.suggestedWeight(for: action) == 0)
            draft.selectExercise(action, for: row, suggestedWeight: phone.suggestedWeight(for:))
            precondition(draft.sets[0].parsed?.weight == 0 && draft.sets[0].parsed?.reps == 6)
        }
        let coreStore = store("abs")
        let coreSets = [PhoneTrainingSet(exercise: .crunch, weight: 0, reps: 12),
                    PhoneTrainingSet(exercise: .russianTwist, weight: 0, reps: 10)]
        precondition(coreStore.addRecord(date: date, sets: coreSets, duration: nil))
        let core = store("abs").history.first!
        precondition(core.isBodyweightOnly && core.totalReps == 22 && core.volume == 0)
        precondition(RecordFilter(exercise: .crunch).includes(core))
        precondition(RecordFilter(exercise: .russianTwist).includes(core))
        precondition(!RecordFilter(exercise: .squat).includes(core))
        print("PASS: legacy settings and checkpoint, load precision and bounds, mixed report import, history suggestions, filters, CSV, backup, corrections and manual entry")
    }
    private static func checkJournalBests() {
        let now = Date()
        func session(_ offset: Double, _ exercise: ExerciseType, _ kg: Double, _ counts: [Int]) -> PhoneTrainingSession {
            let sets = counts.map { PhoneTrainingSet(exercise: exercise, weight: kg, reps: $0) }
            return PhoneTrainingSession(startTime: now.addingTimeInterval(offset), sets: sets,
                                        exercise: exercise, weight: kg, reps: counts.reduce(0, +), manualEntry: true)
        }
        let first = session(-80, .squat, 50, [8, 8])
        let tie = session(-70, .squat, 50, [8, 8, 8])
        let more = session(-60, .squat, 50, [9])
        let heavier = session(-50, .squat, 70, [5])
        let lighter = session(-40, .squat, 40, [12])
        let other = session(-30, .benchPress, 80, [6])
        let crunch = session(-20, .crunch, 0, [10])
        let bodyBest = session(-10, .crunch, 0, [11])
        let future = session(10, .squat, 90, [10])
        let records = [heavier, tie, first, more, other, lighter, future, bodyBest, crunch]
        let bests = RecordBest.milestones(in: records, now: now)
        precondition(bests == [more.id: [.squat: .repetitions], heavier.id: [.squat: .weight],
                               bodyBest.id: [.crunch: .repetitions]])
        precondition(RecordBest.milestones(in: [tie, lighter], now: now).isEmpty)

        var mixed = heavier
        mixed.sets.append(PhoneTrainingSet(exercise: .benchPress, weight: 40, reps: 12))
        let filtered = RecordFilter(exercise: .squat)
        precondition(filtered.reps(mixed) == 5 && filtered.weight(mixed) == 70)
        precondition(RecordBest.milestones(in: [first, mixed], now: now) == [mixed.id: [.squat: .weight]])
        mixed.sets.removeFirst()
        precondition(RecordBest.milestones(in: [first, mixed], now: now).isEmpty)
    }

}
