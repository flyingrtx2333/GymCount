import Foundation

// Sensor time is relative to the first accelerometer sample. `origin` is only
// present when that sample's wall-clock anchor was actually retained.
struct WorkoutTimeline: Codable, Equatable, Identifiable {
    static let fileKind = "gymcount.timeline.v1"
    static let receiptKind = "gymcount.timeline.receipt.v1"
    static let maximumFileBytes = 16 * 1024 * 1024
    static let maximumSamples = 19_200
    static let maximumEvents = 500

    struct Vector: Codable, Equatable {
        let x: Double
        let y: Double
        let z: Double
        var valid: Bool { [x, y, z].allSatisfy { $0.isFinite && abs($0) <= 1_000_000_000 } }
    }
    struct VectorSample: Codable, Equatable {
        let t: Double
        let x: Double
        let y: Double
        let z: Double
        var valid: Bool { Vector(x: x, y: y, z: z).valid }
    }
    struct MotionSample: Codable, Equatable {
        let t: Double
        let gravity: Vector
        let userAcceleration: Vector
        let rotationRate: Vector
        let attitude: Vector
        let magneticField: Vector?
        var valid: Bool {
            gravity.valid && userAcceleration.valid && rotationRate.valid && attitude.valid &&
            (magneticField?.valid ?? true)
        }
    }

    var version = 1
    var source: WorkoutSync.Record
    var origin: Date?
    var acceleration: [VectorSample]
    var motion: [MotionSample]
    var detectedEvents: [Double]
    var feedbackEvents: [Double]?
    var referenceEvents: [Double]?
    var algorithmVersion: String?
    var isPartial: Bool
    var id: UUID { source.id }
    var duration: Double {
        [acceleration.last?.t, motion.last?.t, detectedEvents.last,
         feedbackEvents?.last, referenceEvents?.last].compactMap { $0 }.max() ?? 0
    }

    var estimatedActiveDuration: TimeInterval? {
        if let known = source.activeDuration { return known }
        let samples = motion.map { sample in
            BenchMotionSample(t: sample.t,
                gravity: BenchVector(x: sample.gravity.x, y: sample.gravity.y, z: sample.gravity.z),
                user_acceleration: BenchVector(x: sample.userAcceleration.x, y: sample.userAcceleration.y, z: sample.userAcceleration.z),
                rotation_rate: BenchVector(x: sample.rotationRate.x, y: sample.rotationRate.y, z: sample.rotationRate.z))
        }
        guard let measured = ActionTiming.estimated(exercise: source.exercise, samples: samples,
            expectedCount: source.totalReps, events: detectedEvents), measured <= source.duration else { return nil }
        return measured
    }

    enum Failure: Error { case invalid, unsupported, conflicting }

    init(captureData: Data, source: WorkoutSync.Record, origin: Date? = nil) throws {
        struct Capture: Decodable {
            struct Motion: Decodable {
                let t: Double
                let gravity: Vector
                let user_acceleration: Vector
                let rotation_rate: Vector
                let attitude: Vector
                let magnetic_field: Vector?
                let magnetic_field_accuracy: Int?
            }
            let schema_version: Int?
            let session_id: UUID
            let started_at: String
            let exercise: String
            let duration_seconds: Double
            let samples: [VectorSample]
            let motion_samples: [Motion]?
            let detected_events: [Double]
            let feedback_events: [Double]?
            let reference_events: [Double]?
            let algorithm_version: String?
            let reference_events_truncated: Bool?
            let acceleration_unit: String?
            let rotation_unit: String?
            let attitude_unit: String?
        }
        guard captureData.count <= Self.maximumFileBytes else { throw Failure.invalid }
        let raw = try JSONDecoder().decode(Capture.self, from: captureData)
        guard raw.schema_version == nil || raw.schema_version == 1 || raw.schema_version == 2 else { throw Failure.unsupported }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard raw.session_id == source.id, raw.exercise == source.exercise,
              let started = fractional.date(from: raw.started_at) ?? ISO8601DateFormatter().date(from: raw.started_at),
              abs(started.timeIntervalSince(source.date)) <= 1.01,
              raw.duration_seconds.isFinite, raw.duration_seconds >= 0,
              raw.acceleration_unit == nil || raw.acceleration_unit == "g",
              raw.rotation_unit == nil || raw.rotation_unit == "rad/s",
              raw.attitude_unit == nil || raw.attitude_unit == "rad" else { throw Failure.invalid }
        guard raw.samples.count <= Self.maximumSamples,
              (raw.motion_samples?.count ?? 0) <= Self.maximumSamples else { throw Failure.invalid }
        let motion = (raw.motion_samples ?? []).map {
            MotionSample(t: $0.t, gravity: $0.gravity, userAcceleration: $0.user_acceleration,
                         rotationRate: $0.rotation_rate, attitude: $0.attitude,
                         magneticField: ($0.magnetic_field_accuracy ?? -1) >= 0 ? $0.magnetic_field : nil)
        }
        try self.init(source: source, origin: origin, acceleration: raw.samples, motion: motion,
                      detectedEvents: raw.detected_events, feedbackEvents: raw.feedback_events,
                      referenceEvents: raw.reference_events, algorithmVersion: raw.algorithm_version,
                      isPartial: raw.reference_events_truncated == true)
        guard duration <= raw.duration_seconds + 1 else { throw Failure.invalid }
    }

    init(source: WorkoutSync.Record, origin: Date?, acceleration: [VectorSample], motion: [MotionSample],
         detectedEvents: [Double], feedbackEvents: [Double]?, referenceEvents: [Double]? = nil,
         algorithmVersion: String?, isPartial: Bool = false) throws {
        self.source = source; self.origin = origin; self.acceleration = acceleration; self.motion = motion
        self.detectedEvents = detectedEvents; self.feedbackEvents = feedbackEvents
        self.referenceEvents = referenceEvents; self.algorithmVersion = algorithmVersion
        let endOffset = origin.map { max(0, $0.timeIntervalSince(source.date)) } ?? 0
        let measuredEnd = max(acceleration.last?.t ?? 0, motion.last?.t ?? 0) + endOffset
        self.isPartial = isPartial || acceleration.count == Self.maximumSamples ||
            motion.count == Self.maximumSamples || endOffset > 1 || source.duration - measuredEnd > 1 ||
            zip(acceleration, acceleration.dropFirst()).contains { $1.t - $0.t > 0.25 } ||
            zip(motion, motion.dropFirst()).contains { $1.t - $0.t > 0.25 }
        try validate()
    }

    func validate() throws {
        guard version == 1 else { throw Failure.unsupported }
        guard source.valid, acceleration.count <= Self.maximumSamples, motion.count <= Self.maximumSamples,
              !acceleration.isEmpty || !motion.isEmpty,
              acceleration.allSatisfy(\.valid), motion.allSatisfy(\.valid),
              (algorithmVersion?.count ?? 0) <= 200,
              Self.validTimes(acceleration.map(\.t), maximum: Self.maximumSamples, end: source.duration + 1),
              Self.validTimes(motion.map(\.t), maximum: Self.maximumSamples, end: source.duration + 1),
              Self.validTimes(detectedEvents, maximum: Self.maximumEvents, end: source.duration + 1),
              feedbackEvents.map({ Self.validTimes($0, maximum: Self.maximumEvents, end: source.duration + 1) }) ?? true,
              referenceEvents.map({ Self.validTimes($0, maximum: Self.maximumEvents, end: source.duration + 1) }) ?? true,
              duration <= source.duration + 1 else { throw Failure.invalid }
        if let origin {
            let offset = origin.timeIntervalSince(source.date)
            guard origin.timeIntervalSince1970.isFinite, offset >= -1, offset <= source.duration + 1,
                  max(0, offset) + duration <= source.duration + 1 else { throw Failure.invalid }
        }
    }

    private static func validTimes(_ times: [Double], maximum: Int, end: Double) -> Bool {
        times.count <= maximum && times.enumerated().allSatisfy { index, value in
            value.isFinite && value >= 0 && value <= min(86_400, end) && (index == 0 || value > times[index - 1])
        }
    }

    func merging(_ other: Self) throws -> Self {
        try validate(); try other.validate()
        guard source.sameSource(as: other.source),
              source.activeDuration == nil || other.source.activeDuration == nil || source.activeDuration == other.source.activeDuration,
              source.totalWeight == nil || other.source.totalWeight == nil || source.totalWeight == other.source.totalWeight,
              origin == nil || other.origin == nil || origin == other.origin,
              acceleration == other.acceleration, motion == other.motion,
              detectedEvents == other.detectedEvents, feedbackEvents == other.feedbackEvents,
              referenceEvents == other.referenceEvents, algorithmVersion == other.algorithmVersion,
              isPartial == other.isPartial || origin == nil || other.origin == nil else { throw Failure.conflicting }
        var merged = self
        if merged.source.activeDuration == nil { merged.source.activeDuration = other.source.activeDuration }
        if merged.source.totalWeight == nil { merged.source.totalWeight = other.source.totalWeight }
        if merged.origin == nil, other.origin != nil { merged.origin = other.origin; merged.isPartial = other.isPartial }
        return merged
    }
}
