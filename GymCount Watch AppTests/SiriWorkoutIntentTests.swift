import Foundation
import Testing
@testable import GymCount_Watch_App

@MainActor
@Suite(.serialized)
struct SiriWorkoutIntentTests {
    @Test func missingExerciseAsksInsteadOfAssumingSquat() async throws {
        #expect(await ExerciseTypeQuery().defaultResult() == nil)
        let options = try await ExerciseTypeQuery().suggestedEntities()
        #expect(options.map(\.id) == ExerciseType.trainingOptions.filter(\.hasCalibratedCounting).map(\.rawValue))
        #expect(try await ExerciseTypeQuery().entities(for: [ExerciseType.overheadPress.rawValue]).first?.toExerciseType() == .overheadPress)
        #expect(try await ExerciseTypeQuery().entities(for: ["not-an-exercise"]).isEmpty)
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
