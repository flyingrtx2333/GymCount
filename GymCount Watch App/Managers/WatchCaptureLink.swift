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
    var liveDelivery = LiveUpdateDelivery()
    var phoneSupportsLiveReceipt = false
    var mirrorBackoff = MirrorStartBackoff()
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
