import Combine
import Foundation
import HealthKit
import os

/// Owns one whole-training HealthKit session. Missing samples stay missing.
@MainActor
final class LiveWorkoutMetrics: NSObject, ObservableObject {
    struct HeartRatePoint: Equatable, Sendable {
        let date: Date
        let beatsPerMinute: Double

        private static let staleAfter: TimeInterval = 15

        // Wake at the sample deadline. A failed query must not cause a busy loop.
        static func nextCheck(since start: Date, latest: Self?, at now: Date) -> TimeInterval {
            let age = now.timeIntervalSince(max(start, latest?.date ?? start))
            return age >= staleAfter ? 10 : max(1, staleAfter - age)
        }

        // Recheck before the phone's 30-second live window expires. Never
        // search across a pause or before the last observed sample.
        static func recoveryWindow(since start: Date, latest: Self?, at now: Date) -> DateInterval? {
            let last = max(start, latest?.date ?? start)
            guard now.timeIntervalSince(last) >= staleAfter else { return nil }
            return DateInterval(start: max(last, now.addingTimeInterval(-30)), end: now)
        }

        func canReplace(_ last: Self?, since start: Date, at now: Date) -> Bool {
            guard (1...300).contains(beatsPerMinute), date >= start, date <= now else { return false }
            return last.map { date > $0.date } ?? true
        }
    }

    struct Result: Equatable, Sendable {
        let workoutUUID: UUID?
        let activeEnergyKilocalories: Double?
        let averageHeartRate: Double?
        let maximumHeartRate: Double?
        let heartRateSamples: [HeartRatePoint]
    }

    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false {
        didSet {
            guard oldValue != isPaused, isRunning, !isFinishing else { return }
            if isPaused { heartRateRecovery?.cancel() }
            else { monitorHeartRate(since: .now) }
        }
    }
    @Published private(set) var isFinishing = false
    @Published private(set) var currentHeartRate: HeartRatePoint?
    private var heartRateRecovery: Task<Void, Never>?
    @Published private(set) var activeEnergyKilocalories: Double?
    @Published private(set) var errorMessage: String?
    private(set) var workoutID: UUID?

    private let healthStore: HKHealthStore
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var isStarting = false
    private var generation = UUID()
    private var startedAt: Date?
    private var endedAt: Date?
    private var averageHeartRate: Double?
    private var maximumHeartRate: Double?
    private var heartRateSamples: [HeartRatePoint] = []
    private var finishedResult: Result?
    private var finishTask: Task<Result, Error>?
    private var stopContinuation: CheckedContinuation<Void, Error>?
    private var stopTimeout: Task<Void, Never>?
    private let heartRateType = HKQuantityType(.heartRate)
    private let energyType = HKQuantityType(.activeEnergyBurned)
    private let heartRateUnit = HKUnit.count().unitDivided(by: .minute())
    private nonisolated static let maximumHeartRatePoints = 4_096
    private let saveLog = Logger(subsystem: "com.flyingrtx.GymCount.watchkitapp", category: "WorkoutSave")

    init(healthStore: HKHealthStore) { self.healthStore = healthStore }

    func begin(id: UUID, startDate: Date) async throws {
        guard !isStarting, session == nil, !isFinishing else {
            throw failure("训练正在进行中")
        }
        isStarting = true
        let token = UUID()
        generation = token
        workoutID = id
        errorMessage = nil
        finishedResult = nil
        heartRateSamples = []
        currentHeartRate = nil
        averageHeartRate = nil
        maximumHeartRate = nil
        activeEnergyKilocalories = nil
        startedAt = startDate
        endedAt = nil
        defer { if generation == token { isStarting = false } }
        do {
            guard HKHealthStore.isHealthDataAvailable() else { throw failure("健康数据暂不可用") }
            try await healthStore.requestAuthorization(toShare: [.workoutType(), energyType],
                read: [.workoutType(), energyType, heartRateType])
            guard generation == token else { throw CancellationError() }
            guard healthStore.authorizationStatus(for: .workoutType()) == .sharingAuthorized else {
                throw failure("请先允许写入体能训练")
            }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .traditionalStrengthTraining
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            self.session = session
            self.builder = builder
            session.delegate = self
            builder.delegate = self
            let source = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            if !source.typesToCollect.contains(heartRateType) {
                source.enableCollection(for: heartRateType, predicate: nil)
            }
            builder.dataSource = source
            try await builder.addMetadata([
                HKMetadataKeySyncIdentifier: "com.flyingrtx.GymCount.workout.\(id.uuidString)",
                HKMetadataKeySyncVersion: 1,
                "app_name": "GymCount",
                "whole_workout": true
            ])
            guard generation == token else { throw CancellationError() }
            session.startActivity(with: startDate)
            try await builder.beginCollection(at: startDate)
            guard generation == token, self.session === session else { throw CancellationError() }
            isRunning = true
            if !isPaused { monitorHeartRate(since: startDate) }
            #if DEBUG || GYMCOUNT_CAPTURE
            WatchCaptureLink.shared.mirrorWorkout(session, id: id)
            #endif
        } catch {
            if generation == token {
                errorMessage = error.localizedDescription
                releaseSession(discard: true)
            }
            throw error
        }
    }

    func pause() {
        guard isRunning, !isPaused, !isFinishing else { return }
        session?.pause()
        isPaused = true
    }

    func resume() {
        guard isRunning, isPaused, !isFinishing else { return }
        session?.resume()
        isPaused = false
    }

    /// Repeated save taps await the same HealthKit write.
    func finish(at endDate: Date, saveToHealth: Bool = true) async throws -> Result {
        if let finishedResult { return finishedResult }
        if let finishTask { return try await finishTask.value }
        guard let session, let builder, !isStarting else {
            throw failure(errorMessage ?? "没有进行中的健康训练")
        }
        guard let startedAt, endDate >= startedAt else { throw failure("训练时间无效") }
        endedAt = endDate
        isFinishing = true
        heartRateRecovery?.cancel()
        let task = Task { @MainActor in
            let started = ProcessInfo.processInfo.systemUptime
            let trace = WorkoutSaveDiagnostics.shared.begin("health.finish")
            defer { trace.end(outcome: "returned") }
            var phase = "health_stop"
            var phaseStarted = started
            var phaseTrace = WorkoutSaveDiagnostics.shared.begin("health.stop")
            do {
                try await waitForSessionStop(session, at: endDate)
                phaseTrace.end()
                saveLog.notice("phase=health_stop seconds=\(ProcessInfo.processInfo.systemUptime - phaseStarted)")
                phase = "health_collection"
                phaseStarted = ProcessInfo.processInfo.systemUptime
                phaseTrace = WorkoutSaveDiagnostics.shared.begin("health.collection")
                try await builder.endCollection(at: endDate)
                phaseTrace.end()
                saveLog.notice("phase=health_collection seconds=\(ProcessInfo.processInfo.systemUptime - phaseStarted)")
                collectStatistics(from: builder)
                guard saveToHealth else {
                    let result = snapshot(workoutUUID: nil)
                    finishedResult = result
                    releaseSession(discard: true)
                    return result
                }
                phase = "health_commit"
                phaseStarted = ProcessInfo.processInfo.systemUptime
                phaseTrace = WorkoutSaveDiagnostics.shared.begin("health.commit")
                guard let workout = try await builder.finishWorkout() else {
                    throw failure("健康训练保存失败，请重试")
                }
                phaseTrace.end()
                saveLog.notice("phase=health_commit seconds=\(ProcessInfo.processInfo.systemUptime - phaseStarted)")
                // The live builder already supplied measured statistics and chart points.
                let result = snapshot(workoutUUID: workout.uuid)
                finishedResult = result
                releaseSession(discard: false)
                saveLog.notice("phase=health_total seconds=\(ProcessInfo.processInfo.systemUptime - started)")
                return result
            } catch {
                phaseTrace.end(outcome: "error", error: error)
                let failure = error as NSError
                saveLog.error("phase=\(phase, privacy: .public) seconds=\(ProcessInfo.processInfo.systemUptime - phaseStarted) error_domain=\(failure.domain, privacy: .public) error_code=\(failure.code)")
                errorMessage = error.localizedDescription
                releaseSession(discard: true)
                throw error
            }
        }
        finishTask = task
        defer {
            finishTask = nil
            isFinishing = false
        }
        return try await task.value
    }

    func snapshot() -> Result { finishedResult ?? snapshot(workoutUUID: nil) }

    func discard(id: UUID? = nil) {
        guard !isFinishing, id == nil || id == workoutID else { return }
        generation = UUID()
        isStarting = false
        releaseSession(discard: true)
        finishedResult = nil
        workoutID = nil
        startedAt = nil
        endedAt = nil
        heartRateSamples = []
        currentHeartRate = nil
        averageHeartRate = nil
        maximumHeartRate = nil
        activeEnergyKilocalories = nil
        errorMessage = nil
    }

    private func snapshot(workoutUUID: UUID?) -> Result {
        Result(workoutUUID: workoutUUID, activeEnergyKilocalories: activeEnergyKilocalories,
            averageHeartRate: averageHeartRate, maximumHeartRate: maximumHeartRate,
            heartRateSamples: heartRateSamples.filter {
                $0.date >= (startedAt ?? .distantPast) && $0.date <= (endedAt ?? .distantFuture)
            })
    }

    private func waitForSessionStop(_ session: HKWorkoutSession, at endDate: Date) async throws {
        if session.state == .stopped || session.state == .ended { return }
        try await withCheckedThrowingContinuation { continuation in
            stopContinuation = continuation
            stopTimeout = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                self?.completeStopWait(throwing: self?.failure("健康训练结束超时，请重试"))
            }
            session.stopActivity(with: endDate)
        }
    }

    private func completeStopWait(throwing error: Error? = nil) {
        stopTimeout?.cancel()
        stopTimeout = nil
        let continuation = stopContinuation
        stopContinuation = nil
        if let error { continuation?.resume(throwing: error) }
        else { continuation?.resume() }
    }

    private func releaseSession(discard: Bool) {
        heartRateRecovery?.cancel()
        heartRateRecovery = nil
        session?.delegate = nil
        builder?.delegate = nil
        if session?.state != .ended { session?.end() }
        if discard { builder?.discardWorkout() }
        session = nil
        builder = nil
        isRunning = false
        isPaused = false
    }

    private func collectStatistics(from builder: HKLiveWorkoutBuilder) {
        if let stats = builder.statistics(for: energyType),
           let value = stats.sumQuantity()?.doubleValue(for: .kilocalorie()),
           value.isFinite, value >= 0 {
            activeEnergyKilocalories = value
        }
        guard let stats = builder.statistics(for: heartRateType) else { return }
        averageHeartRate = positive(stats.averageQuantity()?.doubleValue(for: heartRateUnit))
        maximumHeartRate = positive(stats.maximumQuantity()?.doubleValue(for: heartRateUnit))
        guard let value = positive(stats.mostRecentQuantity()?.doubleValue(for: heartRateUnit)),
              let date = stats.mostRecentQuantityDateInterval()?.end else { return }
        let point = HeartRatePoint(date: date, beatsPerMinute: value)
        if let startedAt, point.canReplace(currentHeartRate, since: startedAt, at: .now) {
            currentHeartRate = point
        }
        if let last = heartRateSamples.last, last.date == date {
            heartRateSamples[heartRateSamples.count - 1] = point
        } else if heartRateSamples.last.map({ $0.date < date }) ?? true {
            heartRateSamples.append(point)
            if heartRateSamples.count > Self.maximumHeartRatePoints {
                heartRateSamples = compactedHeartRate(heartRateSamples,
                    limit: Self.maximumHeartRatePoints / 2)
            }
        }
    }

    // Rep updates can continue while the builder's heart-rate callback stalls.
    // Only query when stale. Fallback readings are for the live display alone,
    // leaving the builder's saved samples and workout statistics authoritative.
    private func monitorHeartRate(since start: Date) {
        heartRateRecovery?.cancel()
        heartRateRecovery = Task { [weak self] in
            while !Task.isCancelled {
                let delay = HeartRatePoint.nextCheck(since: start, latest: self?.currentHeartRate, at: .now)
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                guard let self, self.isRunning, !self.isPaused, !self.isFinishing,
                      let builder = self.builder else { return }
                let now = Date()
                guard self.session?.state == .running,
                      HeartRatePoint.recoveryWindow(since: start, latest: self.currentHeartRate, at: now) != nil
                else { continue }
                self.saveLog.info("live heart rate stale, checking builder")
                self.collectStatistics(from: builder)
                guard let window = HeartRatePoint.recoveryWindow(since: start, latest: self.currentHeartRate, at: now),
                      let point = await self.latestWatchHeartRate(in: window),
                      !Task.isCancelled, self.builder === builder, self.session?.state == .running,
                      point.canReplace(self.currentHeartRate, since: window.start, at: window.end),
                      -point.date.timeIntervalSinceNow <= 30 else { continue }
                self.saveLog.info("live heart rate recovered from local sample")
                self.currentHeartRate = point
            }
        }
    }

    private func latestWatchHeartRate(in window: DateInterval) async -> HeartRatePoint? {
        let filter = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: window.start, end: window.end,
                                        options: [.strictStartDate, .strictEndDate]),
            HKQuery.predicateForObjects(from: [HKDevice.local()]),
            NSCompoundPredicate(notPredicateWithSubpredicate:
                HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyWasUserEntered, allowedValues: [true]))
        ])
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: heartRateType, predicate: filter)],
                                            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        guard let sample = try? await query.result(for: healthStore).first, sample.count == 1 else { return nil }
        return HeartRatePoint(date: sample.endDate, beatsPerMinute: sample.quantity.doubleValue(for: heartRateUnit))
    }

    // Keep original observations, including both endpoints. Averages/maximums come
    // directly from HealthKit statistics and never from this compact chart trace.
    private func compactedHeartRate(_ points: [HeartRatePoint],
        limit: Int = LiveWorkoutMetrics.maximumHeartRatePoints) -> [HeartRatePoint] {
        let sorted = points.sorted { $0.date < $1.date }
        var unique: [HeartRatePoint] = []
        for point in sorted {
            if unique.last?.date == point.date { unique[unique.count - 1] = point }
            else { unique.append(point) }
        }
        guard unique.count > limit else { return unique }
        return (0..<limit).map { index in
            unique[index * (unique.count - 1) / (limit - 1)]
        }
    }

    private func positive(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && (1...300).contains($0) ? $0 : nil }
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "PowerReps.LiveWorkout", code: 1,
            userInfo: [NSLocalizedDescriptionKey: NSLocalizedString(message, comment: "")])
    }
}

extension LiveWorkoutMetrics: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    #if DEBUG || GYMCOUNT_CAPTURE
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        Task { @MainActor in WatchCaptureLink.shared.receiveMirrorRequests(data, from: workoutSession) }
    }
    #endif

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor [weak self] in
            guard let self, self.session === workoutSession else { return }
            switch toState {
            case .running: isPaused = false
            case .paused: isPaused = true
            case .stopped:
                if isFinishing { completeStopWait() }
            case .ended:
                if isFinishing { completeStopWait() }
                else {
                    errorMessage = String(localized: "健康训练已中断")
                    releaseSession(discard: true)
                }
            default: break
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.session === workoutSession else { return }
            errorMessage = error.localizedDescription
            completeStopWait(throwing: error)
            releaseSession(discard: true)
        }
    }

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
        didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor [weak self] in
            guard let self, self.builder === workoutBuilder else { return }
            collectStatistics(from: workoutBuilder)
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
