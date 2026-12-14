import SwiftUI
import CoreMotion
import WatchKit
import Darwin
import OSLog

#if DEBUG || GYMCOUNT_CAPTURE
@MainActor
final class CollectionStore: ObservableObject {
    static let shared = CollectionStore()
    @Published private(set) var recording = false
    @Published private(set) var detected = 0
    @Published var draft: CaptureRecord?
    @Published var message = ""
    @Published private(set) var pending = 0
    @Published private(set) var uploading = false
    private var capture: RawCapture?
    private let detector = MotionDetector()
    private var exercise = "squat"
    private var pace = "normal"
    private var captureNotes = ""
    private var benchNeedsReview = false
    private var start = Date()
    private var sessionID = UUID()
    var sampleOriginWallTime: Double? { capture?.originWallTime }
    private var timeout: Timer?
    private var continuityTimer: Timer?
    private var continuityWarningShown = false
    private let captureLog = Logger(subsystem: "com.flyingrtx.GymCount.watchkitapp", category: "CaptureContinuity")
    private let uploads: CaptureUploadQueue

    private func hardwareModel() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
    }

    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DevelopmentCaptures", isDirectory: true),
         send: @escaping (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }) {
        uploads = CaptureUploadQueue(folder: folder, send: send)
        pending = uploads.files().count
    }
    func begin(_ kind: String, pace: String, notes: String, sessionID: UUID = UUID()) {
        guard !recording && draft == nil else { return }
        guard WatchCaptureLink.shared.isCaptureWorkoutRunning else {
            message = String(localized: "训练会话未启动，请重试")
            return
        }
        if !["bench_press", "squat"].contains(kind) { WKInterfaceDevice.current().play(.click) }
        continuityWarningShown = false
        let raw = RawCapture(); capture = raw; exercise = kind; self.pace = pace; captureNotes = String(notes.prefix(1000)); start = Date(); detected = 0; message = ""
        self.sessionID = sessionID
        benchNeedsReview = false
        let countedExercise = ExerciseType(rawValue: kind)
        let hasWatchCounter = countedExercise?.usesManualCounting == false
        if let countedExercise { detector.configureForExercise(countedExercise) }
        detector.onRawAcceleration = { raw.append($0) }
        detector.onRawDeviceMotion = { raw.appendMotion($0) }
        detector.onRawBenchAnalysis = { raw.setBenchAnalysis($0) }
        detector.onRawRepDetected = { time in if hasWatchCounter && kind != "bench_press" { raw.markRep(at: time) } }
        detector.onRepDetected = { [weak self] _, isLive in
            guard let self, self.recording else { return }
            self.detected = hasWatchCounter ? self.detector.repCount : 0
            RepCompletionFeedback.play(isLive: isLive) { raw.markFeedback(at: $0) }
        }
        detector.onBenchAnalysis = { [weak self] analysis in
            if let count = analysis.count { self?.detected = count }
            self?.benchNeedsReview = analysis.count == nil
            if analysis.status == "insufficient_data" { self?.message = String(localized: "采样中断，请手动核对次数") }
        }
        detector.onCountingError = { [weak self] in self?.message = $0 }
        // Bench counting and capture share the very same fused motion stream.
        raw.start(includeDeviceMotion: !hasWatchCounter || countedExercise == .deadlift)
        detector.startDetection(countRepetitions: hasWatchCounter); recording = detector.isDetecting
        if !recording { raw.stop(); capture = nil; message = String(localized: "加速度计不可用"); WKInterfaceDevice.current().play(.failure); return }
        // Both entry points have already started an active HealthKit workout.
        continuityTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkContinuity() }
        }
        timeout = Timer.scheduledTimer(withTimeInterval: 180, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.finish() }
        }
    }
    private func checkContinuity() {
        guard recording, !continuityWarningShown, let state = capture?.continuity() else { return }
        let age = state.age ?? Date().timeIntervalSince(start)
        guard state.gap > 0.25 || age > 1 else { return }
        continuityWarningShown = true
        message = String(localized: "采样中断，请结束后重新采集")
        WKInterfaceDevice.current().play(.failure)
        captureLog.error("Capture continuity warning: gap=\(state.gap), age=\(age), delay=\(state.delay)")
    }
    func noteScenePhase(_ phase: ScenePhase) {
        guard recording else { return }
        captureLog.info("Capture scene phase: \(String(describing: phase), privacy: .public)")
        if phase == .active { checkContinuity() }
    }
    func finish(interruption: String? = nil) {
        guard recording else { return }
        if !["bench_press", "squat"].contains(exercise) { WKInterfaceDevice.current().play(.click) }
        WatchCaptureLink.shared.noteSampleOrigin(sampleOriginWallTime)
        defer { WatchCaptureLink.shared.captureFinished() }
        detector.stopDetection(); capture?.stop(); timeout?.invalidate(); timeout = nil
        continuityTimer?.invalidate(); continuityTimer = nil; recording = false
        guard let raw = capture else { return }
        let result = raw.snapshot()
        let continuity = raw.continuity()
        captureLog.info("Capture finished: gap=\(continuity.gap), delay=\(continuity.delay)")
        let incomplete = continuity.gap > 0.25 || (continuity.age ?? 0) > 1 || interruption != nil
        if incomplete {
            let diagnostic = "采集诊断：\(interruption ?? "采样中断")，最大缺口 \(String(format: "%.3f", continuity.gap)) 秒，最大回调延迟 \(String(format: "%.3f", continuity.delay)) 秒"
            captureNotes = String(captureNotes.prefix(800)) + "\n" + diagnostic
            message = String(localized: "采样中断，数据已保留")
        }
        let points = result.points, events = result.events
        if exercise == "bench_press", benchNeedsReview {
            captureNotes = String(captureNotes.prefix(850)) + "\n卧推自动计数证据不足，请结合视频核对；手表次数仅作采集对照。"
        }
        guard points.count >= 2, !result.invalid, events.count <= 500 else {
            message = String(localized: "记录不完整或超出采集上限，请重新采集"); WKInterfaceDevice.current().play(.failure); return
        }
        let saved = UserDefaults.standard.string(forKey: "captureParticipantID").flatMap(UUID.init(uuidString:)) ?? UUID()
        UserDefaults.standard.set(saved.uuidString, forKey: "captureParticipantID")
        let info = Bundle.main.infoDictionary ?? [:]
        draft = CaptureRecord(session_id: sessionID, started_at: start, exercise: exercise, actual_count: 0,
            detected_count: events.count, duration_seconds: [raw.elapsedDuration ?? 0, points.last!.t, result.gyro.last?.t ?? 0, result.motion.last?.t ?? 0, result.magnetic.last?.t ?? 0].max()!, wrist: WKInterfaceDevice.current().wristLocation == .left ? "left" : "right",
            watch_crown: WKInterfaceDevice.current().crownOrientation == .left ? "left" : "right", pace: pace,
            watch_model: hardwareModel(), os_version: WKInterfaceDevice.current().systemVersion,
            app_version: "\(info["CFBundleShortVersionString"] ?? "unknown") (\(info["CFBundleVersion"] ?? "unknown"))",
            algorithm_version: ExerciseType(rawValue: exercise)?.countingAlgorithmVersion ?? "capture-only-20261009",
            participant_id: saved, notes: captureNotes, samples: points, gyroscope_samples: result.gyro,
            motion_samples: result.motion, magnetometer_samples: result.magnetic, sensor_availability: raw.availability, detected_events: events,
            feedback_events: ExerciseType(rawValue: exercise)?.uploadFeedbackVersion != nil ? raw.recordedFeedback : nil,
            feedback_algorithm_version: ExerciseType(rawValue: exercise)?.uploadFeedbackVersion, reference_events_truncated: result.eventsTruncated)
        detected = events.count; capture = nil
    }
    func persist(_ actual: Int) async {
        guard var record = draft, !uploading else { return }
        message = ""
        record.actual_count = ["rest", "walking", "other"].contains(record.exercise) ? 0 : actual
        do {
            guard try uploads.save(record) else { message = String(localized: "记录过大，请缩短单组采集"); return }
            draft = nil; pending = uploads.files().count
            await retry()
            // Failed uploads remain editable; success removes the queued file.
            if FileManager.default.fileExists(atPath: uploads.file(for: record.session_id).path) {
                draft = record
            }
        } catch { message = String(localized: "无法保存到手表，请保留本页并重试"); WKInterfaceDevice.current().play(.failure) }
    }
    func retry() async {
        guard !uploading else { return }
        let queued = uploads.files()
        guard !queued.isEmpty else { message = String(localized: "没有待上传记录"); return }
        message = String(localized: "正在上传…")
        WKInterfaceDevice.current().play(.click)
        uploading = true; defer { uploading = false; pending = uploads.files().count }
        do {
            for file in queued {
                let status = try await uploads.upload(file)
                guard status == 201 else {
                    WKInterfaceDevice.current().play(.failure)
                    message = status == 409 ? String(localized: "记录已上传，请在网站修改次数") : status == 429 ? String(localized: "请稍后重试，数据已保留") : String(localized: "上传失败（\(status)），数据已保留")
                    return
                }
            }
            message = String(localized: "上传完成")
            WKInterfaceDevice.current().play(.success)
        } catch { message = String(localized: "上传失败，数据已保留，请重试"); WKInterfaceDevice.current().play(.failure) }
    }
    func discard() {
        if let record = draft {
            let file = uploads.file(for: record.session_id)
            if FileManager.default.fileExists(atPath: file.path) {
                do { try FileManager.default.removeItem(at: file) }
                catch { message = String(localized: "无法丢弃本地记录，请重试"); return }
            }
        }
        draft = nil; pending = uploads.files().count; message = ""
    }
}
#endif
