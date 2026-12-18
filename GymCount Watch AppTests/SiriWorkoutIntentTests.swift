import Foundation
import Testing
@testable import GymCount_Watch_App

@MainActor
@Suite(.serialized)
struct SiriWorkoutIntentTests {
    @Test func personalPhrasesUseStableExerciseIDsAndRejectUnavailableActions() throws {
        let configured = Bundle.main.object(forInfoDictionaryKey: "NSUserActivityTypes") as? [String]
        #expect(configured?.contains(WorkoutVoiceShortcut.activityType) == true)
        var phrases = Set<String>()
        var identifiers = Set<String>()
        for exercise in ExerciseType.liveOptions {
            let activity = WorkoutVoiceShortcut.activity(for: exercise)
            phrases.insert(try #require(activity.suggestedInvocationPhrase))
            identifiers.insert(try #require(activity.persistentIdentifier))
            #expect(!activity.isEligibleForHandoff)
            #expect(activity.userInfo?["exercise"] as? String == exercise.rawValue)
            activity.title = "My custom shortcut"
            #expect(WorkoutVoiceShortcut.exercise(from: activity) == exercise)
        }
        #expect(phrases.count == ExerciseType.liveOptions.count)
        #expect(identifiers.count == ExerciseType.liveOptions.count)
        let missing = NSUserActivity(activityType: WorkoutVoiceShortcut.activityType)
        #expect(WorkoutVoiceShortcut.exercise(from: missing) == nil)
        for id in ["deadlift", "barbell_row", "unknown"] {
            missing.userInfo = ["exercise": id]
            #expect(WorkoutVoiceShortcut.exercise(from: missing) == nil)
        }
        let unrelated = NSUserActivity(activityType: "other")
        unrelated.userInfo = ["exercise": "bicep_curl"]
        #expect(WorkoutVoiceShortcut.exercise(from: unrelated) == nil)
    }

    @Test func personalCurlShortcutUsesWatchLoadAndCannotReplaceAWorkout() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        let history = store.workoutHistory
        defer { store.resetCurrentWorkout(); store.settings = original }
        store.settings = AppSettings()
        store.settings.healthKitSyncEnabled = false
        let activity = WorkoutVoiceShortcut.activity(for: .bicepCurl)
        let exercise = try #require(WorkoutVoiceShortcut.exercise(from: activity))
        try await StartWorkoutIntent.startOnWatch(exercise)
        let request = try #require(store.pendingWorkoutWeight)
        #expect(request.exercise == .bicepCurl && store.currentSession == nil)
        store.cancelWorkoutWeight(request)
        store.settings.dumbbellWeight = 7.5
        try await StartWorkoutIntent.startOnWatch(exercise)
        let session = try #require(store.currentSession)
        #expect(session.isActive && session.exerciseType == .bicepCurl && session.weight == 7.5)
        do {
            try await StartWorkoutIntent.startOnWatch(.squat)
            Issue.record("A second shortcut must not replace the active workout")
        } catch StartWorkoutError.alreadyActive {}
        #expect(store.currentSession?.id == session.id && store.workoutHistory == history)
    }

    @Test func unconfiguredLateralRaiseDoesNotStartAtZero() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        let defaults = UserDefaults.standard
        let savedSettings = defaults.data(forKey: "app_settings")
        let history = store.workoutHistory
        let legacy = Data(#"{"defaultWeight":70,"dumbbellWeight":0,"autoDetectionEnabled":true,"healthKitSyncEnabled":false}"#.utf8)
        store.settings = try JSONDecoder().decode(AppSettings.self, from: legacy)
        defer {
            store.resetCurrentWorkout(); store.settings = original; store.completedWholeWorkout = nil
            defaults.set(savedSettings, forKey: "app_settings")
        }
        #expect(await store.startWholeWorkout(exerciseType: .lateralRaise) == false)
        let first = try #require(store.pendingWorkoutWeight)
        #expect(first.exercise == .lateralRaise && first.sessionID == nil)
        #expect(store.currentSession == nil && store.workoutHistory == history)
        #expect(await store.startWholeWorkout(exerciseType: .squat) == false)
        store.cancelWorkoutWeight(first)
        #expect(store.canStartWorkout() && store.settings.defaultWeight(for: .lateralRaise) == nil)

        var shortcut = StartWorkoutIntent()
        shortcut.exerciseType = ExerciseTypeEntity(from: .lateralRaise)
        do {
            _ = try await shortcut.perform()
            Issue.record("A shortcut without a configured load must request the weight")
        } catch {
            #expect(store.currentSession == nil && store.pendingWorkoutWeight == nil)
        }

        var reply: [String: Any] = [:]
        await WatchCaptureLink.shared.handle(["kind": LiveWorkoutUpdate.startKind, "exercise": ExerciseType.lateralRaise.rawValue]) { reply = $0 }
        #expect(reply["error"] as? String == String(localized: "请在手表上确认器械重量"))
        let request = try #require(store.pendingWorkoutWeight)
        #expect(await store.confirmWorkoutWeight(first, value: 70) == false)
        #expect(await store.confirmWorkoutWeight(request, value: .nan) == false)
        #expect(store.currentSession == nil && store.pendingWorkoutWeight?.id == request.id)
        try #require(await store.confirmWorkoutWeight(request, value: 6.5))
        #expect(store.liveWorkout(at: .now)?.state.weight == 6.5)
        store.addRep(); store.addRep()
        let id = try #require(store.currentSession?.id)
        defer { if let record = store.workoutHistory.first(where: { $0.id == id }) { store.deleteHistoryItem(record) } }
        try #require(await store.finishWholeWorkout())
        let report = try #require(store.workoutHistory.first(where: { $0.id == id })?.workoutReport)
        #expect(report.sets.flatMap(\.repetitions).map(\.weight) == [6.5, 6.5])
        let remembered = try JSONDecoder().decode(AppSettings.self, from: #require(defaults.data(forKey: "app_settings")))
        #expect(remembered.defaultWeight(for: .squat) == 70 && remembered.defaultWeight(for: .hammerCurl) == 6.5)
        #expect(await store.startWholeWorkout(exerciseType: .hammerCurl))
        #expect(store.pendingWorkoutWeight == nil && store.currentSession?.weight == 6.5)
    }

    @Test func cancellingWeightDuringSwitchKeepsSetAndConfirmedZeroIsValid() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        let savedSettings = UserDefaults.standard.data(forKey: "app_settings")
        store.settings = AppSettings()
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout(); store.settings = original
            UserDefaults.standard.set(savedSettings, forKey: "app_settings")
        }
        try #require(await store.startWholeWorkout(exerciseType: .squat, weight: 70))
        store.addRep()
        let id = try #require(store.currentSession?.id)
        let segment = try #require(store.currentSession?.wholeDraft?.segmentID)
        #expect(await store.switchWholeWorkoutExercise(exerciseType: .lateralRaise) == false)
        let request = try #require(store.pendingWorkoutWeight)
        #expect(request.sessionID == id)
        store.cancelWorkoutWeight(request)
        #expect(store.currentSession?.exerciseType == .squat && store.currentSession?.weight == 70)
        #expect(store.currentSession?.wholeDraft?.segmentID == segment && store.currentGroupReps == 1)
        #expect(await store.switchWholeWorkoutExercise(exerciseType: .bicepCurl) == false)
        let next = try #require(store.pendingWorkoutWeight)
        try #require(await store.confirmWorkoutWeight(next, value: 0))
        #expect(store.currentSession?.weight == 0 && store.currentSession?.exerciseType == .bicepCurl)
        let roundTrip = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(store.settings))
        #expect(roundTrip.defaultWeight(for: .hammerCurl) == 0 && roundTrip.configuredWeight(for: .bodyweight) == 0)
        #expect(await store.switchWholeWorkoutExercise(exerciseType: .squat))
        #expect(store.currentSession?.weight == 70)
    }

    @Test func missingExerciseAsksInsteadOfAssumingSquat() async throws {
        #expect(await ExerciseTypeQuery().defaultResult() == nil)
        let options = try await ExerciseTypeQuery().suggestedEntities()
        #expect(options.map(\.id) == ExerciseType.trainingOptions.filter(\.canStartWorkout).map(\.rawValue))
        #expect(try await ExerciseTypeQuery().entities(for: [ExerciseType.overheadPress.rawValue]).first?.exercise == .overheadPress)
        #expect(try await ExerciseTypeQuery().entities(for: ["not-an-exercise"]).isEmpty)
    }

    @Test func localizedSpokenNamesResolveToTheSameExercise() async throws {
        let query = ExerciseTypeQuery()
        let names: [(ExerciseType, [String])] = [
            (.benchPress, ["卧推", "槓鈴臥推", "flat bench press", "벤치프레스"]),
            (.squat, ["杠铃深蹲", "槓鈴深蹲", "Barbell Squat", "squats", "바벨 스쿼트"]),
            (.lateralRaise, ["哑铃侧平举", "側平舉", "Dumbbell Lateral Raises", "덤벨 레터럴 레이즈"]),
            (.bicepCurl, ["弯举", "二頭彎舉", "Biceps Curl", "이두 컬"]),
            (.hammerCurl, ["锤式弯举", "槌式彎舉", "Hammer Curl", "해머 컬"]),
            (.dumbbellShoulderPress, ["肩推", "啞鈴推舉", "Dumbbell Overhead Press", "숄더 프레스"])
        ]
        for (exercise, aliases) in names {
            for alias in aliases {
                let matched = try await query.entities(matching: alias).map(\.exercise)
                #expect(matched == [exercise], "Unexpected match for \(alias)")
            }
        }
        for name in ["", "   ", "硬拉", "Barbell Row", "骑车"] {
            #expect(try await query.entities(matching: name).isEmpty)
        }
    }

    @Test func weightedPhoneShortcutStartsOnlyTheRequestedWorkout() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        store.settings.healthKitSyncEnabled = false
        store.settings.dumbbellWeight = 4
        defer { store.resetCurrentWorkout(); store.settings = original }
        let link = WatchCaptureLink.shared
        let start: [String: Any] = ["kind": LiveWorkoutUpdate.startKind, "exercise": ExerciseType.lateralRaise.rawValue]
        var reply: [String: Any] = [:]
        for invalid in [-1 as Any, "eight" as Any] {
            var command = start
            command["weight"] = invalid
            await link.handle(command) { reply = $0 }
            #expect(reply["error"] != nil && store.currentSession == nil)
        }
        var command = start
        command["weight"] = 8.5
        await link.handle(command) { reply = $0 }
        let state = try #require(LiveWorkoutUpdate.decode(reply)?.state)
        #expect(state.id == store.currentSession?.id && store.currentSession?.isActive == true)
        #expect(state.exercise == .lateralRaise && state.weight == 8.5)
        #expect(state.phase == (store.countingFailed ? .review : .training))
        #expect(store.settings.dumbbellWeight == 4)
        await link.handle(["kind": LiveWorkoutUpdate.startKind, "exercise": ExerciseType.squat.rawValue]) { reply = $0 }
        #expect(reply["error"] != nil && store.currentSession?.id == state.id)
        #expect(store.currentSession?.exerciseType == .lateralRaise)
    }

    @Test func spokenExercisesStartWithTheirEquipmentLoads() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        store.settings.healthKitSyncEnabled = false
        store.settings.barbellWeight = 50
        store.settings.dumbbellWeight = 6
        defer { store.resetCurrentWorkout(); store.settings = original }

        let examples: [(String, ExerciseType, Double)] = [
            ("卧推", .benchPress, 50), ("哑铃侧平举", .lateralRaise, 6), ("杠铃深蹲", .squat, 50)
        ]
        for (name, exercise, kilograms) in examples {
            let matches = try await ExerciseTypeQuery().entities(matching: name)
            var start = StartWorkoutIntent()
            start.exerciseType = try #require(matches.first)
            _ = try await start.perform()
            let session = try #require(store.currentSession)
            #expect(session.isActive && session.exerciseType == exercise && session.weight == kilograms)
            #expect(store.wholeTotalReps == 0)
            store.resetCurrentWorkout()
        }
    }

    @Test func actualIntentUsesConfiguredWeightAndProtectsActiveSession() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let history = store.workoutHistory
        let original = store.settings
        store.settings.healthKitSyncEnabled = false
        store.settings.barbellWeight = 70
        store.settings.dumbbellWeight = 12.5
        defer { store.resetCurrentWorkout(); store.settings = original }
        var start = StartWorkoutIntent()
        start.exerciseType = ExerciseTypeEntity(from: .bicepCurl)
        start.weight = nil
        _ = try await start.perform()
        let session = try #require(store.currentSession)
        #expect(session.exerciseType == .bicepCurl && session.isActive)
        #expect(session.weight == 12.5)
        do {
            _ = try await start.perform()
            Issue.record("A repeated request must not replace an active workout")
        } catch StartWorkoutError.alreadyActive {}
        #expect(store.currentSession?.id == session.id)
        #expect(store.workoutHistory == history)
        store.resetCurrentWorkout()
        start.weight = 0
        _ = try await start.perform()
        #expect(store.currentSession?.weight == 0)
        #expect(store.settings.dumbbellWeight == 12.5)
    }

    @Test func invalidWeightCannotCreateSession() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil)
        var start = StartWorkoutIntent()
        start.exerciseType = ExerciseTypeEntity(from: .squat)
        start.weight = -1
        do {
            _ = try await start.perform()
            Issue.record("Invalid weight must fail")
        } catch StartWorkoutError.invalidWeight {}
        #expect(store.currentSession == nil)
    }

    @Test func uncalibratedExerciseFromAnOlderPhoneOrShortcutCannotStart() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let history = store.workoutHistory
        let row = ExerciseType.barbellRow
        #if DEBUG || GYMCOUNT_CAPTURE
        var reply: [String: Any] = [:]
        await WatchCaptureLink.shared.handle(["kind": LiveWorkoutUpdate.startKind, "exercise": row.rawValue]) { reply = $0 }
        #expect(reply["error"] as? String == String(localized: "手表计数仍在校准"))
        #endif
        var start = StartWorkoutIntent()
        start.exerciseType = ExerciseTypeEntity(from: row)
        await #expect(throws: (any Error).self) { _ = try await start.perform() }
        #expect(store.currentSession == nil && store.workoutHistory == history)
    }

    @Test func failedCheckpointNeverReportsStarted() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil)
        let history = store.workoutHistory
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WatchHistory/current-workout-v1.json")
        try #require(!FileManager.default.fileExists(atPath: url.path))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        var start = StartWorkoutIntent()
        start.exerciseType = ExerciseTypeEntity(from: .squat)
        start.weight = nil
        do {
            _ = try await start.perform()
            Issue.record("Siri must not announce success when saving the draft failed")
        } catch {
            #expect((error as NSError).domain == "PowerReps.Siri")
            #expect(store.saveError != nil)
        }
        #expect(store.currentSession == nil)
        #expect(store.workoutHistory == history)
    }

    @Test func wholeWorkoutTransitionsKeepOneDraftAndDiscardWithoutHistory() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let history = store.workoutHistory
        let healthEnabled = store.settings.healthKitSyncEnabled
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout()
            store.settings.healthKitSyncEnabled = healthEnabled
        }
        let draftURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WatchHistory/current-workout-v1.json")
        let draftStore = WatchWorkoutDraftStore(url: draftURL)

        for exercise in [ExerciseType.barbellRow, .deadlift] {
            #expect(await store.startWholeWorkout(exerciseType: exercise) == false)
            #expect(store.currentSession == nil && store.workoutHistory == history)
            #expect(try draftStore.load() == nil)
        }
        #expect(await store.startWholeWorkout(exerciseType: .squat, weight: 70))
        let id = try #require(store.currentSession?.id)
        #expect(store.isWholeWorkout && store.currentGroupNumber == 1)
        #expect(store.currentGroupReps == 0 && store.wholeTotalReps == 0)
        #expect(try draftStore.load()?.session.wholeDraft?.id == id)

        await store.pauseWholeWorkout()
        #expect(store.isWholeWorkoutPaused)
        #expect(try draftStore.load()?.session.wholeDraft?.pausedAt != nil)
        store.addRep()
        #expect(store.wholeTotalReps == 0)
        #expect(await store.nextWholeWorkoutSet() == false)
        #expect(await store.startWholeWorkout(exerciseType: .deadlift, weight: 70) == false)

        #expect(await store.switchWholeWorkoutExercise(exerciseType: .benchPress, weight: 50))
        #expect(store.isWholeWorkoutPaused)
        #expect(store.currentSession?.id == id && store.currentSession?.exerciseType == .benchPress)
        #expect(store.currentSession?.weight == 50)
        #expect(await store.switchWholeWorkoutExercise(exerciseType: .squat, weight: -1) == false)
        #expect(store.currentSession?.exerciseType == .benchPress && store.currentSession?.weight == 50)

        await store.resumeWholeWorkout()
        #expect(!store.isWholeWorkoutPaused)
        let restored = try #require(draftStore.load()?.session)
        #expect(restored.id == id && restored.wholeDraft?.pauses.count == 1)
        #expect(restored.wholeDraft?.pausedAt == nil)
        #expect(store.wholeTotalReps == 0 && store.workoutHistory == history)

        store.resetCurrentWorkout()
        #expect(store.currentSession == nil && !store.isWholeWorkout)
        #expect(!FileManager.default.fileExists(atPath: draftURL.path))
        #expect(store.workoutHistory == history)
    }

    @Test func endingWithoutAnActiveWorkoutCannotCreateAReport() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil)
        let history = store.workoutHistory
        let completed = store.completedWholeWorkout
        do {
            _ = try await StopWorkoutIntent().perform()
            Issue.record("End must fail without an active workout")
        } catch StopWorkoutError.noActiveWorkout {}
        #expect(store.workoutHistory == history)
        #expect(store.completedWholeWorkout == completed)
    }

    @Test func abdominalExercisesKeepTheirCountingModesAndPreserveEquipmentWeight() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        store.settings.healthKitSyncEnabled = false
        defer { store.resetCurrentWorkout(); store.settings = original; store.completedWholeWorkout = nil }

        #expect(await store.startWholeWorkout(exerciseType: .crunch, weight: 5) == false)
        #expect(store.currentSession == nil)
        let filter = ExerciseTagFilter(muscles: [.abs], equipment: .bodyweight)
        #expect(ExerciseType.trainingOptions.filter(filter.matches) == [.crunch, .russianTwist])
        try #require(await store.startWholeWorkout(exerciseType: .hammerCurl, weight: 12.5))
        let id = try #require(store.currentSession?.id)
        defer {
            if let saved = store.workoutHistory.first(where: { $0.id == id }) { store.deleteHistoryItem(saved) }
        }
        for exercise in [ExerciseType.crunch, .russianTwist] {
            let automatic = exercise == .crunch
            #expect(exercise.canStartWorkout)
            #expect(exercise.hasCalibratedCounting == automatic)
            #expect(exercise.usesManualCounting == !automatic)
            #expect(exercise.usesUpperBodyDetector == automatic)
            #expect(exercise.completionFeedbackVersion == (automatic ? exercise.countingAlgorithmVersion : nil))
            #expect(exercise.uploadFeedbackVersion == (automatic ? exercise.countingAlgorithmVersion : nil))
            try #require(await store.switchWholeWorkoutExercise(exerciseType: exercise))
            #expect(store.currentSession?.weight == 0 && store.pendingWorkoutWeight == nil)
            #expect((store.motionDetector.isDetecting || store.countingFailed) == automatic)
            store.addRep()
            store.addRep()
            store.removeRep()
            #expect(store.currentGroupReps == 1)
            await store.pauseWholeWorkout()
            await store.resumeWholeWorkout()
            #expect((store.motionDetector.isDetecting || store.countingFailed) == automatic)
        }
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .hammerCurl))
        #expect(store.currentSession?.weight == 12.5)
        try #require(await store.finishWholeWorkout())
        let report = try #require(store.workoutHistory.first(where: { $0.id == id })?.workoutReport)
        try report.validate()
        #expect(report.sets.map(\.exercise) == [.crunch, .russianTwist])
        #expect(report.totalReps == 2 && report.totalWeight == 0)
    }

    @Test func mixedWorkoutKeepsEquipmentLoadsAndOpenGroup() async throws {
        let store = DataManager.shared
        try #require(store.canStartWorkout())
        let original = store.settings
        store.settings.healthKitSyncEnabled = false
        store.settings.barbellWeight = 70
        store.settings.dumbbellWeight = 10
        defer { store.resetCurrentWorkout(); store.settings = original; store.completedWholeWorkout = nil }

        try #require(await store.startWholeWorkout(exerciseType: .benchPress, weight: 72.5))
        let id = try #require(store.currentSession?.id)
        defer {
            if let saved = store.workoutHistory.first(where: { $0.id == id }) { store.deleteHistoryItem(saved) }
        }
        store.addRep()
        let segmentID = try #require(store.currentSession?.wholeDraft?.segmentID)
        #expect(await store.switchWholeWorkoutExercise(exerciseType: .barbellRow) == false)
        #expect(store.currentSession?.exerciseType == .benchPress && store.currentGroupReps == 1)
        #expect(store.currentSession?.wholeDraft?.segmentID == segmentID)
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .benchPress, weight: 72.5))
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .benchPress))
        #expect(store.currentGroupReps == 1 && store.currentGroupNumber == 1)
        #expect(store.currentSession?.wholeDraft?.segmentID == segmentID)

        try #require(await store.switchWholeWorkoutExercise(exerciseType: .hammerCurl))
        #expect(store.currentSession?.weight == 10)
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .hammerCurl, weight: 12.5))
        // Switch before the first curl. Completed reps alone cannot recover 12.5.
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .squat))
        #expect(store.currentSession?.weight == 72.5)
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WatchHistory/current-workout-v1.json")
        let restored = try #require(WatchWorkoutDraftStore(url: url).load()?.session)
        #expect(restored.weightForSwitch(to: .bicepCurl, settings: store.settings) == 12.5)

        await store.pauseWholeWorkout()
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .bicepCurl))
        #expect(store.isWholeWorkoutPaused && store.currentSession?.weight == 12.5)
        await store.resumeWholeWorkout()
        store.addRep()
        store.addRep()
        try #require(await store.finishWholeWorkout())
        let report = try #require(store.workoutHistory.first(where: { $0.id == id })?.workoutReport)
        try report.validate()
        #expect(report.sets.map(\.exercise) == [.benchPress, .bicepCurl])
        #expect(report.sets.map { $0.repetitions.map(\.weight) } == [[72.5], [12.5, 12.5]])
        #expect(report.totalReps == 3 && report.totalWeight == 97.5)
        try #require(await store.startWholeWorkout(exerciseType: .bicepCurl))
        #expect(store.currentSession?.weight == 10)
    }
}
