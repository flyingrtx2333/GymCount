import Foundation
import Testing
import HealthKit
@testable import GymCount_Watch_App

@MainActor
@Suite(.serialized)
struct GymCount_Watch_AppTests {
    @Test func benchLockoutToleratesOnlyBriefWristRollAfterFullPress() {
        func simulate(rollFrames: Int, complete: Bool = true, shallow: Bool = false) -> [Double] {
            let detector = BenchPressDetector()
            var t = 0.0, hits = [Double]()
            var samples: [BenchMotionSample] = []
            detector.onCompletion = { hits.append($0.end) }
            func push(_ angle: Double, _ acceleration: Double, _ rate: Double) {
                t += 0.025
                let g = BenchVector(x: cos(angle), y: sin(angle), z: 0)
                let sample = BenchMotionSample(t: t, gravity: g,
                    user_acceleration: .init(x: g.x * acceleration, y: g.y * acceleration, z: 0),
                    rotation_rate: .init(x: 0, y: 0, z: rate))
                samples.append(sample)
                let prior = hits.count
                detector.process(sample)
                if hits.count != prior {
                    let stop = detector.finish(receivedAt: t)
                    #expect(stop.cycles.map(\.end) == hits)
                    #expect(BenchPressAnalysis.analyze(samples).cycles == stop.cycles)
                }
            }
            for _ in 0..<32 { push(0, 0, 0) }
            let depth = shallow ? 0.12 : 0.38
            for i in 1...36 { push(depth * Double(i)/36, i <= 18 ? -0.17 : 0.17, 0.5) }
            let endpoint = complete ? 0.07 : 0.18
            for i in 1...36 { push(depth - (depth - endpoint)*Double(i)/36, i <= 18 ? 0.17 : -0.17, 0.5) }
            for _ in 0..<rollFrames { push(endpoint, 0, 1.9) }
            for _ in 0..<30 { push(max(endpoint, 0.12), 0, 0.4) }
            let stop = detector.finish(receivedAt: t)
            #expect(stop.cycles.map(\.end) == hits)
            #expect(stop.count == hits.count)
            #expect(detector.finish(receivedAt: t + 2).count == nil)
            #expect(detector.finish(receivedAt: t).cycles == stop.cycles)
            detector.markInterrupted()
            #expect(detector.finish(receivedAt: t).cycles == stop.cycles)
            detector.resetCount()
            #expect(detector.finish(receivedAt: t).cycles.isEmpty)
            return hits
        }
        #expect(ExerciseType.benchPress.countingAlgorithmVersion == ExerciseType.benchPress.completionFeedbackVersion)
        let completed = simulate(rollFrames: 2)
        #expect(completed.count == 1)
        #expect((completed.first ?? 0) > 2.65)
        #expect(simulate(rollFrames: 20).isEmpty)
        #expect(simulate(rollFrames: 2, complete: false).isEmpty)
        #expect(simulate(rollFrames: 2, shallow: true).isEmpty)
    }

    @Test func curlRejectsAnImpactWithoutHidingSustainedSensorFailure() throws {
        let detector = try #require(UpperBodyDetector(exercise: .bicepCurl))
        func push(_ t: Double, _ acceleration: Double) {
            _ = detector.append(.init(t: t, gravity: .init(x: 0, y: 0, z: 1),
                user_acceleration: .init(x: acceleration, y: 0, z: 0),
                rotation_rate: .init(x: 0, y: 0, z: 0)))
        }
        push(0, 0)
        push(0.025, 4.53)
        push(0.05, 0)
        #expect(!detector.interrupted && detector.repCount == 0)
        push(0.075, 4.2)
        push(0.10, 4.3)
        #expect(detector.interrupted)
        detector.resetCount()
        push(0, 0)
        push(0.025, 4.2)
        push(0.4, 0)
        #expect(detector.interrupted)
        detector.resetCount()
        push(0, 0)
        push(0.025, .nan)
        #expect(detector.interrupted)
    }

    @Test func crunchCountsOncePerLiftEvenWhenTheWristMovesDuringReturn() throws {
        let detector = try #require(UpperBodyDetector(exercise: .crunch))
        #expect(UpperBodyDetector(exercise: .russianTwist) == nil)
        var time = 0.0
        var pose = 0.0
        func move(to degrees: Double, frames: Int, wristSpeed: Double = 0) {
            let start = pose
            let speed = (degrees - start) * .pi / 180 / (Double(frames) / 40)
            for frame in 1...frames {
                time += 0.025
                pose = start + (degrees - start) * Double(frame) / Double(frames)
                let angle = pose * .pi / 180
                _ = detector.append(.init(t: time, gravity: .init(x: sin(angle), y: 0, z: cos(angle)),
                    user_acceleration: .init(x: 0, y: 0, z: 0),
                    rotation_rate: .init(x: 0, y: speed, z: wristSpeed)))
            }
        }
        move(to: 75, frames: 32)
        move(to: 75, frames: 60)
        #expect(detector.repCount == 0)
        move(to: 0, frames: 32)
        move(to: 0, frames: 30)
        move(to: 70, frames: 36)
        move(to: 70, frames: 100)
        #expect(detector.repCount == 1 && detector.companionProgress == 1)
        move(to: 32, frames: 22)
        move(to: 70, frames: 22)
        move(to: 70, frames: 40)
        #expect(detector.repCount == 1)
        move(to: 8, frames: 36, wristSpeed: 1.3)
        move(to: 8, frames: 24, wristSpeed: 1.3)
        move(to: 72, frames: 36)
        move(to: 72, frames: 24)
        #expect(detector.repCount == 2)
        move(to: 0, frames: 32)
        move(to: 0, frames: 30)
        move(to: 68, frames: 32)
        time += 0.18
        move(to: 68, frames: 40)
        #expect(detector.interrupted && detector.repCount == 2)
        detector.resetCount()
        #expect(!detector.interrupted && detector.repCount == 0 && detector.companionProgress == 0)
    }

    @Test func lateralRaiseResumesAfterRestWithoutCountingHandling() throws {
        let detector = try #require(UpperBodyDetector(exercise: .lateralRaise))
        // First raise, rest at a different bottom, then two identical arcs.
        // Only the middle arc has the reversed impulses of a handling motion.
        let poses: [(time: Double, angle: Double)] = [
            (0, 0), (1, 0), (2, 1.65), (3, 0.8), (10, 0.8),
            (11, 2.45), (12, 0.8), (13, 0.8), (14, 2.45), (15, 0.8), (16, 0.8)
        ]
        for (from, to) in zip(poses, poses.dropFirst()) {
            let speed = (to.angle - from.angle) / (to.time - from.time)
            for index in Int(from.time * 40)..<Int(to.time * 40) {
                let time = Double(index) / 40
                let angle = from.angle + speed * (time - from.time)
                let gravity = BenchVector(x: sin(angle), y: 0, z: cos(angle))
                let projection = (10..<11).contains(time) ? (angle < 1.6 ? -0.3 : 0.3) : 0
                _ = detector.append(BenchMotionSample(t: time, gravity: gravity,
                    user_acceleration: .init(x: gravity.x * projection, y: 0, z: gravity.z * projection),
                    rotation_rate: .init(x: 0, y: speed, z: 0)))
            }
        }
        #expect(detector.repCount == 2)
        #expect(zip(detector.cycles, [2.0, 14.0]).allSatisfy { abs($0.end - $1) < 0.3 })
    }

    @Test func liveRetriesAreBoundedAndMirrorSuccessStopsThem() {
        var delivery = LiveUpdateDelivery()
        #expect(delivery.retryDelay(after: 0, age: 0) == 0.45)
        #expect(delivery.retryDelay(after: 0, age: 0.2) == nil)
        #expect(delivery.retryDelay(after: 1, age: 0.5) == 0.8)
        #expect(delivery.retryDelay(after: 2, age: 1.4) == 1.2)
        #expect(delivery.retryDelay(after: 3, age: 2.6) == nil)
        delivery = LiveUpdateDelivery()
        #expect(delivery.retryDelay(after: 0, age: 2.8) == nil)
        delivery.delivered = true
        #expect(delivery.retryDelay(after: 0, age: 0) == nil)
    }

    @Test func wristDownMirrorRetryUsesNewSamplesWithoutReachabilityChanges() {
        var backoff = MirrorStartBackoff()
        var now = ContinuousClock.now
        #expect(!backoff.ready(at: now))
        for seconds in [5, 10, 20, 30, 30] {
            backoff.failed(at: now)
            now += .seconds(seconds)
            #expect(!backoff.ready(at: now - .milliseconds(1)))
            #expect(backoff.ready(at: now))
        }
    }

    @Test func liveReceiptCancelsOnlyItsOwnSnapshot() {
        #expect(LiveWorkoutUpdate.statusRequest[LiveWorkoutUpdate.receiptCapability] as? Bool == true)
        var delivery = LiveUpdateDelivery()
        #expect(delivery.retryDelay(after: 0, age: 0) == 0.45)
        let stale = delivery.acknowledge(9, current: 10)
        #expect(!stale)
        #expect(delivery.retryDelay(after: 1, age: 0.45) == 0.8)
        let accepted = delivery.acknowledge(10, current: 10)
        #expect(accepted)
        #expect(delivery.retryDelay(after: 2, age: 1.25) == nil)
        let duplicate = delivery.acknowledge(10, current: 10)
        #expect(!duplicate)
    }

    @Test func mirroredRepMatchesTheWatchConnectivityRep() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let state = LiveWorkoutState(id: UUID(), startedAt: now, exercise: .bicepCurl, weight: 10,
            group: 2, repetitions: 1, total: 7, activityAt: now, phase: .training, liveRepetition: UUID())
        let update = LiveWorkoutUpdate(sentAt: now.timeIntervalSince1970, state: state)
        let message = update.message
        let data = try #require(message["payload"] as? Data)
        let mirrored = try #require(LiveWorkoutUpdate.decode(data))
        let connected = try #require(LiveWorkoutUpdate.decode(message))
        #expect(mirrored.state == state)
        #expect(mirrored.state == connected.state && mirrored.sentAt == connected.sentAt)
        #expect(LiveWorkoutUpdate.decode(LiveWorkoutUpdate.mirrorRequest) == nil)
    }

    @Test func recoveredLiveRepsSpeakWhileSamplingWarningRemainsVisible() {
        let workoutID = UUID()
        let date = Date()
        func state(_ phase: LiveWorkoutState.Phase, _ group: Int, _ reps: Int, _ total: Int, _ marker: UUID?) -> LiveWorkoutState {
            LiveWorkoutState(id: workoutID, startedAt: date, exercise: .bicepCurl, weight: 10,
                             group: group, repetitions: reps, total: total, activityAt: date,
                             phase: phase, liveRepetition: marker)
        }
        let sixth = UUID()
        let last = state(.training, 1, 6, 6, sixth)
        let warning = state(.review, 1, 6, 6, sixth)
        let first = state(.review, 2, 1, 7, UUID())
        let second = state(.review, 2, 2, 8, UUID())
        #expect(LiveWorkoutCue.transition(from: last, to: warning) == .review)
        #expect(LiveWorkoutCue.transition(from: warning, to: first) == .group(2, 1))
        #expect(LiveWorkoutCue.transition(from: first, to: second) == .count(2))
        #expect(LiveWorkoutCue.transition(from: second, to: second) == nil)
        #expect(LiveWorkoutCue.transition(from: second, to: state(.review, 2, 3, 9, nil)) == nil)
    }

    @Test func liveCountTakesPrecedenceWhenTheWorkoutStateChanges() {
        let id = UUID()
        let date = Date()
        let paused = LiveWorkoutState(id: id, startedAt: date, exercise: .bicepCurl, weight: 10,
            group: 1, repetitions: 4, total: 4, activityAt: date, phase: .paused)
        let resumed = LiveWorkoutState(id: id, startedAt: date, exercise: .bicepCurl, weight: 10,
            group: 1, repetitions: 5, total: 5, activityAt: date, phase: .training, liveRepetition: UUID())
        let switched = LiveWorkoutState(id: id, startedAt: date, exercise: .hammerCurl, weight: 10,
            group: 2, repetitions: 1, total: 6, activityAt: date, phase: .training, liveRepetition: UUID())

        #expect(LiveWorkoutCue.transition(from: nil, to: resumed) == .count(5))
        #expect(LiveWorkoutCue.transition(from: paused, to: resumed) == .count(5))
        #expect(LiveWorkoutCue.transition(from: resumed, to: switched) == .group(2, 1))
        #expect(LiveWorkoutCue.transition(from: paused, to: resumed, allowLiveCount: false) == .resume)
        #expect(LiveWorkoutCue.transition(from: resumed, to: switched, allowLiveCount: false) == .exercise(.hammerCurl))
    }

    @Test func decidedDenialShowsHelpInsteadOfPromisingAnotherSheet() async {
        var requests = 0
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { .sharingDenied }, requestStatus: { .unnecessary },
            request: { requests += 1 }))
        #expect(await link.authorizeCapture() == false)
        #expect(requests == 0)
        #expect(link.needsAuthorization)
        #expect(link.showingAuthorizationHelp)
        #expect(link.authorizationMessage == "手表尚未获得体能训练权限")
        #expect(!link.authorizing)
    }

    @Test func permissionChangeClearsOldFailureWithoutOverwritingUploadFeedback() async {
        var permission = HKAuthorizationStatus.sharingDenied
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { permission }, requestStatus: { .unnecessary }, request: {}))
        _ = await link.authorizeCapture()
        link.message = "上传完成"
        defer { CollectionStore.shared.message = "" }
        permission = .sharingAuthorized
        link.refreshAuthorization()
        #expect(!link.needsAuthorization)
        #expect(!link.showingAuthorizationHelp)
        #expect(link.authorizationMessage.isEmpty)
        #expect(CollectionStore.shared.message == "上传完成")
        #expect(await link.authorizeCapture())
    }

    @Test func firstPermissionRequestChecksActualGrantAndPrepareIsReady() async {
        var permission = HKAuthorizationStatus.notDetermined
        var requests = 0
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { permission }, requestStatus: { .shouldRequest },
            request: { requests += 1; permission = .sharingAuthorized }))
        #expect(await link.authorizeCapture())
        #expect(requests == 1)
        #expect(!link.needsAuthorization)
        #expect(!link.authorizing)
        var response: [String: Any] = [:]
        await link.handle(["command": "prepare", "exercise": "bicep_curl"]) { response = $0 }
        #expect(response["ready"] as? Bool == true)
        CollectionStore.shared.message = ""
    }

    @Test func authorizationRequestFailureProducesVisibleResult() async {
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { .notDetermined }, requestStatus: { .shouldRequest },
            request: { throw NSError(domain: "HealthKit", code: 5) }))
        #expect(await link.authorizeCapture() == false)
        #expect(link.showingAuthorizationHelp)
        #expect(link.authorizationMessage.contains("5"))
        #expect(!link.authorizing)
    }

    @Test func successfulRequestCompletionDoesNotImplyPermissionGranted() async {
        var permission = HKAuthorizationStatus.notDetermined
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { permission }, requestStatus: { .shouldRequest },
            request: { permission = .sharingDenied }))
        #expect(await link.authorizeCapture() == false)
        #expect(link.needsAuthorization)
        #expect(link.showingAuthorizationHelp)
    }
    @Test(arguments: [ExerciseType.squat, .hammerCurl, .crunch, .russianTwist]) func phoneStartsSelectedExerciseOnce(_ exercise: ExerciseType) async throws {
        let workouts = DataManager.shared
        try #require(workouts.canStartWorkout())
        let original = workouts.settings
        workouts.settings.healthKitSyncEnabled = false
        workouts.settings.barbellWeight = 72.5
        workouts.settings.dumbbellWeight = 12.5
        defer { workouts.settings = original }
        let link = WatchCaptureLink(activateConnectivity: false)
        let command = ["kind": LiveWorkoutUpdate.startKind, "exercise": exercise.rawValue]
        var response: [String: Any] = [:]
        await link.handle(command) { response = $0 }
        let state = try #require(LiveWorkoutUpdate.decode(response)?.state)
        defer { if workouts.currentSession?.id == state.id { workouts.resetCurrentWorkout() } }
        #expect(state.exercise == exercise)
        #expect(state.weight == workouts.settings.defaultWeight(for: exercise))
        if exercise.equipment == .bodyweight {
            #expect(state.weight == 0)
            #expect(!workouts.motionDetector.isDetecting)
        }
        #expect(workouts.currentSession?.id == state.id)
        await link.handle(command) { response = $0 }
        #expect(response["error"] != nil)
        #expect(workouts.currentSession?.id == state.id)
    }

    @Test func phonePreparationOpensMatchingPageBeforeStartingSensors() async {
        let link = WatchCaptureLink(activateConnectivity: false)
        var response: [String: Any] = [:]
        await link.handle(["command": "prepare", "exercise": "bicep_curl"]) { response = $0 }
        #expect(link.showingCapture)
        #expect(link.requestedExercise == "bicep_curl")
        #expect(!link.remoteSession)
        #expect(!CollectionStore.shared.recording)
        #expect(response["ready"] != nil || response["error"] != nil || response["authorizationPending"] as? Bool == true)
    }

    @Test func phonePreparationPreservesUnconfirmedCapture() async {
        let store = CollectionStore.shared
        let existing = record()
        store.draft = existing
        defer { store.draft = nil }
        let link = WatchCaptureLink(activateConnectivity: false)
        var response: [String: Any] = [:]
        await link.handle(["command": "prepare", "exercise": "bicep_curl"]) { response = $0 }
        #expect(response["error"] != nil)
        #expect(store.draft?.session_id == existing.session_id)
        #expect(store.draft?.exercise == "squat")
        #expect(!link.showingCapture)
    }

    @Test func standaloneCaptureRequiresWorkoutAuthorizationBeforeSensors() async {
        let link = WatchCaptureLink(activateConnectivity: false, authorization: CaptureHealthAuthorization(
            available: { true }, status: { .sharingDenied }, requestStatus: { .unnecessary }, request: {}))
        await link.startStandaloneCapture(exercise: "bench_press", notes: "")
        #expect(!CollectionStore.shared.recording)
        #expect(!link.startingCapture)
        #expect(!link.isCaptureWorkoutRunning)
        #expect(link.showingAuthorizationHelp)
        #expect(link.message == "请先允许体能训练权限")
        CollectionStore.shared.message = ""
    }

    private func record() -> CaptureRecord {
        CaptureRecord(session_id: UUID(), started_at: Date(), exercise: "squat", actual_count: 0,
            detected_count: 0, duration_seconds: 0.025, wrist: "left", watch_crown: "right", pace: "normal",
            watch_model: "test", os_version: "test", app_version: "test", algorithm_version: "test",
            participant_id: UUID(), notes: "", samples: [CaptureSample(t: 0, received_t: 0, x: 0, y: 0, z: 1),
                CaptureSample(t: 0.025, received_t: 0.025, x: 0, y: 0, z: 1)],
            gyroscope_samples: [], motion_samples: [], magnetometer_samples: [],
            sensor_availability: CaptureAvailability(gyroscope: false, device_motion: false, magnetometer: false),
            detected_events: [], reference_events_truncated: false)
    }

    @Test func failedUploadRetainsEditableCountAndSuccessfulRetryRemovesQueue() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var status = 500
        var sentCounts: [Int] = []
        let store = CollectionStore(folder: folder) { request in
            let json = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            sentCounts.append(json["actual_count"] as! Int)
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        store.draft = record()
        #expect(sentCounts.isEmpty)
        await store.persist(10)
        #expect(store.draft?.actual_count == 10)
        #expect(store.pending == 1)
        #expect(store.message.contains("上传失败（500）"))
        #expect(!store.message.contains("上传完成"))
        status = 201
        await store.persist(12)
        #expect(sentCounts == [10, 12])
        #expect(store.draft == nil)
        #expect(store.pending == 0)
        #expect(store.message == "上传完成")
    }

    @Test func onlyCreatedAcknowledgesTheOriginalCaptureBytes() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let statuses = [409, 429, 200, 201]
        var bodies: [Data] = []
        let queue = CaptureUploadQueue(folder: folder) { request in
            let status = statuses[bodies.count]
            bodies.append(try #require(request.httpBody))
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        let capture = record()
        let saved = try queue.save(capture)
        try #require(saved)
        let file = queue.file(for: capture.session_id)
        let original = try Data(contentsOf: file)
        for status in statuses {
            let response = try await queue.upload(file)
            #expect(response == status)
            #expect(bodies.last == original)
            #expect(queue.files() == (status == 201 ? [] : [file]))
        }
    }

    @Test func networkFailurePreservesQueueUntilExplicitDiscard() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = CollectionStore(folder: folder) { _ in throw URLError(.timedOut) }
        store.draft = record()
        await store.persist(8)
        #expect(store.draft?.actual_count == 8)
        #expect(store.pending == 1)
        #expect(store.message == String(localized: "上传失败，数据已保留，请重试"))
        store.discard()
        #expect(store.draft == nil)
        #expect(store.pending == 0)
    }
}
