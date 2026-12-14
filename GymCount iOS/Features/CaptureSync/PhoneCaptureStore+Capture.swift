import Foundation
@preconcurrency import AVFoundation
import WatchConnectivity
import UIKit
import HealthKit
import OSLog
import Network

@MainActor
extension PhoneCaptureStore {
    func enterCaptureScreen() async {
        let token = UUID(); captureScreenToken = token
        while configuring {
            guard captureScreenToken == token else { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        guard captureScreenToken == token else { return }
        await configureCamera(token: token)
    }

    func leaveCaptureScreen() {
        captureScreenToken = nil
        detachCamera()
        commandGeneration = UUID()
        if active == nil { finishConnectingCamera(); watchdog?.invalidate(); watchdog = nil }
        if movie.isRecording { movie.stopRecording() }
        recorder.stop()
        Task {
            await stop(reason: String(localized: "已离开采集工具，本组采集结束"))
        }
    }

    private func configureCamera(token: UUID) async {
        guard !cameraReady, !configuring else { return }
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--capture-start-timeout-test") {
            attachCamera()
            return
        }
        #endif
        configuring = true; defer { configuring = false }
        let permitted = await AVCaptureDevice.requestAccess(for: .video)
        guard captureScreenToken == token else { return }
        guard permitted else { showCaptureMessage(String(localized: "请在系统设置中允许相机权限")); return }
        do {
            try await recorder.start()
            guard captureScreenToken == token else {
                recorder.stop()
                return
            }
            attachCamera()
        } catch { showCaptureMessage(error.localizedDescription) }
    }

    func start(exercise: String) async {
        guard !busy, !recording, cameraReady, captureScreenToken != nil else { return }
        beginConnectingCamera(); showCaptureMessage(String(localized: "正在连接手表…"))
        let generation = UUID(); commandGeneration = generation
        watchdog?.invalidate()
        do {
            try await authorizeCaptureOnPhone()
        } catch {
            guard generation == commandGeneration else { return }
            finishConnectingCamera(); showCaptureMessage(error.localizedDescription)
            return
        }
        guard generation == commandGeneration, captureScreenToken != nil else { return }
        watchdog = Timer.scheduledTimer(withTimeInterval: startTimeout, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.commandGeneration == generation, self.starting else { return }
                await self.cancelStart(reason: String(localized: "连接超时，请打开手表采集页后重试"))
            }
        }
        do {
            try await wakeWatchIfNeeded(generation: generation)
            guard generation == commandGeneration, captureScreenToken != nil else { return }
            var ready = try await commands.request(["command": "prepare", "exercise": exercise])
            if ready["authorizationPending"] as? Bool == true {
                // Human authorization has its own bounded wait, outside the connection deadline.
                watchdog?.invalidate(); watchdog = nil
                showCaptureMessage(String(localized: "请在手机或手表上授权"))
                for _ in 0..<60 {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    guard generation == commandGeneration, captureScreenToken != nil else { return }
                    ready = try await commands.request(["command": "prepare", "exercise": exercise])
                    if ready["ready"] as? Bool == true { break }
                }
                guard generation == commandGeneration, captureScreenToken != nil else { return }
                guard ready["ready"] as? Bool == true else { throw CaptureError.text(String(localized: "授权未完成，请确认系统授权后重试")) }
                watchdog = Timer.scheduledTimer(withTimeInterval: startTimeout, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.commandGeneration == generation, self.starting else { return }
                        await self.cancelStart(reason: String(localized: "连接超时，请重试"))
                    }
                }
            }
            guard generation == commandGeneration, captureScreenToken != nil else { return }
            guard ready["ready"] as? Bool == true else { throw CaptureError.text(String(localized: "手表未就绪，请打开手表采集页后重试")) }
            var best: (offset: Double, rtt: Double)?
            showCaptureMessage(String(localized: "正在准备采集…"))
            for _ in 0..<5 {
                let sent = Date().timeIntervalSince1970
                let response = try await commands.request(["command": "ping"])
                guard generation == commandGeneration, captureScreenToken != nil else { return }
                let received = Date().timeIntervalSince1970
                guard let watchReceived = response["received"] as? Double, let watchSent = response["sent"] as? Double else { throw CaptureError.text(String(localized: "手表校时失败")) }
                let reading = CaptureClockReading(phoneSent: sent, watchReceived: watchReceived, watchSent: watchSent, phoneReceived: received)
                let rtt = reading.roundTrip
                let offset = reading.offset
                if best == nil || rtt < best!.rtt { best = (offset, rtt) }
            }
            guard generation == commandGeneration, captureScreenToken != nil else { return }
            guard let best, best.rtt < 1 else { throw CaptureError.text(String(localized: "手表连接延迟过高，请靠近手机后重试")) }
            let id = UUID()
            active = VideoCaptureManifest(id: id, exercise: exercise, createdAt: Date(), watchClockOffset: best.offset, clockRoundTrip: best.rtt)
            updateCaptureCount(0); save(active!)
            UIApplication.shared.isIdleTimerDisabled = true
            showCaptureMessage(String(localized: "正在准备采集…"))
            // Capture keeps its starting orientation; the preview can continue adapting.
            if let angle = captureRotation?.videoRotationAngleForHorizonLevelCapture,
               let connection = movie.connection(with: .video), connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
            movie.startRecording(to: videoURL(id), recordingDelegate: self)
        } catch {
            if generation == commandGeneration {
                watchdog?.invalidate(); watchdog = nil
                finishConnectingCamera(); showCaptureMessage(error.localizedDescription); UIApplication.shared.isIdleTimerDisabled = false
                commands.watchFeedback("failure", message: message)
            }
        }
    }

    private var startTimeout: TimeInterval {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--capture-start-timeout-test") { return 5 }
        #endif
        return 25
    }

    func cancelStart(reason: String = String(localized: "已取消，可重新开始")) async {
        guard starting, !recording else { return }
        if active != nil { await stop(reason: reason); return }
        commandGeneration = UUID()
        watchdog?.invalidate(); watchdog = nil
        finishConnectingCamera(); showCaptureMessage(reason)
        UIApplication.shared.isIdleTimerDisabled = false
        commands.watchFeedback("failure", message: reason)
    }

    func stop(reason: String? = nil) async {
        guard let current = active, recording || busy else {
            if starting { await cancelStart(reason: reason ?? String(localized: "已取消，可重新开始")) }
            return
        }
        beginStopping(); watchdog?.invalidate(); watchdog = nil
        // Keep recording through the Watch stop acknowledgement so its final samples are on video.
        do { _ = try await commands.request(["command": "stop", "id": current.id.uuidString]) }
        catch { active?.error = String(localized: "手表结束未确认；可在记录页重试接收数据") }
        if let reason { active?.error = reason }
        if let active { save(active) }
        if movie.isRecording { movie.stopRecording() }
        else { finishWithoutVideo(); UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func authorizeCaptureOnPhone() async throws {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--capture-start-timeout-test") { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { throw CaptureError.text(String(localized: "这台手机无法使用健康权限")) }
        let workout = HKObjectType.workoutType()
        if health.authorizationStatus(for: workout) == .sharingAuthorized { return }
        showCaptureMessage(String(localized: "请确认体能训练授权…"))
        try await health.requestAuthorization(toShare: [workout], read: [])
        guard health.authorizationStatus(for: workout) == .sharingAuthorized else {
            throw CaptureError.text(String(localized: "体能训练未获授权；若此前拒绝，请在健康中开启体能训练写入"))
        }
    }

    private func wakeWatchIfNeeded(generation: UUID) async throws {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--capture-start-timeout-test") { return }
        #endif
        if WCSession.default.activationState == .activated, WCSession.default.isReachable { return }
        showCaptureMessage(String(localized: "正在打开手表采集页…"))
        try await commands.openWatchApp(location: .indoor)
        for _ in 0..<50 {
            guard generation == commandGeneration, captureScreenToken != nil else { throw CancellationError() }
            if WCSession.default.activationState == .activated, WCSession.default.isReachable { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw CaptureError.text(String(localized: "手表已收到打开请求，但连接尚未就绪，请重试"))
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        let estimatedStart = Date().timeIntervalSince1970 - max(0, CMTimeGetSeconds(output.recordedDuration))
        Task { @MainActor in
            guard var item = self.active, fileURL == self.videoURL(item.id) else { return }
            guard self.captureScreenToken != nil, self.cameraReady else { await self.stop(); return }
            let generation = self.commandGeneration
            item.videoStartedAt = estimatedStart; self.active = item; self.save(item)
            do {
                self.showCaptureMessage(String(localized: "正在准备采集…"))
                _ = try await self.commands.request(["command": "start", "id": item.id.uuidString, "exercise": item.exercise])
                guard self.active?.id == item.id, self.commandGeneration == generation, self.movie.isRecording else {
                    _ = try? await self.commands.request(["command": "stop", "id": item.id.uuidString]); return
                }
                self.beginRecording(); self.watchdog?.invalidate()
                self.showCaptureMessage(String(localized: "采集中"))
                self.watchdog = Timer.scheduledTimer(withTimeInterval: 180, repeats: false) { [weak self] _ in
                    Task { @MainActor in await self?.stop() }
                }
            } catch { await self.stop(reason: error.localizedDescription) }
        }
    }
    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let successful = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true)
        Task { @MainActor in
            let duration = (try? await AVURLAsset(url: outputFileURL).load(.duration)).map(CMTimeGetSeconds)
            guard var item = self.active, outputFileURL == self.videoURL(item.id) else { return }
            item.videoDuration = duration.flatMap { $0.isFinite ? $0 : nil }
            item.videoComplete = successful
            if !successful { item.error = String(localized: "录像未完整保存，请检查空间或相机中断") }
            self.active = item; self.save(item)
            self.beginSavingVideo(); self.watchdog?.invalidate()
            UIApplication.shared.isIdleTimerDisabled = false
            // Camera/system termination must also stop Watch sampling.
            _ = try? await self.commands.request(["command": "stop", "id": item.id.uuidString])
            let saved = self.history.first(where: { $0.id == item.id }) ?? item
            self.showCaptureMessage(saved.error ?? (saved.sensorComplete ? String(localized: "录像与采样已保存，请核对实际次数后上传") : String(localized: "录像已保存，等待采样")))
            self.finishSavingVideo()
            if self.captureScreenToken != nil { self.completedCaptureID = item.id }
        }
    }

}
