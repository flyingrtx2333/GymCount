import Foundation
import CoreMotion

final class BenchPressDetector {
    private let stream = BenchPressStream()
    var companionProgress: Double { stream.companionProgress }
    var onCompletion: ((BenchCycle) -> Void)?
    var onInterruption: (() -> Void)?

    func processMotion(_ data: CMDeviceMotion) {
        let sample = BenchMotionSample(t: data.timestamp,
            gravity: BenchVector(x: data.gravity.x, y: data.gravity.y, z: data.gravity.z),
            user_acceleration: BenchVector(x: data.userAcceleration.x, y: data.userAcceleration.y, z: data.userAcceleration.z),
            rotation_rate: BenchVector(x: data.rotationRate.x, y: data.rotationRate.y, z: data.rotationRate.z))
        process(sample)
    }

    func process(_ sample: BenchMotionSample) {
        let interrupted = stream.interrupted
        if let cycle = stream.append(sample) { onCompletion?(cycle) }
        if !interrupted && stream.interrupted { onInterruption?() }
    }

    func markInterrupted() { stream.markInterrupted() }
    func finish(receivedAt: Double = ProcessInfo.processInfo.systemUptime) -> BenchAnalysis {
        stream.snapshot(stoppedAt: receivedAt)
    }
    func resetCount() { stream.reset() }
}
