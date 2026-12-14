import Foundation
import Testing
@testable import GymCount_Watch_App

@MainActor
@Suite(.serialized)
struct WholeWorkoutIdleTests {
    @Test func onlyLiveSensorCountsClearRecoverableInterruptions() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let health = store.settings.healthKitSyncEnabled
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout()
            store.settings.healthKitSyncEnabled = health
        }
        try #require(await store.startWholeWorkout(exerciseType: .bicepCurl, weight: 5))
        #if targetEnvironment(simulator)
        store.countingFailed = false
        #endif
        let motion = store.motionDetector
        motion.onSamplingInterruption?("gap")
        #expect(store.countingFailed)
        store.addRep()
        #expect(store.countingFailed)
        let time = ProcessInfo.processInfo.systemUptime
        let cycle = DetectedRepetition.upperBody(.bicepCurl, UpperBodyCycle(start: time, end: time + 0.1))
        motion.onRepDetected?(cycle, true)
        #expect(!store.countingFailed)
        let last = try #require(store.currentSession?.repRecords.last?.timestamp)
        let status = try #require(store.liveWorkout(at: last.addingTimeInterval(15)))
        #expect(status.state.restAdvice == .suggest)
        motion.onCountingError?("hardware")
        motion.onSamplingInterruption?("another gap")
        motion.onRepDetected?(.upperBody(.bicepCurl, UpperBodyCycle(start: time + 0.2, end: time + 0.4)), true)
        #expect(store.countingFailed && store.countingMessage == "hardware")
    }

    @Test func restAdviceFollowsLastRepAndCancelsOnResume() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let health = store.settings.healthKitSyncEnabled
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout()
            store.settings.healthKitSyncEnabled = health
        }
        try #require(await store.startWholeWorkout(exerciseType: .bicepCurl, weight: 5))
        // The simulator has no motion sensors. Emulate an active run for the schedule assertions.
        #if targetEnvironment(simulator)
        store.countingFailed = false
        #endif
        store.addRep()
        let last = try #require(store.currentSession?.repRecords.last?.timestamp)
        func check(_ time: Double, phase: LiveWorkoutState.Phase, due: RestAdvice?, next: Double?) throws {
            let snapshot = try #require(store.liveWorkout(at: last.addingTimeInterval(time)))
            #expect(snapshot.state.phase == phase)
            #expect(snapshot.state.restAdvice == due)
            #expect(snapshot.nextUpdate == next.map { last.addingTimeInterval($0) })
        }
        try check(14, phase: .training, due: nil, next: 15)
        try check(15, phase: .resting, due: .suggest, next: 75)
        try check(60, phase: .resting, due: .suggest, next: 75)
        try check(75, phase: .resting, due: .prepare, next: 90)
        try check(90, phase: .resting, due: .ready, next: 300)
        try check(300, phase: .idle, due: nil, next: nil)
        try #require(await store.nextWholeWorkoutSet())
        #if targetEnvironment(simulator)
        store.countingFailed = false
        #endif
        let closed = try #require(store.liveWorkout(at: last.addingTimeInterval(15)))
        #expect(closed.state.group == 2 && closed.state.repetitions == 0)
        #expect(closed.state.hasRestClock == true && closed.state.activityAt == last)
        try check(15, phase: .resting, due: .suggest, next: 75)
        try check(90, phase: .resting, due: .ready, next: 300)
        store.addRep()
        let restarted = try #require(store.liveWorkout(at: .now))
        #expect(restarted.state.phase == .training && restarted.state.restAdvice == nil)
        try #require(await store.switchWholeWorkoutExercise(exerciseType: .squat, weight: 20))
        #if targetEnvironment(simulator)
        store.countingFailed = false
        #endif
        let switched = try #require(store.liveWorkout(at: last.addingTimeInterval(90)))
        #expect(switched.state.phase == .training && switched.state.restAdvice == nil)
        store.addRep()
        await store.pauseWholeWorkout()
        let paused = try #require(store.liveWorkout(at: Date().addingTimeInterval(180)))
        #expect(paused.state.phase == .paused && paused.state.restAdvice == nil && paused.nextUpdate == nil)
    }

    @Test func continuingClearsWarningAndTimeoutSavesBothSets() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let healthEnabled = store.settings.healthKitSyncEnabled
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout()
            store.completedWholeWorkout = nil
            store.settings.healthKitSyncEnabled = healthEnabled
        }

        try #require(await store.startWholeWorkout(exerciseType: .squat, weight: 70))
        store.addRep()
        #expect(store.currentGroupReps == 1)
        store.addRep()
        #expect(store.currentGroupReps == 2)
        store.removeRep()
        #expect(store.currentGroupReps == 1)
        try #require(await store.nextWholeWorkoutSet())
        #expect(store.currentGroupNumber == 2 && store.currentGroupReps == 0)
        store.addRep()
        #expect(store.liveWorkout(at: .now)?.state.repetitions == 1)
        let session = try #require(store.currentSession)
        let lastRep = try #require(session.repRecords.last?.timestamp)
        defer {
            if let saved = store.workoutHistory.first(where: { $0.id == session.id }) {
                store.deleteHistoryItem(saved)
            }
        }

        await store.checkWholeWorkoutIdle(at: lastRep.addingTimeInterval(299))
        #expect(!store.wholeWorkoutIdlePrompt)
        await store.checkWholeWorkoutIdle(at: lastRep.addingTimeInterval(301))
        #expect(store.wholeWorkoutIdlePrompt)
        store.continueWholeWorkoutAfterIdle()
        #expect(!store.wholeWorkoutIdlePrompt)
        store.addRep()
        let latestRep = try #require(store.currentSession?.repRecords.last?.timestamp)
        await store.checkWholeWorkoutIdle(at: latestRep.addingTimeInterval(599))
        #expect(store.currentSession?.id == session.id)
        #expect(store.wholeWorkoutIdlePrompt)
        store.addRep()
        #expect(!store.wholeWorkoutIdlePrompt)
        let endOfLastSet = try #require(store.currentSession?.repRecords.last?.timestamp)
        // Ensure the saved end comes from the last rep, even if saving happens later.
        try await Task.sleep(for: .milliseconds(500))
        await store.checkWholeWorkoutIdle(at: endOfLastSet.addingTimeInterval(600))
        let saved = try #require(store.workoutHistory.first { $0.id == session.id })
        let report = try #require(saved.workoutReport)
        #expect(store.currentSession == nil && store.wholeWorkoutEndedAfterIdle)
        #expect(report.sets.map(\.totalReps) == [1, 3])
        #expect(report.endedAt.timeIntervalSince(endOfLastSet) >= 0)
        #expect(report.endedAt.timeIntervalSince(endOfLastSet) < 0.5)
        #expect(store.completedWholeWorkout == report)
        try report.validate()

        await store.checkWholeWorkoutIdle(at: .distantFuture)
        #expect(store.workoutHistory.filter { $0.id == session.id }.count == 1)
    }

    @Test func pausedWorkoutWaitsAndEmptyTimeoutDoesNotCreateHistory() async throws {
        let store = DataManager.shared
        try #require(store.currentSession == nil && !store.requiresDraftRecovery)
        let healthEnabled = store.settings.healthKitSyncEnabled
        let before = store.workoutHistory
        store.settings.healthKitSyncEnabled = false
        defer {
            store.resetCurrentWorkout()
            store.settings.healthKitSyncEnabled = healthEnabled
        }

        try #require(await store.startWholeWorkout(exerciseType: .benchPress, weight: 50))
        await store.pauseWholeWorkout()
        await store.checkWholeWorkoutIdle(at: Date().addingTimeInterval(660))
        #expect(store.isWholeWorkoutPaused && !store.wholeWorkoutIdlePrompt)
        await store.resumeWholeWorkout()
        await store.checkWholeWorkoutIdle()
        #expect(store.currentSession != nil && !store.wholeWorkoutIdlePrompt)
        await store.checkWholeWorkoutIdle(at: Date().addingTimeInterval(601))
        #expect(store.currentSession == nil)
        #expect(store.workoutHistory == before)
        #expect(store.completedWholeWorkout == nil)
    }
}
