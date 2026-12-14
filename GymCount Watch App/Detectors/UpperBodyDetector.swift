import Foundation

extension ExerciseType {
    var countingAlgorithmVersion: String {
        switch self {
        case .benchPress: BenchAnalysis.version
        case .squat: SquatStream.version
        case .frontRaise: "front-raise-gravity-arc-20261205-v1"
        case .bulgarianSplitSquat: SquatStream.splitVersion
        case .deadlift: "rules-20261007"
        case .overheadPress, .barbellRow: UpperBodyDetector.version
        case .dumbbellShoulderPress: DumbbellPressStream.version
        case .bicepCurl: "curl-gravity-arc-20261210-v3"
        case .lateralRaise: "lateral-raise-gravity-arc-20261208-v3"
        case .hammerCurl: "hammer-curl-gravity-arc-20261122-v2"
        case .crunch: "crunch-gravity-20261212-v1"
        case .russianTwist: "manual-v1"
        }
    }
    var usesUpperBodyDetector: Bool {
        switch self {
        case .benchPress, .squat, .deadlift, .bulgarianSplitSquat, .russianTwist: false
        case .overheadPress, .dumbbellShoulderPress, .barbellRow, .bicepCurl, .lateralRaise, .frontRaise, .hammerCurl, .crunch: true
        }
    }
    var completionFeedbackVersion: String? {
        switch self {
        case .benchPress: BenchPressFeedback.version
        case .deadlift, .russianTwist: nil
        default: countingAlgorithmVersion
        }
    }

    var uploadFeedbackVersion: String? {
        completionFeedbackVersion
    }
}

struct UpperBodyCycle: Equatable {
    let start: Double
    let end: Double
}

// Streaming rules for the selected movement, not exercise recognition. Only a
// qualified upward stroke can complete; lowering rearms the next repetition.
final class UpperBodyDetector {
    static let version = "upper-body-live-20261104-v1"
    let exercise: ExerciseType
    private(set) var cycles: [UpperBodyCycle] = []
    private(set) var interrupted = false
    private var curlImpactAt: Double?
    var repCount: Int { cycles.count }
    var companionProgress: Double {
        if let arc { return arc.companionProgress }
        if let press { return press.companionProgress }
        if let crunch { return crunch.companionProgress }
        switch phase {
        case .ready: return 0
        case .lifting: return min(1, max(0, travel / (minimumTravel * 2)))
        case .returning: return max(0, min(1, (peakTravel - returnTravel) / (minimumTravel * 2)))
        }
    }

    private enum Phase { case ready, lifting, returning }
    private var phase = Phase.ready
    private var lastTime: Double?
    private var home: SIMD3<Double>?
    private var quietSince: Double?
    private var quietGravity: SIMD3<Double>?
    private var bias = 0.0
    private var acceleration = 0.0, velocity = 0.0, travel = 0.0
    private var peakTravel = 0.0, peakSpeed = 0.0
    private var startedAt = 0.0, returnTravel = 0.0
    private var topSince: Double?
    private var followingCompletion = false
    private var nextStart: Double?
    private var arc: GravityArcStream?
    private var press: DumbbellPressStream?
    private var crunch: CrunchStream?

    init?(exercise: ExerciseType) {
        guard exercise.usesUpperBodyDetector else { return nil }
        self.exercise = exercise
        switch exercise {
        case .bicepCurl: arc = GravityArcStream(minimumSwing: 1.65, isCurl: true)
        case .hammerCurl: arc = GravityArcStream(minimumSwing: 1.90)
        case .dumbbellShoulderPress: press = DumbbellPressStream()
        case .crunch: crunch = CrunchStream()
        // Both raises start with the arm hanging and end near horizontal.
        case .lateralRaise, .frontRaise: arc = GravityArcStream(minimumSwing: 1.12, returnSwing: 0.42, maximumRotationRatio: 1.50, isLateralRaise: exercise == .lateralRaise)
        default: break
        }
    }

    // ponytail: initial physical thresholds need wrist/video calibration with
    // each movement; no accuracy claim is inferred from the old lifts.
    private var minimumTravel: Double {
        switch exercise {
        case .overheadPress: 0.14
        case .barbellRow: 0.08
        default: 0.07
        }
    }
    private var minimumLiftTime: Double { exercise == .barbellRow ? 0.25 : 0.35 }

    func resetCount() {
        cycles = []; interrupted = false; lastTime = nil
        clearPhase()
    }

    func markInterrupted() {
        interrupted = true; lastTime = nil
        clearPhase()
    }

    private func clearPhase() {
        curlImpactAt = nil
        phase = .ready; home = nil; quietSince = nil; quietGravity = nil
        bias = 0; acceleration = 0; velocity = 0; travel = 0
        peakTravel = 0; peakSpeed = 0; returnTravel = 0; topSince = nil
        followingCompletion = false; nextStart = nil
        arc?.reset()
        if press != nil { press = DumbbellPressStream() }
        if crunch != nil { crunch = CrunchStream() }
    }

    func append(_ sample: BenchMotionSample) -> UpperBodyCycle? {
        let values = [sample.t, sample.gravity.x, sample.gravity.y, sample.gravity.z,
                      sample.user_acceleration.x, sample.user_acceleration.y, sample.user_acceleration.z,
                      sample.rotation_rate.x, sample.rotation_rate.y, sample.rotation_rate.z]
        guard values.allSatisfy(\.isFinite), (0.5...1.5).contains(upperBodyNorm(sample.gravity.value)) else {
            markInterrupted(); return nil
        }
        let impact = upperBodyNorm(sample.user_acceleration.value) > 4
        if let previousImpact = curlImpactAt {
            curlImpactAt = nil
            guard !impact, sample.t > previousImpact, sample.t - previousImpact <= 0.10 else {
                markInterrupted(); return nil
            }
        }
        if impact {
            // Discard an isolated dumbbell impact and its unfinished arc. Require
            // continuous samples on both sides before treating it as harmless.
            guard exercise == .bicepCurl, let previous = lastTime,
                  sample.t > previous, sample.t - previous <= 0.10 else {
                markInterrupted(); return nil
            }
            clearPhase()
            lastTime = nil
            curlImpactAt = sample.t
            return nil
        }
        let gravity = sample.gravity.value / upperBodyNorm(sample.gravity.value)
        if crunch != nil {
            let interval = lastTime.map { sample.t - $0 } ?? 0
            if lastTime != nil && (interval <= 0 || interval > 0.15) {
                markInterrupted()
                if interval <= 0 { return nil }
            }
            let dt = lastTime == nil ? 0 : interval
            lastTime = sample.t
            guard let cycle = crunch?.append(gravity: gravity, speed: upperBodyNorm(sample.rotation_rate.value),
                                             acceleration: upperBodyNorm(sample.user_acceleration.value),
                                             at: sample.t, interval: dt) else { return nil }
            cycles.append(cycle)
            return cycle
        }
        guard let previous = lastTime else {
            lastTime = sample.t
            _ = arc?.append(gravity: gravity, rotationSpeed: 0, verticalAcceleration: 0, at: sample.t, interval: 0)
            return nil
        }
        guard sample.t > previous, sample.t - previous <= 0.25 else { markInterrupted(); return nil }
        let dt = sample.t - previous
        lastTime = sample.t
        let rate = upperBodyNorm(sample.rotation_rate.value)
        if arc != nil {
            let projected = upperBodyDot(sample.user_acceleration.value, gravity) * 9.80665
            guard let cycle = arc?.append(gravity: gravity, rotationSpeed: rate, verticalAcceleration: projected, at: sample.t, interval: dt) else { return nil }
            cycles.append(cycle)
            return cycle
        }
        // Gravity points downward. This projection is independent of crown side
        // and wrist rotation; raw device X/Y/Z are never treated as world up.
        let upward = -upperBodyDot(sample.user_acceleration.value, gravity) * 9.80665
        if press != nil {
            guard let cycle = press?.append(gravity: gravity, upward: upward, rotation: rate,
                                            at: sample.t, interval: dt) else { return nil }
            cycles.append(cycle)
            return cycle
        }

        guard home != nil else {
            guard rate < 0.35, upperBodyNorm(sample.user_acceleration.value) < 0.065 else {
                quietSince = nil; quietGravity = nil; return nil
            }
            if let reference = quietGravity, upperBodyAngle(reference, gravity) < 0.12 {
                bias += (upward - bias) * min(1, dt / 0.25)
                if sample.t - (quietSince ?? sample.t) >= 0.5 {
                    self.home = gravity; velocity = 0; acceleration = 0
                }
            } else {
                quietGravity = gravity; quietSince = sample.t; bias = upward
            }
            return nil
        }

        guard rate <= 6 else { clearPhase(); return nil }
        acceleration += (upward - bias - acceleration) * min(1, dt / 0.08)
        velocity = velocity * exp(-dt / 5) + acceleration * dt

        switch phase {
        case .ready:
            if abs(acceleration) < 0.18, rate < 0.25, abs(velocity) < 0.06 {
                velocity *= exp(-dt / 0.1)
                bias += (upward - bias) * min(1, dt / 3)
            }
            if velocity < -0.07 {
                phase = .returning; returnTravel = 0; startedAt = sample.t
                followingCompletion = false; nextStart = nil
            } else if velocity > 0.07 {
                phase = .lifting; startedAt = nextStart ?? sample.t; travel = 0; nextStart = nil
                peakTravel = 0; peakSpeed = velocity; topSince = nil
            }
        case .lifting:
            travel += velocity * dt
            peakTravel = max(peakTravel, travel)
            peakSpeed = max(peakSpeed, velocity)
            guard sample.t - startedAt <= 8, abs(travel) <= 2 else { clearPhase(); return nil }
            let qualified = peakTravel >= minimumTravel && peakSpeed >= 0.10 &&
                sample.t - startedAt >= minimumLiftTime
            let atTop = velocity <= 0.035 && (velocity < -0.035 || (abs(acceleration) < 0.8 && rate < 1.2))
            if qualified && atTop {
                if topSince == nil { topSince = sample.t }
                if sample.t - topSince! >= 0.10 {
                    let cycle = UpperBodyCycle(start: startedAt, end: sample.t)
                    phase = .returning; returnTravel = 0; startedAt = sample.t; topSince = nil
                    followingCompletion = true; nextStart = nil
                    if let last = cycles.last, cycle.end - last.end < 0.5 { return nil }
                    cycles.append(cycle)
                    return cycle
                }
            } else { topSince = nil }
            // An incomplete lift is never turned into a repetition on lowering.
            if velocity < -0.08 && !qualified {
                phase = .returning; returnTravel = 0; startedAt = sample.t
                followingCompletion = false; nextStart = nil
            }
        case .returning:
            // Retain a measured lowering start for the next complete cycle,
            // excluding a rest held at the top and any initial setup movement.
            if followingCompletion && nextStart == nil && velocity < -0.07 { nextStart = sample.t }
            returnTravel += max(0, -velocity) * dt
            if returnTravel >= minimumTravel * 0.65 && velocity >= -0.025 {
                phase = .ready; self.home = gravity; velocity = 0; acceleration = 0
            } else if sample.t - startedAt > 8 {
                clearPhase()
            }
        }
        return nil
    }
}
