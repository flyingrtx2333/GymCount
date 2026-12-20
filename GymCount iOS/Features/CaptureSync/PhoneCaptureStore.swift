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
    @Published private(set) var busy = false
    @Published private(set) var uploading = false
    @Published private(set) var uploadStatus: CaptureUploadStatus?
    @Published var completedCaptureID: UUID?
    @Published private(set) var recording = false
    @Published private(set) var starting = false
    @Published private(set) var count = 0
    @Published private(set) var message = ""
    @Published private(set) var history: [VideoCaptureManifest] = []
    @Published private(set) var cameraReady = false
    @Published private(set) var cameraDevice: AVCaptureDevice?
    @Published private(set) var benchReviews: [UUID: BenchAnalysis] = [:]
    @Published private(set) var sampleReceiveStates: [UUID: CaptureSampleReceiveState] = [:]
    @Published private(set) var actualCountErrors: [UUID: String] = [:]
    @Published private(set) var workoutSyncMessage = ""
    @Published private(set) var workoutSyncState = WorkoutSyncState.idle {
        didSet {
            if workoutSyncState != .receiving && workoutSyncState != .connecting { workoutActivity.cancelTimeout() }
        }
    }
    @Published private(set) var watchSetupState = WatchSetupState.checking
    @Published private(set) var unavailableTimelineIDs: Set<UUID> = []
    let workoutStore: PhoneWorkoutStore?
    nonisolated let workoutInbox: URL
    nonisolated let workoutReceiverID: String
    #if GYMCOUNT_SYNC
    let liveTraining: PhoneLiveTraining
    var motionPreviewRequested = false
    var liveLink: LiveWorkoutLink?
    var monitoredWorkoutID: UUID?
    var liveMonitor: Task<Void, Never>?
    var mirroredWorkout: HKWorkoutSession?
    var mirroredWorkoutID: UUID?
    #endif
    var watchAppPresence: WatchAppPresence
    let connectivityEnabled: Bool
    let workoutActivity = WorkoutSyncActivity()
    var workoutRequestGeneration = UUID()
    let recorder = CaptureCamera()
    var camera: AVCaptureSession { recorder.session }
    var movie: AVCaptureMovieFileOutput { recorder.output }
    let health = HKHealthStore()
    lazy var commands = WatchCommandClient(health: health)
    var captureRotation: AVCaptureDevice.RotationCoordinator?
    var active: VideoCaptureManifest?
    var watchdog: Timer?
    var configuring = false
    var commandGeneration = UUID()
    var captureScreenToken: UUID?
    var lastCaptureStatus: [UUID: NSDictionary] = [:]
    let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("VideoCaptures", isDirectory: true)
    private static let uploadLogger = Logger(subsystem: "com.flyingrtx.GymCount", category: "CaptureUpload")
    private lazy var uploadNetworkMonitor: NWPathMonitor = {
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

    func publishSyncStatus(_ state: WorkoutSyncState) {
        updateSync(state, message: state.title)
    }

    func publishSyncProgress(_ progress: String) {
        if workoutSyncMessage != progress { workoutSyncMessage = progress }
    }

    func markTimelineUnavailable(_ id: UUID) { unavailableTimelineIDs.insert(id) }
    func clearTimelineFailure(_ id: UUID) { unavailableTimelineIDs.remove(id) }

    func updateSync(_ state: WorkoutSyncState, message text: String? = nil) {
        workoutSyncState = state
        if let text { workoutSyncMessage = text }
    }

    func updateWatchSetup(_ state: WatchSetupState) { watchSetupState = state }
    func updateCaptureCount(_ value: Int) { count = value }
    func showCaptureMessage(_ text: String) { message = text }
    func updateSampleReceipt(_ id: UUID, _ state: CaptureSampleReceiveState) { sampleReceiveStates[id] = state }

    func beginConnectingCamera() { busy = true; starting = true }
    func finishConnectingCamera() { busy = false; starting = false }
    func beginRecording() { finishConnectingCamera(); recording = true }
    func beginStopping() { starting = false; commandGeneration = UUID(); busy = true }
    func finishWithoutVideo() { active = nil; busy = false; recording = false }
    func beginSavingVideo() { recording = false; busy = true }
    func finishSavingVideo() { active = nil; busy = false }

    func detachCamera() {
        cameraReady = false
        cameraDevice = nil
        captureRotation = nil
    }

    func attachCamera() {
        cameraDevice = (camera.inputs.first as? AVCaptureDeviceInput)?.device
        captureRotation = cameraDevice.map { AVCaptureDevice.RotationCoordinator(device: $0, previewLayer: nil) }
        cameraReady = true
    }
}

extension PhoneCaptureStore {
    func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func videoURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("video.mov") }
    func sensorURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("motion.json") }
    func canDeleteCapture(_ id: UUID) -> Bool { !uploading && active?.id != id && sampleReceiveStates[id]?.isReceiving != true }
    func deleteCapture(_ id: UUID) throws {
        guard history.contains(where: { $0.id == id }) else { return }
        guard canDeleteCapture(id) else {
            throw CaptureError.text(String(localized: "请在采集或上传结束后再删除"))
        }
        do { try FileManager.default.removeItem(at: folder(id)) }
        catch {
            reload()
            throw CaptureError.text(String(localized: "删除采集记录失败，请稍后重试"))
        }
        lastCaptureStatus.removeValue(forKey: id)
        benchReviews.removeValue(forKey: id)
        sampleReceiveStates.removeValue(forKey: id)
        actualCountErrors.removeValue(forKey: id)
        reload()
    }
    func reviewBench(_ id: UUID) async {
        guard history.first(where: { $0.id == id })?.exercise == "bench_press" else { return }
        let url = sensorURL(id)
        let result = await Task.detached(priority: .utility) { () -> BenchAnalysis? in
            struct Input: Decodable {
                struct Point: Decodable { let t: Double }
                let motion_samples: [BenchMotionSample]
                let samples: [Point]
                let duration_seconds: Double
            }
            guard let data = try? Data(contentsOf: url),
                  let input = try? JSONDecoder().decode(Input.self, from: data) else { return nil }
            guard let first = input.motion_samples.first, let last = input.motion_samples.last,
                  let origin = input.samples.first?.t,
                  first.t - origin <= 0.25, origin + input.duration_seconds - last.t <= 0.25 else {
                var result = BenchAnalysis(); result.status = "insufficient_data"; return result
            }
            return BenchPressAnalysis.analyze(input.motion_samples)
        }.value
        // A separate local review never rewrites the original Watch result,
        // video labels, uploaded payload/hash, or historical actual_count.
        guard history.contains(where: { $0.id == id }) else { return }
        benchReviews[id] = result
    }
    @discardableResult
    func save(_ manifest: VideoCaptureManifest) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder(manifest.id), withIntermediateDirectories: true)
            try JSONEncoder().encode(manifest).write(to: folder(manifest.id).appendingPathComponent("manifest.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            if let index = history.firstIndex(where: { $0.id == manifest.id }) { history[index] = manifest }
            else { history.append(manifest); history.sort { $0.createdAt > $1.createdAt } }
            return true
        } catch { message = String(localized: "记录保存失败，请保留应用并检查存储空间"); return false }
    }
    func reload() {
        let directories = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        history = directories.compactMap { url in
            guard let data = try? Data(contentsOf: url.appendingPathComponent("manifest.json")) else { return nil }
            return try? JSONDecoder().decode(VideoCaptureManifest.self, from: data)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    func receiveAgain(_ id: UUID) async {
        guard history.contains(where: { $0.id == id && !$0.sensorComplete }),
              !uploading, sampleReceiveStates[id]?.isReceiving != true else { return }
        let attempt = CaptureSampleReceiveState.receiving(UUID())
        sampleReceiveStates[id] = attempt
        do {
            _ = try await commands.request(["command": "stop", "id": id.uuidString])
            guard sampleReceiveStates[id] == attempt else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard let self, self.sampleReceiveStates[id] == attempt else { return }
                self.sampleReceiveStates[id] = .failed(String(localized: "采样接收超时，请保持手机与手表连接后重试"))
            }
        } catch {
            guard sampleReceiveStates[id] == attempt else { return }
            sampleReceiveStates[id] = .failed(error.localizedDescription)
        }
    }
    func markReference(_ id: UUID, at seconds: Double) -> Bool {
        guard !uploading, var item = history.first(where: { $0.id == id }), seconds.isFinite, seconds >= 0,
              !["rest", "walking", "other"].contains(item.exercise),
              item.referenceEvents.count < 500,
              item.videoDuration.map({ seconds <= $0 }) ?? false,
              item.referenceEvents.last.map({ seconds > $0 + 0.2 }) ?? true else { return false }
        item.referenceEvents.append(seconds); item.actualCount = item.referenceEvents.count
        guard save(item) else {
            actualCountErrors[id] = message
            return false
        }
        return setActual(item.referenceEvents.count, for: id)
    }
    func undoReference(_ id: UUID) {
        guard var item = history.first(where: { $0.id == id }), !item.referenceEvents.isEmpty else { return }
        item.referenceEvents.removeLast(); item.actualCount = item.referenceEvents.count; save(item)
        setActual(item.referenceEvents.count, for: id)
    }
    func adjustAlignment(_ id: UUID, by seconds: Double) {
        guard var item = history.first(where: { $0.id == id }) else { return }
        item.alignmentCorrection += seconds; save(item)
    }
    @discardableResult
    func setActual(_ value: Int, for id: UUID) -> Bool {
        let failure = String(localized: "记录保存失败，请保留应用并检查存储空间")
        guard var item = history.first(where: { $0.id == id }) else {
            actualCountErrors[id] = failure
            return false
        }
        let value = ["rest", "walking", "other"].contains(item.exercise) ? 0 : min(500, max(0, value))
        item.actualCount = value
        do {
            // Preserve protocol v2; apply the label only to the local sensor copy.
            let sensor = sensorURL(id)
            if item.sensorComplete || FileManager.default.fileExists(atPath: sensor.path) {
                let data = try Data(contentsOf: sensor)
                guard var json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw CaptureError.text(failure)
                }
                json["actual_count"] = value
                try JSONSerialization.data(withJSONObject: json).write(to: sensor, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            guard save(item) else {
                actualCountErrors[id] = message
                return false
            }
            actualCountErrors.removeValue(forKey: id)
            return true
        } catch {
            message = failure
            actualCountErrors[id] = failure
            return false
        }
    }
    func prepareUploadNetworkCheck() {
        _ = uploadNetworkMonitor
    }

    func presentUploadNetworkPermissionIfNeeded(_ id: UUID) -> Bool {
        let path = uploadNetworkMonitor.currentPath
        guard path.status == .unsatisfied,
              path.unsatisfiedReason == .wifiDenied || path.unsatisfiedReason == .cellularDenied else { return false }
        uploadStatus = CaptureUploadStatus(id: id, stage: .networkPermission)
        return true
    }

    func upload(_ id: UUID) async {
        guard !uploading, !presentUploadNetworkPermissionIfNeeded(id) else { return }
        let status = CaptureUploadStatus(id: id, stage: .samples)
        uploadStatus = status
        let attemptID = status.attemptID
        guard var item = history.first(where: { $0.id == id }), item.sensorComplete, item.actualCount != nil else {
            message = String(localized: "请先收到采样并填写实际次数")
            uploadStatus?.stage = .failed; uploadStatus?.detail = message
            return
        }
        uploading = true
        UIApplication.shared.isIdleTimerDisabled = true
        defer { uploading = false; UIApplication.shared.isIdleTimerDisabled = recording }
        message = String(localized: "正在上传采样…")
        commands.watchFeedback("upload", message: message)
        do {
            let (reply, uploadedCount, checkExistingVideo) = try await CaptureCloudUpload.submitSamples(
                id: id, localSensor: sensorURL(id), confirmedSensor: folder(id).appendingPathComponent("uploaded-motion.json"),
                hasCloudRecord: item.cloudRecordID != nil)
            item.cloudRecordID = reply.id; save(item)
            guard item.videoComplete else { throw CaptureError.text(String(localized: "采样已上传，录像尚未保存完整")) }
            message = String(localized: "正在上传录像…")
            try await CaptureCloudUpload.uploadVideo(file: videoURL(id), manifest: item, sensor: reply, checkExisting: checkExistingVideo,
                onStage: { [weak self] stage in
                    guard let self, self.uploading, var status = self.uploadStatus,
                          status.attemptID == attemptID else { return }
                    status.stage = stage; status.progress = stage == .video ? 0 : nil
                    self.uploadStatus = status
                }, onProgress: { [weak self] fraction in
                    guard let self, self.uploading, var status = self.uploadStatus,
                          status.attemptID == attemptID, status.stage == .video else { return }
                    status.progress = max(status.progress ?? 0, fraction)
                    self.uploadStatus = status
                })
            item.cloudVideoUploadedAt = Date(); save(item)
            message = uploadedCount == item.actualCount ? String(localized: "上传成功") : String(localized: "已上传；请在网站将次数改为 \(item.actualCount ?? 0)")
            uploadStatus?.stage = .succeeded; uploadStatus?.progress = 1
            uploadStatus?.detail = uploadedCount == item.actualCount ? "" : message
            commands.watchFeedback("success", message: String(localized: "上传完成"))
        } catch {
            let stage = uploadStatus?.stage ?? .samples
            let nsError = error as NSError
            let httpStatus = (error as? CaptureCloudUpload.UploadError)?.statusCode ?? 0
            Self.uploadLogger.error("Capture upload stage \(String(describing: stage), privacy: .public) failed. Domain \(nsError.domain, privacy: .public), code \(nsError.code), HTTP \(httpStatus)")
            let offline = (error as? URLError)?.code == .notConnectedToInternet
            if offline, presentUploadNetworkPermissionIfNeeded(id) {
                message = CaptureUploadStatus.Stage.networkPermission.title
                commands.watchFeedback("failure", message: message)
                return
            }
            let detail = offline ? String(localized: "无法联网。请检查网络与此 App 的无线数据权限。") : error.localizedDescription
            message = String(localized: "\(stage.failureContext)：\(detail)")
            uploadStatus?.stage = .failed; uploadStatus?.progress = nil; uploadStatus?.detail = message
            uploadStatus?.offersNetworkSettings = offline
            commands.watchFeedback("failure", message: message)
        }
    }

    func dismissUploadStatus(_ id: UUID) {
        guard !uploading, uploadStatus?.id == id else { return }
        uploadStatus = nil
    }
}
