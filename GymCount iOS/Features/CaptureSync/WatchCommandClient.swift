import Foundation
import HealthKit
import WatchConnectivity

@MainActor
struct WatchCommandClient {
    let health: HKHealthStore

    func watchFeedback(_ event: String, message: String? = nil) {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        var payload = ["command": "feedback", "event": event]
        if let message { payload["message"] = message }
        WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: nil)
    }

    func openWatchApp(location: HKWorkoutSessionLocationType) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = location
        let _: [String: Any] = try await ReplyGate.wait(cancellable: true) { gate in
            health.startWatchApp(with: configuration) { success, _ in
                if success { gate.finish(.success([:])) }
                else { gate.finish(.failure(CaptureError.text(String(localized: "未能打开手表应用，请确认已安装并完成体能训练授权")))) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                gate.finish(.failure(CaptureError.text(String(localized: "打开手表超时，请抬腕查看后重试"))))
            }
        }
    }

    func request(_ payload: [String: Any]) async throws -> [String: Any] {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--capture-start-timeout-test") {
            // Reproduce a readiness reply arriving after the whole-start deadline.
            try await Task.sleep(nanoseconds: 8_000_000_000)
            return ["ready": true]
        }
        #endif
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { throw CaptureError.text(String(localized: "请打开配套手表应用，并让手机与手表保持连接")) }
        let checkingStatus = payload["kind"] as? String == LiveWorkoutUpdate.requestKind
        return try await ReplyGate.wait(cancellable: checkingStatus) { gate in
            WCSession.default.sendMessage(payload, replyHandler: { response in
                if let error = response["error"] as? String { gate.finish(.failure(CaptureError.text(error))) }
                else { gate.finish(.success(response)) }
            }, errorHandler: { gate.finish(.failure($0)) })
            DispatchQueue.global().asyncAfter(deadline: .now() + 15) { gate.finish(.failure(CaptureError.text(String(localized: "手表响应超时")))) }
        }
    }
}

enum CaptureError: LocalizedError {
    case text(String)
    var errorDescription: String? { if case let .text(text) = self { return text }; return nil }
}
final class ReplyGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<[String: Any], Error>?
    @MainActor
    static func wait(cancellable: Bool, send: (ReplyGate) -> Void) async throws -> [String: Any] {
        let gate = ReplyGate()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.install(continuation)
                if cancellable && Task.isCancelled { gate.finish(.failure(CancellationError())) }
                else { send(gate) }
            }
        } onCancel: {
            if cancellable { gate.finish(.failure(CancellationError())) }
        }
    }

    private func install(_ value: CheckedContinuation<[String: Any], Error>) {
        lock.lock()
        continuation = value
        lock.unlock()
    }
    func finish(_ result: Result<[String: Any], Error>) {
        lock.lock(); let pending = continuation; continuation = nil; lock.unlock()
        pending?.resume(with: result)
    }
}
