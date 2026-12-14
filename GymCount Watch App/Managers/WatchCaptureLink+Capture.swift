#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import WatchConnectivity
import HealthKit
import WatchKit
import OSLog

@MainActor
extension WatchCaptureLink {
    func showCapturePage(exercise: String? = nil) {
        guard DataManager.shared.pendingWorkoutWeight == nil else { return }
        let store = CollectionStore.shared
        if let draft = store.draft { requestedExercise = draft.exercise }
        else if !store.recording, let exercise,
                (ExerciseType(rawValue: exercise) != nil || ["rest", "walking", "other"].contains(exercise)) {
            requestedExercise = exercise
        }
        showingCapture = true
    }

    func handle(_ message: [String: Any], reply: @escaping ([String: Any]) -> Void) async {
        if message["kind"] as? String == LiveWorkoutUpdate.startKind {
            let workouts = DataManager.shared
            guard let name = message["exercise"] as? String, let exercise = ExerciseType(rawValue: name),
                  ExerciseType.trainingOptions.contains(exercise) else {
                reply(["error": String(localized: "无效指令")]); return
            }
            guard !CollectionStore.shared.recording, CollectionStore.shared.draft == nil,
                  activeID == nil, !startingCapture, pendingStandaloneStart == nil, !requestingPhone else {
                reply(["error": String(localized: "请先结束或保存当前采集")]); return
            }
            let weight = message["weight"] as? Double
            if message["weight"] != nil {
                guard let weight, WorkoutWeight.range.contains(weight) else {
                    reply(["error": String(localized: "重量须在 0–500 公斤之间")]); return
                }
            }
            guard workouts.canStartWorkout(), !workouts.isSavingWorkout,
                  await workouts.startWholeWorkout(exerciseType: exercise, weight: weight) else {
                if workouts.pendingWorkoutWeight != nil {
                    showingCapture = false
                    reply(["error": String(localized: "请在手表上确认器械重量")]); return
                }
                reply(["error": workouts.wholeWorkoutError ?? String(localized: "请先结束手表上的当前训练")]); return
            }
            showingCapture = false
            publishLiveWorkout()
            reply(liveWorkoutUpdate.message)
            return
        }
        #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
        let received = Date().timeIntervalSince1970
        guard let command = message["command"] as? String else { reply(["error": String(localized: "无效指令")]); return }
        let store = CollectionStore.shared
        if command == "ping" {
            reply(["received": received, "sent": Date().timeIntervalSince1970]); return
        }
        if command == "prepare" {
            guard !store.recording, store.draft == nil else { reply(["error": String(localized: "请先保存手表上的当前采集")]); return }
            guard DataManager.shared.canStartWorkout() else { reply(["error": String(localized: "请先结束手表上的当前训练")]); return }
            showCapturePage(exercise: message["exercise"] as? String)
            if authorizing {
                reply(["authorizationPending": true]); return
            }
            refreshAuthorization()
            if attemptedInitialAuthorization && needsAuthorization {
                reply(["error": String(localized: "手表尚未授权，请在手表检查同步权限")]); return
            }
            if !["bench_press", "squat"].contains(message["exercise"] as? String ?? "") { WKInterfaceDevice.current().play(.click) }
            // A transport reply must never wait for a human to dismiss a permission sheet.
            guard !needsAuthorization else {
                reply(["authorizationPending": true])
                // The foreground capture view presents authorization after it is visible.
                return
            }
            self.message = String(localized: "正在准备采集…")
            reply(["ready": true])
            return
        }
        guard let text = message["id"] as? String, let id = UUID(uuidString: text) else { reply(["error": String(localized: "采集编号无效")]); return }
        if command == "start" {
            if activeID == id, store.recording { reply(["started": true]); return }
            guard activeID == nil, !startingCapture, workout == nil, !store.recording, store.draft == nil,
                  let exercise = message["exercise"] as? String,
                  (ExerciseType(rawValue: exercise) != nil || ["rest", "walking", "other"].contains(exercise)) else {
                reply(["error": String(localized: "手表未就绪或动作无效")]); return
            }
            showCapturePage(exercise: exercise)
            do {
                try await startProtectedCapture(exercise: exercise, notes: "iPhone 同步录像 \(id.uuidString)", id: id, remote: true)
                self.message = ""
                timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                    Task { @MainActor in self?.publishStatus() }
                }
                reply(["started": true, "watch_started_at": Date().timeIntervalSince1970])
            } catch {
                workout?.end(); workout = nil; activeID = nil; remoteSession = false
                WKInterfaceDevice.current().play(.failure)
                self.message = error.localizedDescription
                reply(["error": self.message])
            }
        } else if command == "stop" {
            guard activeID == id else {
                let url = completedFiles[id] ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VideoCaptures/\(id.uuidString).json")
                if FileManager.default.fileExists(atPath: url.path) {
                    let timingURL = url.deletingPathExtension().appendingPathExtension("timing.json")
                    let origin = (try? Data(contentsOf: timingURL)).flatMap { try? JSONDecoder().decode(Double.self, from: $0) } ?? 0
                    WCSession.default.transferFile(url, metadata: ["id": text, "sample_origin": origin]); reply(["stopped": true]); return
                }
                reply(["error": String(localized: "未找到本组采集")]); return
            }
            sampleOrigin = store.sampleOriginWallTime ?? sampleOrigin
            store.finish()
            reply(["stopped": true])
        } else { reply(["error": String(localized: "未知指令")]) }
        #else
        reply(["error": String(localized: "无效指令")])
        #endif
    }

    func startStandaloneCapture(exercise: String, notes: String) async {
        do {
            try await startProtectedCapture(exercise: exercise, notes: notes, id: UUID(), remote: false)
        } catch {
            guard !(error is CancellationError) else { return }
            message = error.localizedDescription
            WKInterfaceDevice.current().play(.failure)
        }
    }

    func cancelStandaloneStart() {
        guard pendingStandaloneStart != nil else { return }
        pendingStandaloneStart = nil
        let session = workout
        workout = nil
        session?.end()
    }

    private func startProtectedCapture(exercise: String, notes: String, id: UUID, remote: Bool) async throws {
        let store = CollectionStore.shared
        func failure(_ text: String) -> NSError {
            NSError(domain: "Capture", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
        }
        guard !startingCapture, workout == nil, !store.recording, store.draft == nil,
              DataManager.shared.canStartWorkout() else { throw failure(String(localized: "请先结束或保存当前采集")) }
        startingCapture = true
        let startToken = UUID()
        if !remote { pendingStandaloneStart = startToken }
        defer {
            startingCapture = false
            if pendingStandaloneStart == startToken { pendingStandaloneStart = nil }
        }
        guard await authorizeCapture() else { throw failure(String(localized: "请先允许体能训练权限")) }
        if !remote && pendingStandaloneStart != startToken { throw CancellationError() }
        guard !store.recording, store.draft == nil, DataManager.shared.canStartWorkout() else {
            throw failure(String(localized: "请先结束或保存当前采集"))
        }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let session = try HKWorkoutSession(healthStore: health, configuration: config)
        session.delegate = self
        workout = session
        do {
            session.startActivity(with: Date())
            // Background protection is active only once the session is running.
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while session.state != .running {
                if !remote && pendingStandaloneStart != startToken { throw CancellationError() }
                guard workout === session, ContinuousClock.now < deadline else {
                    throw failure(String(localized: "训练会话启动失败，请重试"))
                }
                try await Task.sleep(for: .milliseconds(50))
            }
            if !remote && pendingStandaloneStart != startToken { throw CancellationError() }
            activeID = remote ? id : nil
            remoteSession = remote
            sampleOrigin = nil
            captureLog.info("Capture workout running; remote=\(remote)")
            store.begin(exercise, pace: "normal", notes: notes, sessionID: id)
            guard store.recording else { throw failure(String(localized: "加速度计不可用")) }
        } catch {
            workout = nil
            session.end()
            activeID = nil
            remoteSession = false
            throw error
        }
    }

    func publishStatus() {
        guard let id = activeID else { return }
        sampleOrigin = CollectionStore.shared.sampleOriginWallTime ?? sampleOrigin
        let status: [String: Any] = ["id": id.uuidString, "count": CollectionStore.shared.detected,
                                   "recording": CollectionStore.shared.recording,
                                   "sample_origin": sampleOrigin ?? 0]
        guard lastPublishedStatus != status as NSDictionary else { return }
        lastPublishedStatus = status as NSDictionary
        try? WCSession.default.updateApplicationContext(status)
        if WCSession.default.isReachable { WCSession.default.sendMessage(status, replyHandler: nil, errorHandler: nil) }
    }

    func noteSampleOrigin(_ origin: Double?) { sampleOrigin = origin ?? sampleOrigin }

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

    func startFromWatch(exercise: String) async {
        if !["bench_press", "squat"].contains(exercise) { WKInterfaceDevice.current().play(.click) }
        guard await authorizeCapture() else { return }
        guard !requestingPhone, WCSession.default.activationState == .activated, WCSession.default.isReachable else {
            message = String(localized: "请先打开手机同步采集页"); WKInterfaceDevice.current().play(.failure); return
        }
        requestingPhone = true; message = String(localized: "正在连接手机相机…")
        let requestID = UUID()
        phoneRequestID = requestID
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard self.phoneRequestID == requestID, self.requestingPhone else { return }
            self.phoneRequestID = nil; self.requestingPhone = false
            self.message = String(localized: "手机响应超时，请打开同步采集页后重试")
            WKInterfaceDevice.current().play(.failure)
        }
        WCSession.default.sendMessage(["command": "startFromWatch", "exercise": exercise], replyHandler: { response in
            Task { @MainActor in
                guard self.phoneRequestID == requestID else { return }
                self.phoneRequestID = nil
                self.requestingPhone = false
                self.message = response["error"] as? String ?? String(localized: "正在准备采集…")
                if response["error"] != nil { WKInterfaceDevice.current().play(.failure) }
            }
        }, errorHandler: { _ in
            Task { @MainActor in
                guard self.phoneRequestID == requestID else { return }
                self.phoneRequestID = nil; self.requestingPhone = false
                self.message = String(localized: "手机未响应，请打开同步采集页")
                WKInterfaceDevice.current().play(.failure)
            }
        })
    }

    func captureFinished() {
        timer?.invalidate(); timer = nil
        let finishedWorkout = workout
        workout = nil
        finishedWorkout?.end()
        captureLog.info("Capture workout ended")
        guard let id = activeID else { return }
        defer { activeID = nil; remoteSession = false }
        let store = CollectionStore.shared
        guard let record = store.draft else {
            try? WCSession.default.updateApplicationContext(["id": id.uuidString, "recording": false, "error": store.message]); return
        }
        do {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VideoCaptures")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            let url = folder.appendingPathComponent(id.uuidString + ".json")
            try encoder.encode(record).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try JSONEncoder().encode(sampleOrigin ?? 0).write(to: url.deletingPathExtension().appendingPathExtension("timing.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            completedFiles[id] = url
            WCSession.default.transferFile(url, metadata: ["id": id.uuidString, "sample_origin": sampleOrigin ?? 0])
            try WCSession.default.updateApplicationContext(["id": id.uuidString, "recording": false, "count": store.detected, "sample_origin": sampleOrigin ?? 0])
            store.discard()
            message = String(localized: "请在手机核对并上传")
            showingPhoneReview = true
        } catch { store.message = String(localized: "同步文件保存失败，数据仍在本页") }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor in
            self.captureLog.info("Workout state changed: \(fromState.rawValue) -> \(toState.rawValue)")
            if self.workout === workoutSession, toState == .ended || toState == .paused {
                if CollectionStore.shared.recording {
                    CollectionStore.shared.finish(interruption: String(localized: "训练会话中断"))
                } else { self.workout = nil }
            }
        }
    }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            let failure = error as NSError
            self.captureLog.error("Workout failed: \(failure.domain, privacy: .public) / \(failure.code)")
            guard self.workout === workoutSession else { return }
            if CollectionStore.shared.recording {
                CollectionStore.shared.finish(interruption: String(localized: "训练会话中断"))
            } else { self.workout = nil }
        }
    }
}
#endif
