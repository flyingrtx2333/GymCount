@preconcurrency import AVFoundation
import Foundation

@MainActor
final class CaptureCamera {
    let session = AVCaptureSession()
    let output = AVCaptureMovieFileOutput()
    private let cameraQueue = DispatchQueue(label: "GymCount.camera")

    func stop() {
        let session = session
        cameraQueue.async { session.stopRunning() }
    }

    func start() async throws {
        let session = session, output = output
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { throw CaptureError.text(String(localized: "相机不可用")) }
        let input = try AVCaptureDeviceInput(device: device)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            cameraQueue.async {
                if !session.inputs.isEmpty {
                    session.startRunning(); continuation.resume(); return
                }
                session.beginConfiguration()
                session.sessionPreset = .hd1280x720
                guard session.canAddInput(input), session.canAddOutput(output) else {
                    session.commitConfiguration(); continuation.resume(throwing: CaptureError.text(String(localized: "无法配置录像"))); return
                }
                session.addInput(input); session.addOutput(output)
                output.maxRecordedDuration = CMTime(seconds: 185, preferredTimescale: 600)
                session.commitConfiguration(); session.startRunning()
                continuation.resume()
            }
        }
    }
}
