import Foundation

// A bounded, transient batch. The history sync and full-resolution archive
// remain independent from the live preview.
struct LiveMotionPacket: Codable {
    static let kind = "gymcount.workout.motion.v1"
    static let subscription = "gymcount.workout.motion.preview.v1"
    static let subscribe = Data((subscription + ".on").utf8)
    static let unsubscribe = Data((subscription + ".off").utf8)
    // At 320 ms per packet this leaves headroom for counts within HealthKit's 100 KB / 10 s limit.
    private static let mirroredByteLimit = 2_304

    struct Frame: Codable {
        let acceleration: WorkoutTimeline.VectorSample
        let motion: WorkoutTimeline.MotionSample?
        var companionProgress: Double? = nil
        var companionExercise: ExerciseType? = nil
        var time: Double { acceleration.t }
        fileprivate var valid: Bool {
            time.isFinite && time > 0 && acceleration.valid &&
                (motion.map { $0.t == time && $0.valid } ?? true) &&
                (companionProgress.map { (0...1).contains($0) } ?? true)
        }
    }

    let workoutID: UUID
    let frames: [Frame]

    var message: [String: Any] {
        ["kind": Self.kind, "payload": (try? JSONEncoder().encode(self)) ?? Data()]
    }

    static func decode(_ message: [String: Any]) -> Self? {
        guard message["kind"] as? String == kind, let data = message["payload"] as? Data,
              data.count <= 16_384, let packet = try? JSONDecoder().decode(Self.self, from: data),
              packet.isValid else { return nil }
        return packet
    }

    private var isValid: Bool {
        (1...12).contains(frames.count) && frames.allSatisfy(\.valid) &&
            zip(frames, frames.dropFirst()).allSatisfy { $0.time < $1.time }
    }

    var mirroredData: Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let recent = Self(workoutID: workoutID, frames: Array(frames.suffix(5)))
        guard let data = try? encoder.encode(recent), data.count <= Self.mirroredByteLimit else { return nil }
        return data
    }

    static func decodeMirrored(_ data: Data) -> Self? {
        guard data.count <= mirroredByteLimit, let packet = try? PropertyListDecoder().decode(Self.self, from: data),
              packet.isValid else { return nil }
        return packet
    }
}

enum MirroredWorkoutPayload {
    case state(LiveWorkoutUpdate), motion(LiveMotionPacket)

    init?(_ data: Data) {
        if data.starts(with: "bplist00".utf8) {
            guard let packet = LiveMotionPacket.decodeMirrored(data) else { return nil }
            self = .motion(packet)
        } else {
            guard let update = LiveWorkoutUpdate.decode(data) else { return nil }
            self = .state(update)
        }
    }
}

struct MotionPreviewSubscription {
    enum Route { case mirror, connectivity }
    private var mirrorUntil: ContinuousClock.Instant?
    private var connectivityUntil: ContinuousClock.Instant?

    mutating func set(_ active: Bool, via route: Route, at now: ContinuousClock.Instant = .now) {
        let until = active ? now.advanced(by: .seconds(12)) : nil
        switch route {
        case .mirror: mirrorUntil = until
        case .connectivity: connectivityUntil = until
        }
    }

    func route(mirroring: Bool, reachable: Bool, at now: ContinuousClock.Instant = .now) -> Route? {
        if mirroring, let mirrorUntil, mirrorUntil > now { return .mirror }
        if reachable, let connectivityUntil, connectivityUntil > now { return .connectivity }
        return nil
    }
}
