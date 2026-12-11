#if DEBUG || GYMCOUNT_CAPTURE
import Foundation
import CoreMotion

final class LiveMotionBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var workoutID: UUID?
    private var wallAnchor = 0.0
    private var lastSample = -Double.infinity
    private var frames: [LiveMotionPacket.Frame] = []

    func selectWorkout(_ id: UUID?) {
        lock.withLock {
            guard workoutID != id else { return }
            workoutID = id
            wallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
            lastSample = -.infinity
            frames.removeAll(keepingCapacity: true)
        }
    }

    func append(_ data: CMAccelerometerData) {
        append(at: data.timestamp) { t in
            let a = data.acceleration
            return .init(acceleration: .init(t: t, x: a.x, y: a.y, z: a.z), motion: nil)
        }
    }

    func append(_ data: CMDeviceMotion, companionProgress: Double?, exercise: ExerciseType) {
        append(at: data.timestamp) { t in
            let u = data.userAcceleration, g = data.gravity, r = data.rotationRate
            let a = data.attitude, m = data.magneticField
            let motion = WorkoutTimeline.MotionSample(t: t, gravity: .init(x: g.x, y: g.y, z: g.z),
                userAcceleration: .init(x: u.x, y: u.y, z: u.z), rotationRate: .init(x: r.x, y: r.y, z: r.z),
                attitude: .init(x: a.roll, y: a.pitch, z: a.yaw), magneticField: m.accuracy == .uncalibrated
                    ? nil : .init(x: m.field.x, y: m.field.y, z: m.field.z))
            return .init(acceleration: .init(t: t, x: u.x + g.x, y: u.y + g.y, z: u.z + g.z),
                         motion: motion, companionProgress: companionProgress, companionExercise: exercise)
        }
    }

    private func append(at uptime: TimeInterval, frame: (Double) -> LiveMotionPacket.Frame) {
        lock.withLock {
            guard workoutID != nil, uptime - lastSample >= 0.075 else { return }
            lastSample = uptime
            frames.append(frame(wallAnchor + uptime))
            if frames.count > 12 { frames.removeFirst(frames.count - 12) }
        }
    }

    func drain() -> LiveMotionPacket? {
        lock.withLock {
            guard let workoutID, !frames.isEmpty else { return nil }
            let packet = LiveMotionPacket(workoutID: workoutID, frames: frames)
            frames.removeAll(keepingCapacity: true)
            return packet
        }
    }
}
#endif
