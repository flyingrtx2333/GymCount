#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import Combine
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

@MainActor
struct CaptureHealthAuthorization {
    var available: () -> Bool
    var status: () -> HKAuthorizationStatus
    var requestStatus: () async throws -> HKAuthorizationRequestStatus
    var request: () async throws -> Void

    static func live(_ health: HKHealthStore) -> Self {
        Self(available: { HKHealthStore.isHealthDataAvailable() },
             status: { health.authorizationStatus(for: HKObjectType.workoutType()) },
             requestStatus: { try await health.statusForAuthorizationRequest(toShare: [HKObjectType.workoutType()], read: []) },
             request: { try await health.requestAuthorization(toShare: [HKObjectType.workoutType()], read: []) })
    }
}

@MainActor
final class WatchCaptureLink: NSObject, ObservableObject, WCSessionDelegate, HKWorkoutSessionDelegate {
    static let shared = WatchCaptureLink(activateConnectivity: true)
    @Published var showingCapture = false
    func selectCaptureExercise(_ exercise: String) { requestedExercise = exercise }
    func beginCaptureStart() { startingCapture = true }
    func finishCaptureStart() { startingCapture = false }

    @Published private(set) var requestedExercise = "squat"
    @Published var remoteSession = false
    @Published var showingPhoneReview = false
    @Published var requestingPhone = false
    @Published private(set) var startingCapture = false
    @Published var message = "" {
        didSet { CollectionStore.shared.message = message }
    }
    @Published var authorizing = false
    @Published private(set) var needsAuthorization = true
    @Published var showingAuthorizationHelp = false
    @Published private(set) var authorizationMessage = ""
    let health = HKHealthStore()
    let authorization: CaptureHealthAuthorization
    let authorizationLog = Logger(subsystem: "com.flyingrtx.GymCount.watchkitapp", category: "CaptureAuthorization")
    let captureLog = Logger(subsystem: "com.flyingrtx.GymCount.watchkitapp", category: "CaptureLifecycle")
    let allowsAutomaticAuthorization: Bool
    var workout: HKWorkoutSession?
    var pendingStandaloneStart: UUID?
    var isCaptureWorkoutRunning: Bool { workout?.state == .running }
    var activeID: UUID?
    var timer: Timer?
    var lastPublishedStatus: NSDictionary?
    var liveWorkoutObservation: AnyCancellable?
    var liveWorkoutDeadline: Date?
    var liveRetry: Task<Void, Never>?
    var liveWorkoutTimer: Task<Void, Never>?
    var liveWorkoutUpdate = LiveWorkoutUpdate(sentAt: 0, state: nil)
    enum MirrorStatus { case starting, active, unavailable }
    weak var mirroredWorkout: HKWorkoutSession?
    var mirroredWorkoutID: UUID?
    var mirrorStatus = MirrorStatus.unavailable
    var motionSubscription = MotionPreviewSubscription()
    var motionPreviewTask: Task<Void, Never>?
    var motionInFlight: (token: UUID, route: MotionPreviewSubscription.Route, sent: ContinuousClock.Instant)?
    var retryMotionMirrorAt: ContinuousClock.Instant?
    var sampleOrigin: Double?
    var completedFiles: [UUID: URL] = [:]
    var phoneRequestID: UUID?
    var attemptedInitialAuthorization = false
    var submittedWorkouts: Set<UUID> = []
    var submittedTimelines: Set<UUID> = []
    var preparingLegacyTimelines = false
    var preparedLegacyTimelines = false
    var timelineReadFailed = false
    var timelineRetries: [UUID: Task<Void, Never>] = [:]
    var timelineAttempts: [UUID: Int] = [:]
    var reportSensorIndex: [UUID: [UUID]] = [:]
    var indexedReportIDs: Set<UUID>?
    var reportSensorScanTask: Task<Void, Never>?
    var reportSensorScanGeneration = UUID()
    var reportSensorSyncing = false
    var reportSensorSyncRequested = false
    var reportSensorReadFailed = false
    var failedReportSensorTransfers: Set<String> = []
    var submittedReportSensors: Set<String> = []
    var reportSensorAttempts: [String: Int] = [:]
    var reportSensorRetries: [String: Task<Void, Never>] = [:]
    var reportRetries: [UUID: Task<Void, Never>] = [:]
    var reportAttempts: [UUID: Int] = [:]

    init(activateConnectivity: Bool, authorization: CaptureHealthAuthorization? = nil) {
        self.authorization = authorization ?? .live(health)
        allowsAutomaticAuthorization = activateConnectivity
        super.init()
        refreshAuthorization()
        if activateConnectivity && WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let keys = applicationContext[TrainingReminderPlan.exclusionsKey] as? [String] else { return }
        Task { @MainActor in NotificationManager.shared.setExcludedDays(keys) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if activationState == .activated {
                if let keys = session.receivedApplicationContext[TrainingReminderPlan.exclusionsKey] as? [String] {
                    NotificationManager.shared.setExcludedDays(keys)
                }
                self.observeLiveWorkout()
                self.syncWorkouts(retry: true)
            }
        }
    }
    private func observeLiveWorkout() {
        guard liveWorkoutObservation == nil else { return }
        let workouts = DataManager.shared
        liveWorkoutObservation = workouts.$currentSession
            .combineLatest(workouts.$requiresWorkoutRecovery, workouts.$countingFailed, workouts.$wholeWorkoutIdlePrompt)
            .combineLatest(workouts.$isSavingWorkout, workouts.healthKitManager.liveWorkout.$currentHeartRate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publishLiveWorkout() }
    }

    func mirrorWorkout(_ session: HKWorkoutSession, id: UUID) {
        if mirroredWorkout !== session {
            motionSubscription.set(false, via: .mirror)
            retryMotionMirrorAt = nil
        }
        mirroredWorkout = session
        mirroredWorkoutID = id
        mirrorStatus = .starting
        observeLiveWorkout()
        session.startMirroringToCompanionDevice { [weak self] started, error in
            Task { @MainActor in
                guard let self, self.mirroredWorkout === session else { return }
                guard started else {
                    guard self.mirrorStatus == .starting else { return }
                    self.captureLog.info("Workout mirroring unavailable: \(error?.localizedDescription ?? "", privacy: .public)")
                    self.mirrorStatus = .unavailable
                    return
                }
                self.replyToMirror(session)
            }
        }
    }

    private func replyToMirror(_ session: HKWorkoutSession) {
        guard mirroredWorkout === session else { return }
        mirrorStatus = .active
        publishLiveWorkout(send: false)
        sendMirroredUpdate()
    }

    func receiveMirrorRequests(_ messages: [Data], from session: HKWorkoutSession) {
        guard mirroredWorkout === session else { return }
        for message in messages {
            if message == LiveWorkoutUpdate.mirrorRequest {
                replyToMirror(session)
            } else if message == LiveMotionPacket.subscribe || message == LiveMotionPacket.unsubscribe {
                mirrorStatus = .active
                motionSubscription.set(message == LiveMotionPacket.subscribe, via: .mirror)
                updateMotionPreview(for: liveWorkoutUpdate.state)
            }
        }
    }

    private func sendMirroredUpdate(retry: Bool = false) {
        guard mirrorStatus == .active, let session = mirroredWorkout, session.state != .ended, session.state != .stopped,
              let id = liveWorkoutUpdate.state?.id, id == mirroredWorkoutID,
              let data = try? JSONEncoder().encode(liveWorkoutUpdate) else { return }
        let stamp = liveWorkoutUpdate.sentAt
        session.sendToRemoteWorkoutSession(data: data) { [weak self] ok, _ in
            if !ok && retry { Task { @MainActor in self?.retryLiveUpdate(stamp) } }
        }
    }

    private func sendLiveUpdate(retry: Bool) {
        sendMirroredUpdate(retry: retry)
        let session = WCSession.default
        let stamp = liveWorkoutUpdate.sentAt
        guard session.activationState == .activated, session.isReachable else {
            if retry { retryLiveUpdate(stamp) }
            return
        }
        session.sendMessage(liveWorkoutUpdate.message, replyHandler: nil) { [weak self] _ in
            if retry { Task { @MainActor in self?.retryLiveUpdate(stamp) } }
        }
    }

    // Keep the original timestamp so delivery on both transports cannot repeat a cue.
    private func retryLiveUpdate(_ stamp: TimeInterval) {
        guard stamp == liveWorkoutUpdate.sentAt, liveRetry == nil,
              let state = liveWorkoutUpdate.state, state.liveRepetition != nil || state.restAdvice != nil else { return }
        liveRetry = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            guard let self, !Task.isCancelled, stamp == self.liveWorkoutUpdate.sentAt,
                  Date().timeIntervalSince1970 - stamp < 3 else { return }
            self.sendLiveUpdate(retry: false)
        }
    }

    func publishLiveWorkout(send: Bool = true) {
        let workouts = DataManager.shared
        let now = Date()
        let snapshot = workouts.liveWorkout(at: now)
        if snapshot?.nextUpdate != liveWorkoutDeadline {
            liveWorkoutTimer?.cancel()
            liveWorkoutDeadline = snapshot?.nextUpdate
            liveWorkoutTimer = nil
            if let deadline = liveWorkoutDeadline {
                liveWorkoutTimer = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow))) }
                    catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.liveWorkoutDeadline = nil
                    self.publishLiveWorkout()
                }
            }
        }
        var state = snapshot?.state
        let metrics = workouts.healthKitManager.liveWorkout
        if let id = state?.id, id == metrics.workoutID {
            let reading = metrics.currentHeartRate
            state?.heartRate = reading?.beatsPerMinute
            state?.heartRateAt = reading?.date
        }
        if state == nil, let previous = liveWorkoutUpdate.state {
            if previous.phase == .finished {
                state = previous
            } else if workouts.currentSession == nil, let saved = workouts.workoutHistory.first(where: { $0.id == previous.id }) {
                state = previous.finishing(with: saved)
            }
        }
        updateMotionPreview(for: state)
        let changed = liveWorkoutUpdate.state != state
        guard changed || liveWorkoutUpdate.sentAt == 0 else { return }
        liveWorkoutUpdate = LiveWorkoutUpdate(sentAt: max(now.timeIntervalSince1970, liveWorkoutUpdate.sentAt + 0.0001), state: state)
        liveRetry?.cancel()
        liveRetry = nil
        if send && changed { sendLiveUpdate(retry: true) }
    }

    private func motionRoute(for state: LiveWorkoutState?) -> MotionPreviewSubscription.Route? {
        guard let state, state.phase != .finished, state.phase != .paused, state.phase != .saving else { return nil }
        let session = WCSession.default
        let reachable = session.activationState == .activated && session.isReachable
        let canMirror = mirroredWorkoutID == state.id && mirrorStatus == .active && mirroredWorkout?.state == .running
        let backingOff = retryMotionMirrorAt.map { $0 > .now } ?? false
        if backingOff, let fallback = motionSubscription.route(mirroring: false, reachable: reachable) { return fallback }
        return motionSubscription.route(mirroring: canMirror, reachable: reachable)
    }

    func updateMotionPreview(for state: LiveWorkoutState?) {
        let buffer = DataManager.shared.motionDetector.liveMotion
        guard let state, motionRoute(for: state) != nil else {
            buffer.selectWorkout(nil)
            motionPreviewTask?.cancel()
            motionPreviewTask = nil
            motionInFlight = nil
            return
        }
        buffer.selectWorkout(state.id)
        guard motionPreviewTask == nil else { return }
        motionPreviewTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
                guard let self else { return }
                guard let route = self.motionRoute(for: self.liveWorkoutUpdate.state) else {
                    self.updateMotionPreview(for: nil)
                    return
                }
                self.sendMotionPreview(from: buffer, via: route)
            }
        }
    }

    private func sendMotionPreview(from buffer: LiveMotionBuffer, via route: MotionPreviewSubscription.Route) {
        let now = ContinuousClock.now
        if route == .mirror, let retryMotionMirrorAt, retryMotionMirrorAt > now { return }
        if let flight = motionInFlight, flight.route == route, flight.sent.duration(to: now) < .seconds(2) { return }
        guard let packet = buffer.drain() else { return }
        let token = UUID()
        motionInFlight = (token, route, now)
        let complete: @Sendable (Bool) -> Void = { [weak self] success in
            Task { @MainActor in
                guard let self, self.motionInFlight?.token == token else { return }
                self.motionInFlight = nil
                if route == .mirror {
                    self.retryMotionMirrorAt = success ? nil : .now.advanced(by: .seconds(2))
                }
            }
        }
        switch route {
        case .mirror:
            guard let workout = mirroredWorkout, let data = packet.mirroredData else { complete(false); return }
            workout.sendToRemoteWorkoutSession(data: data) { success, _ in complete(success) }
        case .connectivity:
            WCSession.default.sendMessage(packet.message, replyHandler: { _ in complete(true) }, errorHandler: { _ in complete(false) })
        }
    }

}

extension WatchCaptureLink {
    // Entering capture requests permission once; returning from the system sheet must not reopen it.
    func requestInitialCaptureAuthorization() async {
        guard allowsAutomaticAuthorization, !attemptedInitialAuthorization, !authorizing,
              !CollectionStore.shared.recording, CollectionStore.shared.draft == nil else { return }
        attemptedInitialAuthorization = true
        _ = await authorizeCapture()
    }

    func refreshAuthorization() {
        needsAuthorization = !authorization.available() || authorization.status() != .sharingAuthorized
        if !needsAuthorization {
            authorizationMessage = ""
            showingAuthorizationHelp = false
        }
    }

    func authorizeCapture() async -> Bool {
        guard authorization.available() else {
            authorizationMessage = String(localized: "健康功能暂不可用"); showingAuthorizationHelp = true; return false
        }
        refreshAuthorization()
        if !needsAuthorization { return true }
        guard !authorizing else { return false }
        authorizing = true; authorizationMessage = ""
        defer { authorizing = false; refreshAuthorization() }
        do {
            let requestStatus = try await authorization.requestStatus()
            authorizationLog.info("Checking workout write permission: status=\(self.authorization.status().rawValue), request=\(requestStatus.rawValue)")
            // Already-decided permissions do not present a sheet. Never promise another popup.
            if requestStatus != .unnecessary { try await authorization.request() }
            refreshAuthorization()
            guard !needsAuthorization else {
                authorizationMessage = String(localized: "手表尚未获得体能训练权限")
                showingAuthorizationHelp = true
                WKInterfaceDevice.current().play(.failure)
                return false
            }
            return true
        } catch {
            let failure = error as NSError
            authorizationLog.error("Authorization failed: \(failure.domain, privacy: .public) / \(failure.code)")
            authorizationMessage = String(localized: "权限检查失败（\(failure.code)），请重试")
            showingAuthorizationHelp = true
            WKInterfaceDevice.current().play(.failure)
            return false
        }
    }
}
#endif
