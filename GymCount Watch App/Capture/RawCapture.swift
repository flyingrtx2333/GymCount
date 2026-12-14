import Foundation
import CoreMotion

// Independent streams retain sensor timestamps; never align them by callback order.
final class RawCapture {
    private let lock = NSLock()
    private let motion = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
    var completedMotionBlock: ((ArraySlice<CaptureMotion>) -> Void)?
    var completedAccelerationBlock: ((ArraySlice<CaptureSample>) -> Void)?
    private var origin: Double?
    private let wallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
    var originWallTime: Double? {
        lock.lock(); defer { lock.unlock() }
        return origin.map { wallAnchor + $0 }
    }
    private var points: [CaptureSample] = []
    private var gyro: [CaptureSample] = []
    private var deviceMotion: [CaptureMotion] = []
    private var magnetometer: [CaptureSample] = []
    private var events: [Double] = []
    private var feedbackEvents: [Double] = []
    private var eventsTruncated = false
    private var overflow = false
    private var sensorFailed = false
    private var accelerationContinuity = CaptureContinuity()
    private var motionContinuity = CaptureContinuity()
    var availability: CaptureAvailability {
        CaptureAvailability(gyroscope: motion.isGyroAvailable,
                            device_motion: motion.isDeviceMotionAvailable,
                            magnetometer: motion.isMagnetometerAvailable)
    }
    func start(includeDeviceMotion: Bool = true) {
        motion.gyroUpdateInterval = 1 / 40.0
        motion.deviceMotionUpdateInterval = 1 / 40.0
        motion.magnetometerUpdateInterval = 1 / 40.0
        if motion.isGyroAvailable {
            motion.startGyroUpdates(to: queue) { [weak self] data, error in
                guard let self else { return }
                if let data {
                    self.appendVector(data.timestamp, x: data.rotationRate.x, y: data.rotationRate.y, z: data.rotationRate.z, gyro: true)
                } else if error != nil { self.fail() }
            }
        }
        if includeDeviceMotion && motion.isDeviceMotionAvailable {
            motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] data, error in
                guard let self else { return }
                if let data { self.appendMotion(data) } else if error != nil { self.fail() }
            }
        }
        if motion.isMagnetometerAvailable {
            motion.startMagnetometerUpdates(to: queue) { [weak self] data, error in
                guard let self else { return }
                if let data {
                    self.appendVector(data.timestamp, x: data.magneticField.x, y: data.magneticField.y, z: data.magneticField.z, gyro: false)
                } else if error != nil { self.fail() }
            }
        }
    }
    func stop() {
        motion.stopGyroUpdates()
        motion.stopDeviceMotionUpdates()
        motion.stopMagnetometerUpdates()
        queue.waitUntilAllOperationsAreFinished()
    }
    private func fail() {
        lock.lock(); defer { lock.unlock() }
        sensorFailed = true
    }
    func append(_ data: CMAccelerometerData) {
        let received = ProcessInfo.processInfo.systemUptime
        lock.lock(); defer { lock.unlock() }
        if origin == nil { origin = data.timestamp }
        let t = data.timestamp - origin!
        guard points.last.map({ t > $0.t }) ?? true else { return }
        guard points.count < 19200 else { overflow = true; return }
        accelerationContinuity.observe(timestamp: data.timestamp, received: received)
        points.append(CaptureSample(t: t, received_t: max(0, received - origin!),
                                    x: data.acceleration.x, y: data.acceleration.y, z: data.acceleration.z))
        if points.count.isMultiple(of: 256) { completedAccelerationBlock?(points.suffix(256)) }
    }
    private func appendVector(_ timestamp: Double, x: Double, y: Double, z: Double, gyro isGyro: Bool) {
        let received = ProcessInfo.processInfo.systemUptime
        lock.lock(); defer { lock.unlock() }
        guard let origin, timestamp >= origin else { return }
        let t = timestamp - origin
        let last = isGyro ? gyro.last?.t : magnetometer.last?.t
        guard last.map({ t > $0 }) ?? true else { return }
        guard (isGyro ? gyro.count : magnetometer.count) < 19200 else { overflow = true; return }
        let sample = CaptureSample(t: t, received_t: max(0, received - origin), x: x, y: y, z: z)
        if isGyro { gyro.append(sample) } else { magnetometer.append(sample) }
    }
    func appendMotion(_ data: CMDeviceMotion) {
        let received = ProcessInfo.processInfo.systemUptime
        lock.lock(); defer { lock.unlock() }
        guard let origin, data.timestamp >= origin else { return }
        let t = data.timestamp - origin
        guard deviceMotion.last.map({ t > $0.t }) ?? true else { return }
        guard deviceMotion.count < 19200 else { overflow = true; return }
        motionContinuity.observe(timestamp: data.timestamp, received: received)
        let q = data.attitude.quaternion
        deviceMotion.append(CaptureMotion(t: t, received_t: max(0, received - origin),
            gravity: CaptureVector(x: data.gravity.x, y: data.gravity.y, z: data.gravity.z),
            user_acceleration: CaptureVector(x: data.userAcceleration.x, y: data.userAcceleration.y, z: data.userAcceleration.z),
            rotation_rate: CaptureVector(x: data.rotationRate.x, y: data.rotationRate.y, z: data.rotationRate.z),
            attitude: CaptureVector(x: data.attitude.roll, y: data.attitude.pitch, z: data.attitude.yaw),
            quaternion: CaptureQuaternion(x: q.x, y: q.y, z: q.z, w: q.w),
            magnetic_field: CaptureVector(x: data.magneticField.field.x, y: data.magneticField.field.y, z: data.magneticField.field.z),
            magnetic_field_accuracy: Int(data.magneticField.accuracy.rawValue), heading: data.heading))
        if deviceMotion.count.isMultiple(of: 256) { completedMotionBlock?(deviceMotion.suffix(256)) }
    }
    var elapsedDuration: Double? {
        lock.lock(); defer { lock.unlock() }
        return origin.map { max(0, ProcessInfo.processInfo.systemUptime - $0) }
    }
    func continuity() -> (gap: Double, delay: Double, age: Double?) {
        lock.lock(); defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        let timestamps = [accelerationContinuity.lastTimestamp,
                          availability.device_motion ? motionContinuity.lastTimestamp : nil].compactMap { $0 }
        return (max(accelerationContinuity.maximumGap, motionContinuity.maximumGap),
                max(accelerationContinuity.maximumDeliveryDelay, motionContinuity.maximumDeliveryDelay),
                timestamps.min().map { max(0, now - $0) })
    }
    func markRep(at timestamp: Double? = nil) {
        lock.lock(); defer { lock.unlock() }
        if let t = timestamp.flatMap({ time in origin.map { time - $0 } }) ?? points.last?.t, t >= 0 {
            if events.count < 500 { events.append(t) } else { eventsTruncated = true }
        }
    }
    func markFeedback(at time: Double) {
        lock.lock(); defer { lock.unlock() }
        guard let origin, time >= origin, feedbackEvents.count < 500 else { return }
        feedbackEvents.append(time - origin)
    }
    var recordedFeedback: [Double] {
        lock.lock(); defer { lock.unlock() }
        return feedbackEvents
    }
    func setBenchAnalysis(_ analysis: BenchAnalysis) {
        lock.lock(); defer { lock.unlock() }
        guard let origin else { return }
        events = analysis.cycles.map { $0.end - origin }.filter { $0 >= 0 }
        if events.count > 500 { events = Array(events.prefix(500)); eventsTruncated = true }
    }
    func snapshot() -> (points: [CaptureSample], gyro: [CaptureSample], motion: [CaptureMotion], magnetic: [CaptureSample], events: [Double], invalid: Bool, eventsTruncated: Bool) {
        lock.lock(); defer { lock.unlock() }
        let available = availability
        let incomplete = (available.gyroscope && gyro.count < 2) || (available.device_motion && deviceMotion.count < 2) || (available.magnetometer && magnetometer.count < 2)
        return (points, gyro, deviceMotion, magnetometer, events, overflow || sensorFailed || incomplete, eventsTruncated)
    }
}
