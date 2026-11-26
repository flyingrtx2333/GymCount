import Foundation
import CryptoKit

struct CaptureClockReading {
    let phoneSent: Double
    let watchReceived: Double
    let watchSent: Double
    let phoneReceived: Double
    var roundTrip: Double { max(0, phoneReceived - phoneSent - (watchSent - watchReceived)) }
    var offset: Double { ((watchReceived - phoneSent) + (watchSent - phoneReceived)) / 2 }
}

struct VideoCaptureManifest: Codable, Identifiable {
    let id: UUID
    let exercise: String
    let createdAt: Date
    var videoStartedAt: Double?
    var videoDuration: Double?
    var watchClockOffset: Double = 0 // watch wall clock minus phone wall clock
    var clockRoundTrip: Double = 0
    var sampleOriginOnPhone: Double?
    var detectedCount: Int = 0
    var actualCount: Int?
    var videoComplete = false
    var sensorComplete = false
    var error: String?
    // Movie start is estimated from the recording callback minus recordedDuration.
    // RTT bounds network uncertainty only; it does not guarantee frame-accurate alignment.
    var videoAnchorMethod: String = "recording_callback_minus_recorded_duration"
    var referenceEvents: [Double] = []
    var alignmentCorrection: Double = 0
    var cloudRecordID: Int?
    var cloudVideoUploadedAt: Date?
    var cloudUploadComplete: Bool { cloudRecordID != nil && cloudVideoUploadedAt != nil }
    var exerciseTitle: String {
        switch exercise {
        case "squat": String(localized: "杠铃深蹲")
        case "bench_press": String(localized: "卧推")
        case "deadlift": String(localized: "硬拉")
        case "bicep_curl": String(localized: "弯举")
        case "rest": String(localized: "静止")
        case "walking": String(localized: "走动")
        case "other": String(localized: "非训练动作")
        default: ExerciseType(rawValue: exercise)?.recordName ?? exercise
        }
    }
    var uploadStatusTitle: String {
        cloudUploadComplete ? String(localized: "已上传") : cloudRecordID != nil ? String(localized: "仅采样已上传") : String(localized: "未上传")
    }
    var sensorOffsetInVideo: Double? {
        guard let origin = sampleOriginOnPhone, let video = videoStartedAt else { return nil }
        return origin - video + alignmentCorrection
    }
}

struct CaptureUploadStatus: Identifiable {
    enum Stage: Sendable {
        case networkPermission, samples, preparingVideo, video, confirming, succeeded, failed
        var title: String {
            switch self {
            case .networkPermission: String(localized: "需要无线数据权限")
            case .samples: String(localized: "正在上传采样…")
            case .preparingVideo: String(localized: "正在准备录像…")
            case .video: String(localized: "正在上传录像…")
            case .confirming: String(localized: "正在确认云端保存…")
            case .succeeded: String(localized: "上传完成")
            case .failed: String(localized: "上传失败")
            }
        }
        var failureContext: String {
            switch self {
            case .samples: String(localized: "提交采样")
            case .preparingVideo: String(localized: "准备录像")
            case .video: String(localized: "传输录像")
            case .confirming: String(localized: "确认云端保存")
            case .networkPermission, .succeeded, .failed: title
            }
        }
    }
    let id: UUID
    let attemptID = UUID()
    var stage: Stage
    var progress: Double?
    var detail = ""
    var offersNetworkSettings = false
    var finished: Bool { stage == .networkPermission || stage == .succeeded || stage == .failed }
}

private final class CaptureUploadProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let progress: @MainActor @Sendable (Double) -> Void
    init(_ progress: @escaping @MainActor @Sendable (Double) -> Void) { self.progress = progress }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let fraction = min(1, max(0, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
        Task { @MainActor in self.progress(fraction) }
    }
}

enum CaptureCloudUpload {
    struct SensorReply: Decodable {
        let id: Int
        let session_id: UUID
        let video_upload_token: String
    }
    struct VideoTicket: Decodable {
        let upload_url: URL
        let headers: [String: String]
        let receipt: String
    }
    struct Completion: Decodable {
        let id: Int
        let session_id: UUID
        let video_complete: Bool
    }
    struct UploadError: LocalizedError {
        let text: String
        var statusCode: Int? = nil
        var errorDescription: String? { text }
    }
    static let base = URL(string: "https://api.flyingrtx.com/api/v1/gymcount/")!

    static func checkedJSON(_ data: Data, response: URLResponse, expected: Int, fallback: String) throws -> Data {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == expected else {
            let detail = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["detail"] as? String
            throw UploadError(text: detail ?? "\(fallback)（\(status)）", statusCode: status)
        }
        return data
    }
    // These API requests are safe to repeat. The server deduplicates sample
    // submissions by capture ID and verifies the same bytes on retry.
    static func post(_ path: String, body: Data? = nil, token: String? = nil, session: URLSession = .shared) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = "POST"; request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = body
        let expected = path == "sessions" ? 201 : 200
        let retryDeadline = ContinuousClock.now + .seconds(8)
        for delay in [Duration.milliseconds(400), .milliseconds(1200)] {
            do {
                return try await responseBody(for: request, using: session, expected: expected)
            } catch let error as URLError where isTransient(error.code) && ContinuousClock.now + delay < retryDeadline {
                try await Task.sleep(for: delay)
            }
        }
        return try await responseBody(for: request, using: session, expected: expected)
    }
    private static func responseBody(for request: URLRequest, using session: URLSession, expected: Int) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        return try checkedJSON(data, response: response, expected: expected, fallback: String(localized: "上传失败"))
    }
    private static func isTransient(_ code: URLError.Code) -> Bool {
        switch code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            true
        default:
            false
        }
    }
    static func descriptor(file: URL, manifest: VideoCaptureManifest) throws -> Data {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var md5 = Insecure.MD5(), size = 0
        while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            size += chunk.count; md5.update(data: chunk)
        }
        guard size > 0, size <= 512 * 1024 * 1024, let duration = manifest.videoDuration, duration > 0 else {
            throw UploadError(text: String(localized: "录像文件不完整或超过 512 MB"))
        }
        var body: [String: Any] = ["size": size, "md5": Data(md5.finalize()).base64EncodedString(),
            "duration_seconds": duration, "clock_round_trip_seconds": manifest.clockRoundTrip,
            "alignment_correction_seconds": manifest.alignmentCorrection, "reference_events": manifest.referenceEvents]
        if let offset = manifest.sensorOffsetInVideo { body["sensor_offset_seconds"] = offset }
        return try JSONSerialization.data(withJSONObject: body)
    }
    static func uploadVideo(file: URL, manifest: VideoCaptureManifest, sensor: SensorReply, checkExisting: Bool,
                            onStage: @escaping @MainActor @Sendable (CaptureUploadStatus.Stage) -> Void,
                            onProgress: @escaping @MainActor @Sendable (Double) -> Void) async throws {
        await onStage(.preparingVideo)
        let body = try await Task.detached(priority: .utility) { try descriptor(file: file, manifest: manifest) }.value
        let ticket = try JSONDecoder().decode(VideoTicket.self, from: await post("videos/prepare", body: body, token: sensor.video_upload_token))
        func confirm() async throws {
            await onStage(.confirming)
            let data = try await post("videos/complete", token: ticket.receipt)
            let completion = try JSONDecoder().decode(Completion.self, from: data)
            guard completion.id == sensor.id, completion.session_id == manifest.id, completion.video_complete else {
                throw UploadError(text: String(localized: "录像关联失败，请重试"))
            }
        }
        if checkExisting {
            // On retry, verify the remote object before sending the video again.
            do {
                try await confirm()
                return
            } catch let error as UploadError where error.statusCode == 409 {
                // The server did not confirm a usable object. Send the same file again.
            }
        }
        var request = URLRequest(url: ticket.upload_url)
        request.httpMethod = "PUT"; request.timeoutInterval = 600
        for (key, value) in ticket.headers { request.setValue(value, forHTTPHeaderField: key) }
        await onStage(.video)
        let (_, response) = try await URLSession.shared.upload(for: request, fromFile: file,
                                                               delegate: CaptureUploadProgressDelegate(onProgress))
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200 else {
            throw UploadError(text: String(localized: "录像上传失败，请重试"), statusCode: status)
        }
        try await confirm()
    }
}
