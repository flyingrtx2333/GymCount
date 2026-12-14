import Foundation
@preconcurrency import AVFoundation
import WatchConnectivity
import UIKit
import Combine
import HealthKit
import OSLog
import Network

enum WorkoutSyncState: Equatable {
    case idle, connecting, unpaired, notInstalled, waiting, receiving, succeeded, failed
    var title: String { switch self {
        case .idle: String(localized: "手表同步")
        case .connecting: String(localized: "正在连接手表…")
        case .unpaired: String(localized: "尚未配对手表")
        case .notInstalled: String(localized: "请安装手表应用")
        case .waiting: String(localized: "等待手表连接")
        case .receiving: String(localized: "正在接收记录")
        case .succeeded: String(localized: "已同步")
        case .failed: String(localized: "同步失败")
    } }
    var symbol: String { switch self {
        case .succeeded: "checkmark.circle"
        case .failed: "exclamationmark.circle"
        case .connecting, .receiving: "arrow.triangle.2.circlepath"
        default: "applewatch"
    } }
}

enum CaptureSampleReceiveState: Equatable {
    case receiving(UUID), succeeded, failed(String)
    var isReceiving: Bool { if case .receiving = self { true } else { false } }
    var message: String { switch self {
        case .receiving: String(localized: "正在接收采样…")
        case .succeeded: String(localized: "采样已接收")
        case .failed(let message): message
    } }
}

@MainActor
final class PhoneCaptureStore: NSObject, ObservableObject, WCSessionDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published var busy = false
    @Published var uploading = false
    @Published var uploadStatus: CaptureUploadStatus?
    @Published var completedCaptureID: UUID?
    @Published var recording = false
    @Published var starting = false
    @Published var count = 0
    @Published var message = ""
    @Published var history: [VideoCaptureManifest] = []
    @Published var cameraReady = false
    @Published var cameraDevice: AVCaptureDevice?
    @Published var benchReviews: [UUID: BenchAnalysis] = [:]
    @Published var sampleReceiveStates: [UUID: CaptureSampleReceiveState] = [:]
    @Published var actualCountErrors: [UUID: String] = [:]
    @Published var workoutSyncMessage = ""
    @Published var workoutSyncState = WorkoutSyncState.idle {
        didSet {
            if workoutSyncState != .receiving && workoutSyncState != .connecting { workoutActivity.cancelTimeout() }
        }
    }
    @Published var watchSetupState = WatchSetupState.checking
    @Published var unavailableTimelineIDs: Set<UUID> = []
    let workoutStore: PhoneWorkoutStore?
    nonisolated let workoutInbox: URL
    nonisolated let workoutReceiverID: String
    #if GYMCOUNT_SYNC
    let liveTraining: PhoneLiveTraining
    var motionPreviewRequested = false
    var mirroredWorkout: HKWorkoutSession?
    var mirroredWorkoutID: UUID?
    #endif
    var watchAppPresence: WatchAppPresence
    let connectivityEnabled: Bool
    let workoutActivity = WorkoutSyncActivity()
    var workoutRequestGeneration = UUID()
    let camera = AVCaptureSession()
    let health = HKHealthStore()
    let movie = AVCaptureMovieFileOutput()
    let cameraQueue = DispatchQueue(label: "GymCount.camera")
    var captureRotation: AVCaptureDevice.RotationCoordinator?
    var active: VideoCaptureManifest?
    var watchdog: Timer?
    var configuring = false
    var commandGeneration = UUID()
    var captureScreenToken: UUID?
    var lastCaptureStatus: [UUID: NSDictionary] = [:]
    let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("VideoCaptures", isDirectory: true)
    static let uploadLogger = Logger(subsystem: "com.flyingrtx.GymCount", category: "CaptureUpload")
    lazy var uploadNetworkMonitor: NWPathMonitor = {
        let monitor = NWPathMonitor()
        monitor.start(queue: DispatchQueue(label: "GymCount.capture-network"))
        return monitor
    }()

    var pendingReminderExclusions: Set<String>?
    var workoutInboxRevision = 0
    var drainingInbox = false
    var timelineInboxRevision = 0
    var drainingTimelines = false

    init(workoutStore: PhoneWorkoutStore? = nil, defaults: UserDefaults = .standard, activateConnectivity: Bool = true) {
        self.workoutStore = workoutStore
        let hasWatchHistory = workoutStore?.lastSyncAt != nil || workoutStore?.history.contains {
            $0.watchSummary != nil || $0.legacySummary != nil
        } == true
        watchAppPresence = WatchAppPresence(defaults: defaults, hasWatchHistory: hasWatchHistory)
        workoutInbox = (workoutStore?.snapshotURL.deletingLastPathComponent() ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]).appendingPathComponent("IncomingWorkouts")
        workoutReceiverID = defaults.string(forKey: "watchSync.receiverID.v2") ?? UUID().uuidString
        defaults.set(workoutReceiverID, forKey: "watchSync.receiverID.v2")
    #if GYMCOUNT_SYNC
        liveTraining = PhoneLiveTraining(defaults: defaults)
    #endif
        connectivityEnabled = activateConnectivity
        super.init()
        #if GYMCOUNT_SYNC
        if activateConnectivity && HKHealthStore.isHealthDataAvailable() {
            health.workoutSessionMirroringStartHandler = { [weak self] session in
                let deadline = Date.now.addingTimeInterval(10)
                Task { @MainActor in self?.attachMirroredWorkout(session, until: deadline) }
            }
        }
        #endif
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
        if activateConnectivity && WCSession.isSupported() { WCSession.default.delegate = self; WCSession.default.activate() }
    }

    #if GYMCOUNT_SYNC
    enum WorkoutStartOutcome { case started, alreadyActive }

    func startLiveWorkout(_ exercise: ExerciseType, weight: Double? = nil,
                          willSendStart: () -> Void = {}) async throws -> WorkoutStartOutcome {
        try Task.checkCancellation()
        guard exercise.canStartWorkout else {
            throw CaptureError.text(String(localized: "手表计数仍在校准"))
        }
        guard connectivityEnabled, WCSession.isSupported() else {
            throw CaptureError.text(String(localized: "请打开配套手表应用，并让手机与手表保持连接"))
        }
        let session = WCSession.default
        // A Siri invocation can launch the process before the first WCSession activation finishes.
        for _ in 0..<30 {
            if session.activationState == .activated { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let setup = refreshWatchSetup()
        guard setup == .ready || setup == .waiting else {
            requestLiveWorkout()
            throw CaptureError.text(liveTraining.connection.title)
        }
        if !session.isReachable {
            try await openWatchApp(location: .unknown)
            for _ in 0..<50 {
                if session.isReachable { break }
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        try Task.checkCancellation()
        let status = try await request(["kind": LiveWorkoutUpdate.requestKind])
        try Task.checkCancellation()
        if let update = LiveWorkoutUpdate.decode(status), let state = update.state, state.phase != .finished {
            receiveLiveWorkout(update, from: session, announce: false)
            return .alreadyActive
        }
        guard status["supportsStart"] as? Bool == true else {
            liveTraining.setConnection(.updateRequired)
            throw CaptureError.text(liveTraining.connection.title)
        }
        var command: [String: Any] = ["kind": LiveWorkoutUpdate.startKind, "exercise": exercise.rawValue]
        if let weight {
            // Older Watch builds ignore an unknown weight field and would record a different load.
            guard status["supportsStartWeight"] as? Bool == true else {
                throw CaptureError.text(String(localized: "请更新手表上的健身计数器"))
            }
            command["weight"] = weight
        }
        // This is the point of no return. A WCSession message cannot be recalled.
        try Task.checkCancellation()
        willSendStart()
        let response = try await request(command)
        guard let update = LiveWorkoutUpdate.decode(response), let state = update.state else {
            throw CaptureError.text(String(localized: "手表响应超时"))
        }
        receiveLiveWorkout(update, from: session, announce: true)
        guard state.exercise == exercise, state.phase != .finished, weight == nil || state.weight == weight else {
            throw CaptureError.text(String(localized: "计数未能开始，请在手表重试"))
        }
        return .started
    }

    func endLiveWorkout(_ id: UUID) async throws {
        let status = try await request(["kind": LiveWorkoutUpdate.requestKind])
        guard status["supportsEnd"] as? Bool == true else {
            throw CaptureError.text(String(localized: "请更新手表上的健身计数器"))
        }
        let reply = try await request(["kind": LiveWorkoutUpdate.endKind, "id": id.uuidString])
        if let update = LiveWorkoutUpdate.decode(reply) {
            receiveLiveWorkout(update, from: .default, announce: true)
        }
        requestWorkoutHistory()
    }

    func subscribeToMotionPreview(_ active: Bool) {
        motionPreviewRequested = active
        guard connectivityEnabled else { return }
        mirroredWorkout?.sendToRemoteWorkoutSession(data: active ? LiveMotionPacket.subscribe : LiveMotionPacket.unsubscribe) { _, _ in }
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessage(["kind": LiveMotionPacket.subscription, "active": active], replyHandler: nil, errorHandler: nil)
    }
    #endif

    func requestLiveWorkout() {
        #if GYMCOUNT_SYNC
        guard connectivityEnabled, WCSession.isSupported() else { return }
        let session = WCSession.default
        if mirroredWorkout != nil && (session.activationState != .activated || !session.isReachable) { return }
        switch refreshWatchSetup() {
        case .checking: liveTraining.setConnection(.checking); return
        case .unpaired: liveTraining.setConnection(.unpaired); return
        case .waiting: liveTraining.setConnection(.waiting); return
        case .notInstalled: liveTraining.setConnection(.notInstalled); return
        case .ready: break
        }
        guard session.isReachable else { liveTraining.setConnection(.waiting); return }
        session.sendMessage(["kind": LiveWorkoutUpdate.requestKind], replyHandler: { [weak self] reply in
            let update = LiveWorkoutUpdate.decode(reply)
            let supportsStart = reply["supportsStart"] as? Bool == true
            Task { @MainActor in
                guard let self, session.activationState == .activated, session.isReachable else { return }
                if let update { self.receiveLiveWorkout(update, from: session, announce: false) }
                if update == nil || (!supportsStart && self.liveTraining.workout == nil) {
                    self.liveTraining.setConnection(.updateRequired)
                }
            }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in
                if !session.isReachable, self?.mirroredWorkout == nil { self?.liveTraining.setConnection(.waiting) }
            }
        })
        #endif
    }

    func requestWorkoutHistory(force: Bool = false, timelineID: UUID? = nil) {
        guard connectivityEnabled, workoutStore != nil, WCSession.isSupported() else { return }
        if force {
            Task { @MainActor in await self.drainWorkoutInbox(); await self.drainTimelineInbox() }
        }
        let setup = refreshWatchSetup()
        if timelineID == nil && !force && (workoutSyncState == .receiving || workoutSyncState == .connecting) { return }
        let session = WCSession.default
        if setup == .checking {
            let generation = UUID(); workoutRequestGeneration = generation
            workoutSyncState = .connecting; workoutSyncMessage = workoutSyncState.title
            session.activate(); scheduleWorkoutTimeout(generation); return
        }
        guard setup != .unpaired else { workoutSyncState = .unpaired; workoutSyncMessage = workoutSyncState.title; return }
        guard setup == .ready else {
            workoutSyncState = setup == .waiting ? .waiting : .notInstalled
            workoutSyncMessage = workoutSyncState.title
            return
        }
        guard workoutActivity.beginRequest(force: force || timelineID != nil) else { return }
        let generation = UUID(); workoutRequestGeneration = generation
        var payload: [String: Any] = ["kind": WorkoutSync.requestKind, "receiver_id": workoutReceiverID,
                                      "timeline_version": 1, "workout_report_version": 1, WorkoutReportSensors.capabilityKey: 1,
                                      WorkoutSync.exerciseCapabilityKey: ExerciseType.allCases.map(\.rawValue), "force": force]
        if let timelineID { payload["timeline_id"] = timelineID.uuidString; unavailableTimelineIDs.remove(timelineID) }
        let pending = session.outstandingUserInfoTransfers.filter { $0.userInfo["kind"] as? String == WorkoutSync.requestKind }
        if force { pending.forEach { $0.cancel() } }
        if force || pending.isEmpty { session.transferUserInfo(payload) }
        // Reachability is for live messages; background transfers can keep
        // receiving while the Watch app is not reachable.
        workoutSyncState = session.isReachable ? .connecting : .waiting
        workoutSyncMessage = workoutSyncState.title
        scheduleWorkoutTimeout(generation)
        if session.isReachable {
            session.sendMessage(payload, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    guard let self, self.workoutRequestGeneration == generation else { return }
                    if self.handleTimelineFailure(reply) { return }
                    if reply["exercise_update_required"] as? Bool == true {
                        self.workoutSyncState = .failed
                        self.workoutSyncMessage = String(localized: "请更新手机 App 以同步新增动作")
                        return
                    }
                    if let timelineID, reply["workout_timeline_id"] as? String == timelineID.uuidString,
                       reply["workout_timeline_available"] as? Bool == false {
                        self.unavailableTimelineIDs.insert(timelineID)
                    }
                    if reply["workout_history_ready"] as? Bool != true {
                        self.workoutSyncState = .failed
                        self.workoutSyncMessage = String(localized: "请先更新手表应用，再同步训练记录")
                    } else if reply["workout_history_pending"] as? Int == 0,
                              (reply["workout_timeline_pending"] as? Int ?? 0) == 0 {
                        let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                        guard self.workoutRequestGeneration == generation else { return }
                        if confirmed {
                            self.workoutSyncState = .succeeded; self.workoutSyncMessage = self.workoutSyncState.title
                        } else { self.workoutSyncState = .failed; self.workoutSyncMessage = self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试") }
                    }
                }
            }, errorHandler: { _ in
                // The background request is already queued. Only an inactivity
                // deadline may move an active sync back to waiting.
            })
        }
    }

    #if GYMCOUNT_SYNC
    func receiveLiveWorkout(_ update: LiveWorkoutUpdate, from session: WCSession, announce: Bool) {
        guard session.activationState == .activated, session.isPaired else { return }
        if let state = update.state { matchMirroredStart(state) }
        receiveConfirmedWorkout(update, announce: announce)
    }

    func receiveConfirmedWorkout(_ update: LiveWorkoutUpdate, announce: Bool) {
        watchAppPresence.confirmLiveReply()
        if watchSetupState != .ready { watchSetupState = .ready }
        liveTraining.receive(update, announce: announce)
    }
    #endif

    func refreshWatchSetup() -> WatchSetupState {
        let session = WCSession.default
        let state: WatchSetupState = session.activationState == .activated
            ? watchAppPresence.state(paired: session.isPaired, installed: session.isWatchAppInstalled,
                                     reachable: session.isReachable, directory: session.watchDirectoryURL)
            : .checking
        if watchSetupState != state { watchSetupState = state }
        return state
    }
    func scheduleWorkoutTimeout(_ generation: UUID) {
        guard workoutSyncState == .receiving || workoutSyncState == .connecting else { return }
        workoutActivity.restartTimeout { [weak self] in
            guard let self, self.workoutRequestGeneration == generation,
                  self.workoutSyncState == .receiving || self.workoutSyncState == .connecting else { return }
            self.workoutSyncState = .waiting; self.workoutSyncMessage = self.workoutSyncState.title
        }
    }

    func handleTimelineFailure(_ reply: [String: Any]) -> Bool {
        guard reply["workout_timeline_failed"] as? Bool == true else { return false }
        workoutSyncState = .failed
        workoutSyncMessage = String(localized: "训练时间轴接收失败，请重试同步")
        return true
    }

    func receiveWorkoutHistory(_ payload: [String: Any]) async -> [String: Any]? {
        guard [WorkoutSync.batchKind, WorkoutSync.reportFileKind].contains(payload["kind"] as? String ?? "") else { return nil }
        do {
            guard let workoutStore else { throw WorkoutSync.Failure.invalidPayload }
            if payload["kind"] as? String == WorkoutSync.reportFileKind {
                guard payload["receiver_id"] as? String == workoutReceiverID else {
                    throw WorkoutSync.Failure.invalidPayload
                }
            }
            let records = try WorkoutSync.decode(payload)
            try await workoutStore.receiveWatchHistory(records)
            #if GYMCOUNT_SYNC
            if let id = liveTraining.workout?.id, records.contains(where: { $0.id == id }),
               let saved = workoutStore.history.first(where: { $0.id == id })?.watchSummary {
                liveTraining.confirmSavedWorkout(saved)
            }
            #endif
            watchAppPresence.confirmPreviousUse()
            if watchSetupState == .notInstalled {
                _ = refreshWatchSetup()
                requestLiveWorkout()
            }
            workoutRequestGeneration = UUID()
            if workoutSyncState != .receiving { workoutSyncState = .receiving }
            scheduleWorkoutTimeout(workoutRequestGeneration)
            let progress = String(localized: "已接收 \(records.count) 条手表记录")
            if workoutSyncMessage != progress { workoutSyncMessage = progress }
            return ["kind": WorkoutSync.receiptKind, "receiver_id": workoutReceiverID,
                    "workout_report_version": 1, "ids": records.map { $0.id.uuidString }]
        } catch {
            workoutSyncState = .failed
            workoutSyncMessage = String(localized: "手表记录保存失败，原记录仍保留在手表，请稍后重试")
            return ["error": workoutSyncMessage]
        }
    }

    func queueWorkoutReceipt(_ receipt: [String: Any]) {
        guard receipt["kind"] as? String == WorkoutSync.receiptKind else { return }
        let session = WCSession.default
        let ids = WorkoutSync.ids(receipt)
        let exists = session.outstandingUserInfoTransfers.contains {
            $0.userInfo["kind"] as? String == WorkoutSync.receiptKind && WorkoutSync.ids($0.userInfo) == ids
        }
        if !exists { session.transferUserInfo(receipt) }
        if session.isReachable {
            let generation = workoutRequestGeneration
            session.sendMessage(receipt, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    guard let self, self.workoutRequestGeneration == generation else { return }
                    if self.handleTimelineFailure(reply) { return }
                    guard reply["workout_history_ready"] as? Bool == true,
                          reply["workout_history_pending"] as? Int == 0,
                          (reply["workout_timeline_pending"] as? Int ?? 0) == 0 else { return }
                    let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                    guard self.workoutRequestGeneration == generation else { return }
                    if confirmed {
                        self.workoutSyncState = .succeeded; self.workoutSyncMessage = self.workoutSyncState.title
                    } else { self.workoutSyncState = .failed; self.workoutSyncMessage = self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试") }
                }
            }, errorHandler: nil)
        }
        Task { @MainActor in await self.drainTimelineInbox() }
    }

    func receiveWorkoutTimeline(_ file: URL, metadata: [String: Any]) async -> Bool {
        do {
            guard let workoutStore,
                  let text = metadata["id"] as? String, let id = UUID(uuidString: text),
                  metadata["receiver_id"].map({ ($0 as? String) == workoutReceiverID }) ?? true else {
                throw WorkoutSync.Failure.invalidPayload
            }
            // Tombstoned records are intentionally discarded and acknowledged.
            // Every other receipt follows successful atomic persistence.
            let isReportSensor = metadata["kind"] as? String == WorkoutReportSensors.fileKind
            var receipt: [String: Any] = ["kind": isReportSensor ? WorkoutReportSensors.receiptKind : WorkoutTimeline.receiptKind,
                "receiver_id": workoutReceiverID, "ids": [id.uuidString]]
            if isReportSensor {
                guard metadata["receiver_id"] as? String == workoutReceiverID,
                      let parentText = metadata["workout_id"] as? String,
                      let parentID = UUID(uuidString: parentText) else { throw WorkoutSync.Failure.invalidPayload }
                try await workoutStore.receiveWatchReportSensorFile(file, workoutID: parentID, segmentID: id)
                receipt["workout_id"] = parentID.uuidString
                unavailableTimelineIDs.remove(parentID)
            } else {
                try await workoutStore.receiveWatchTimelineFile(file, id: id)
                unavailableTimelineIDs.remove(id)
            }
            workoutSyncState = .receiving; workoutSyncMessage = workoutSyncState.title
            scheduleWorkoutTimeout(workoutRequestGeneration)
            let session = WCSession.default
            let queued = session.outstandingUserInfoTransfers.contains {
                $0.userInfo["kind"] as? String == receipt["kind"] as? String && WorkoutSync.ids($0.userInfo) == [id] &&
                    $0.userInfo["workout_id"] as? String == receipt["workout_id"] as? String
            }
            if !queued { session.transferUserInfo(receipt) }
            if session.isReachable {
                let generation = workoutRequestGeneration
                session.sendMessage(receipt, replyHandler: { [weak self] reply in
                    Task { @MainActor in
                        guard let self, self.workoutRequestGeneration == generation else { return }
                        if self.handleTimelineFailure(reply) { return }
                        guard reply["workout_history_ready"] as? Bool == true,
                              reply["workout_history_pending"] as? Int == 0,
                              (reply["workout_timeline_pending"] as? Int ?? 0) == 0 else { return }
                        let confirmed = await self.workoutStore?.confirmReceivedSync() == true
                        guard self.workoutRequestGeneration == generation else { return }
                        if confirmed {
                            self.workoutSyncState = .succeeded; self.workoutSyncMessage = self.workoutSyncState.title
                        } else {
                            self.workoutSyncState = .failed
                            self.workoutSyncMessage = self.workoutStore?.storageError ?? String(localized: "记录未能保存，请重试")
                        }
                    }
                }, errorHandler: nil)
            }
            return true
        } catch {
            workoutSyncState = .failed
            workoutSyncMessage = String(localized: "训练时间轴保存失败，请重试同步")
            return false
        }
    }
}
