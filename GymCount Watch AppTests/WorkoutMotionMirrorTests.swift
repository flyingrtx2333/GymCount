import Foundation
import Testing
@testable import GymCount_Watch_App

struct WorkoutMotionMirrorTests {
    @Test func previewContinuesWithoutImmediateReachabilityOnlyWhileSubscribed() {
        let start = ContinuousClock.now
        var subscription = MotionPreviewSubscription()
        subscription.set(true, via: .connectivity, at: start)
        #expect(subscription.route(mirroring: true, reachable: true, at: start) == .connectivity)
        #expect(subscription.route(mirroring: true, reachable: false, at: start) == nil)
        subscription.set(true, via: .mirror, at: start)
        #expect(subscription.route(mirroring: true, reachable: true, at: start) == .mirror)
        let lowered = start.advanced(by: .seconds(6))
        #expect(subscription.route(mirroring: true, reachable: false, at: lowered) == .mirror)
        subscription.set(true, via: .mirror, at: lowered)
        #expect(subscription.route(mirroring: true, reachable: false, at: start.advanced(by: .seconds(17))) == .mirror)
        #expect(subscription.route(mirroring: true, reachable: false, at: start.advanced(by: .seconds(18))) == nil)
        subscription.set(false, via: .mirror, at: lowered)
        #expect(subscription.route(mirroring: true, reachable: true, at: lowered) == .connectivity)
        #expect(subscription.route(mirroring: true, reachable: false, at: lowered) == nil)
        subscription.set(false, via: .connectivity, at: lowered)
        #expect(subscription.route(mirroring: true, reachable: true, at: lowered) == nil)
    }

    @Test func mirroredFramesKeepAllSensorAxesWithinTheTransferBudget() throws {
        let id = UUID()
        let frames = (0..<12).map { index -> LiveMotionPacket.Frame in
            let time = 1_800_000_000.0 + Double(index) * 0.08
            func vector(_ offset: Int) -> WorkoutTimeline.Vector {
                let n = Double(index * 16 + offset)
                return .init(x: sin(n), y: cos(n + 0.2), z: sin(n + 0.4))
            }
            return .init(acceleration: .init(t: time, x: sin(time), y: cos(time), z: 1),
                         motion: .init(t: time, gravity: vector(0), userAcceleration: vector(3),
                                       rotationRate: vector(6), attitude: vector(9), magneticField: vector(12)),
                         companionProgress: Double(index) / 11, companionExercise: .bicepCurl)
        }
        let packet = LiveMotionPacket(workoutID: id, frames: frames)
        let data = try #require(packet.mirroredData)
        #expect(data.count <= 2_304)
        guard case .motion(let received) = MirroredWorkoutPayload(data) else {
            Issue.record("Missing mirrored samples"); return
        }
        #expect(received.workoutID == id)
        #expect(received.frames.map(\.acceleration) == frames.suffix(5).map(\.acceleration))
        #expect(received.frames.map(\.motion) == frames.suffix(5).map(\.motion))
        #expect(received.frames.map(\.companionProgress) == frames.suffix(5).map(\.companionProgress))
        #expect(received.frames.last?.companionExercise == .bicepCurl)
        #expect(LiveMotionPacket.decode(packet.message)?.frames.count == frames.count)
        #expect(MirroredWorkoutPayload(Data(data.prefix(20))) == nil)
        #expect(MirroredWorkoutPayload(LiveMotionPacket.unsubscribe) == nil)
        #expect(LiveMotionPacket.decodeMirrored(Data(repeating: 0, count: 2_305)) == nil)

        let legacy = LiveMotionPacket.Frame(acceleration: frames[0].acceleration, motion: frames[0].motion)
        let legacyPacket = LiveMotionPacket(workoutID: id, frames: [legacy])
        let decoded = try #require(LiveMotionPacket.decode(legacyPacket.message)?.frames.first)
        #expect(decoded.companionProgress == nil && decoded.companionExercise == nil)
        var invalid = frames[0]
        invalid.companionProgress = 1.1
        #expect(LiveMotionPacket.decode(LiveMotionPacket(workoutID: id, frames: [invalid]).message) == nil)
    }

    @Test func finishedSnapshotIncludesOnlyMeasuredSetsAndDuration() throws {
        let now = Date()
        let id = UUID()
        let state = LiveWorkoutState(id: id, startedAt: now, exercise: .lateralRaise, weight: 8,
                                     group: 8, repetitions: 8, total: 36, activityAt: now, phase: .saving)
        let sets = (1...8).map { size in
            WorkoutReport.SetRecord(id: UUID(), exercise: size < 5 ? .bicepCurl : .lateralRaise,
                                    repetitions: (0..<size).map { _ in
                .init(id: UUID(), completedAt: now, startedAt: nil, weight: 8)
            })
        }
        let report = WorkoutReport(startedAt: now, endedAt: now.addingTimeInterval(180), sets: sets)
        let saved = WorkoutHistory(id: id, date: now, exerciseType: .bicepCurl, totalReps: 36,
                                   maxWeight: 8, duration: 180, activeDuration: 84, workoutReport: report)
        let finished = state.finishing(with: saved)
        #expect(finished.group == 8 && finished.completedSetReps == [3, 4, 5, 6, 7, 8])
        #expect(finished.completedActiveDuration == 84 && finished.completedExercises?.map(\.reps) == [10, 26])
        let data = try JSONEncoder().encode(LiveWorkoutUpdate(sentAt: now.timeIntervalSince1970, state: finished))
        guard case .state(let update) = MirroredWorkoutPayload(data) else { Issue.record("Missing workout state"); return }
        #expect(update.state == finished)
        let legacy = WorkoutHistory(id: id, date: now, exerciseType: .bicepCurl,
                                    totalReps: 36, maxWeight: 8, duration: 180)
        let summaryOnly = state.finishing(with: legacy)
        #expect(summaryOnly.isValid && summaryOnly.completedSetReps == nil && summaryOnly.completedActiveDuration == nil)
    }
}
