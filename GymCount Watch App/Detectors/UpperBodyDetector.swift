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

private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x*b.x + a.y*b.y + a.z*b.z }
private func norm(_ v: SIMD3<Double>) -> Double { sqrt(dot(v, v)) }
private func angle(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { acos(max(-1, min(1, dot(a, b)))) }

private struct CurlLiftEvidence {
    private struct Sample {
        let time: Double
        let gravity: SIMD3<Double>
        let acceleration: Double
        let interval: Double
    }

    private var samples: [Sample] = []
    private var filteredAcceleration = 0.0

    mutating func append(time: Double, gravity: SIMD3<Double>, acceleration: Double, interval: Double) -> Bool {
        let wasBelowAscent = filteredAcceleration < 0.5
        filteredAcceleration += (acceleration - filteredAcceleration) * min(1, interval / 0.09)
        samples.append(Sample(time: time, gravity: gravity, acceleration: acceleration, interval: interval))
        while let first = samples.first, time - first.time > 9 { samples.removeFirst() }
        return wasBelowAscent && filteredAcceleration >= 0.5
    }

    func confirmsLift(peakTime: Double, peakGravity: SIMD3<Double>, minimumSwing: Double) -> Bool {
        let minimumDot = cos(minimumSwing)
        guard let reach = samples.last(where: { $0.time < peakTime && dot($0.gravity, peakGravity) <= minimumDot }) else {
            return false
        }
        // Include the initial push, which can start before the wrist changes angle.
        let start = max(samples[0].time, reach.time - 0.25)
        let center = (start + peakTime) / 2
        var displacement = 0.0, directedImpulse = 0.0, totalImpulse = 0.0
        var farthestFromPeak = 0.0, arcTravel = 0.0
        var previousGravity: SIMD3<Double>?
        for sample in samples where sample.time >= start && sample.time <= peakTime {
            let impulse = sample.acceleration * sample.interval
            // Centering the integral limits drift from a constant acceleration offset.
            displacement += (center - sample.time) * impulse
            directedImpulse += sample.time < center ? impulse : -impulse
            totalImpulse += abs(impulse)
            let separation = angle(sample.gravity, peakGravity)
            if separation > farthestFromPeak {
                // Exclude any preceding return. Measure only the path toward this peak.
                farthestFromPeak = separation
                arcTravel = 0
            } else if let previousGravity {
                arcTravel += angle(previousGravity, sample.gravity)
            }
            previousGravity = sample.gravity
        }
        // A curl follows a single arc with a vertical push followed by braking.
        return displacement >= 0.12 && directedImpulse >= 0.55 * totalImpulse
            && arcTravel <= 1.30 * farthestFromPeak
    }
}

private struct GravityArcStream {
    private let minimumSwing: Double
    private let returnSwing: Double
    private let maximumRotationRatio: Double?

    private let isLateralRaise: Bool
    private var earlyVerticalImpulse = 0.0
    private var lateVerticalImpulse = 0.0
    private var completionTime = 0.0
    private let isCurl: Bool
    private var curlLift: CurlLiftEvidence?
    private var curlPeakTime = 0.0
    private var curlPeakGravity = SIMD3<Double>.zero
    private var countedTop: SIMD3<Double>?
    private var lowestGravity: SIMD3<Double>?
    private var descent = 0.0

    init(minimumSwing: Double, isCurl: Bool = false, returnSwing: Double = 0.54, maximumRotationRatio: Double? = nil, isLateralRaise: Bool = false) {
        self.isLateralRaise = isLateralRaise
        self.isCurl = isCurl
        self.curlLift = isCurl ? CurlLiftEvidence() : nil
        self.minimumSwing = minimumSwing
        self.returnSwing = returnSwing
        self.maximumRotationRatio = maximumRotationRatio
    }

    mutating func reset() {
        self = Self(minimumSwing: minimumSwing, isCurl: isCurl, returnSwing: returnSwing, maximumRotationRatio: maximumRotationRatio, isLateralRaise: isLateralRaise)
    }
    private enum Phase { case ready, lifting, returning }
    private var phase = Phase.ready
    private var filteredGravity: SIMD3<Double>?
    private var bottom: SIMD3<Double>?
    private var quietSince: Double?
    private var start = 0.0
    private var peakSwing = 0.0
    private var rotationTravel = 0.0

    var companionProgress: Double {
        guard phase != .ready, let bottom, let gravity = filteredGravity else { return 0 }
        return min(1, angle(bottom, gravity) / (isCurl ? 2.25 : minimumSwing * 1.2))
    }

    mutating func append(gravity: SIMD3<Double>, rotationSpeed: Double, verticalAcceleration: Double, at time: Double, interval: Double) -> UpperBodyCycle? {
        guard let previous = filteredGravity else {
            filteredGravity = gravity
            return nil
        }
        // Compare gravity vectors, which removes the dependency on a fixed watch axis.
        let smoothed = previous + (gravity - previous) * min(1, interval / 0.065)
        let length = norm(smoothed)
        guard length > 0.5 else {
            reset()
            filteredGravity = gravity
            return nil
        }
        let current = smoothed / length
        filteredGravity = current
        let gravityStep = angle(previous, current)
        let speed = gravityStep / interval
        let renewedAscent = curlLift?.append(time: time, gravity: current,
                                             acceleration: verticalAcceleration, interval: interval) == true
        if speed < 0.60 {
            if quietSince == nil { quietSince = time }
        } else {
            quietSince = nil
        }
        let settled = time - (quietSince ?? time)
        guard let bottom else {
            if settled >= 0.18 { self.bottom = current }
            return nil
        }
        let swing = angle(bottom, current)
        switch phase {
        case .ready:
            if swing >= 0.28, speed >= 0.65, dot(bottom, current) < dot(bottom, previous) {
                start = time
                peakSwing = swing
                if isCurl {
                    curlPeakTime = time
                    curlPeakGravity = current
                }
                earlyVerticalImpulse = 0
                lateVerticalImpulse = 0
                rotationTravel = swing
                phase = .lifting
            } else if settled >= 0.18 {
                self.bottom = current
            }
        case .lifting:
            if renewedAscent, time - start >= 0.5, speed < 1.8 {
                // The pickup can leave an open candidate as the actual curl starts.
                self.bottom = previous
                phase = .ready
                return nil
            }
            if maximumRotationRatio != nil { rotationTravel += max(gravityStep, rotationSpeed * interval) }
            if isLateralRaise {
                let impulse = verticalAcceleration * interval
                if swing < minimumSwing * 0.65 { earlyVerticalImpulse += impulse }
                if swing >= minimumSwing * 0.85 { lateVerticalImpulse += impulse }
            }
            if swing > peakSwing {
                peakSwing = swing
                if isCurl {
                    curlPeakTime = time
                    curlPeakGravity = current
                }
            }
            if time - start > 8 || (peakSwing < minimumSwing && (settled >= 0.23 || swing < 0.15)) {
                phase = .ready
                if settled >= 0.18 { self.bottom = current }
                else if swing >= 0.15 { self.bottom = nil }
            } else if peakSwing >= minimumSwing, time - start >= 0.28,
                      peakSwing - swing >= 0.045 || (speed < 0.25 && settled >= 0.10) {
                // Picking up or setting down the dumbbell can produce a large
                // wrist turn with much less change in the direction of gravity.
                // Positive projection onto CoreMotion gravity leads the lift;
                // the opposite impulse order indicates a lowering/handling stroke.
                let reversedLift = isLateralRaise && earlyVerticalImpulse < -0.05 && lateVerticalImpulse > 0.05
                let curlRejected = curlLift?.confirmsLift(peakTime: curlPeakTime, peakGravity: curlPeakGravity, minimumSwing: minimumSwing) == false
                if curlRejected {
                    // Preserve the last bottom so continuous reps can recover.
                    phase = .ready
                    return nil
                }
                if reversedLift || maximumRotationRatio.map({ rotationTravel > $0 * peakSwing }) == true {
                    phase = .ready
                    self.bottom = nil
                    return nil
                }
                completionTime = time
                countedTop = (isCurl || isLateralRaise) ? current : nil
                lowestGravity = current
                descent = 0
                phase = .returning
                return UpperBodyCycle(start: start, end: time)
            }
        case .returning:
            if swing <= returnSwing {
                phase = .ready
            } else if isLateralRaise, let countedTop, time - completionTime >= 5,
                      settled >= 0.4, angle(countedTop, current) > 0.55 {
                // After a break the resting wrist may never revisit the old bottom.
                self.bottom = current
                phase = .ready
            } else if isCurl, let countedTop {
                let distance = angle(countedTop, current)
                if distance >= descent {
                    descent = distance
                    lowestGravity = current
                } else if descent >= 1.2, descent - distance >= 0.14, let lowestGravity {
                    self.bottom = lowestGravity
                    phase = .ready
                }
            }
        }
        return nil
    }
}

private struct DumbbellPressStream {
    static let version = "dumbbell-press-vertical-20261205-v2"

    private enum Phase { case ready, lifting, lowering }
    private var phase = Phase.ready
    private var home: SIMD3<Double>?
    private var quietSince: Double?
    private var bias = 0.0
    private var acceleration = 0.0
    private var liftStart = 0.0
    private var liftGravity = SIMD3<Double>.zero
    private var braked = false
    private var topSince: Double?
    private var previousEnd = 0.0
    private var upwardImpulse = 0.0
    private var downwardImpulse = 0.0
    private var previewVelocity = 0.0
    private(set) var companionProgress = 0.0

    mutating func append(gravity: SIMD3<Double>, upward: Double, rotation: Double,
                         at time: Double, interval: Double) -> UpperBodyCycle? {
        // Express motion in world vertical. Discard a candidate when the wrist
        // leaves the pressing orientation, such as lifting the weights to the shoulders.
        if let home, rotation > 2.8 || angle(home, gravity) > 0.42 {
            self = Self()
        }
        guard home != nil else {
            guard rotation < 0.58, abs(upward) < 0.75 else {
                quietSince = nil
                return nil
            }
            if let quietSince {
                bias += (upward - bias) * min(1, interval / 0.28)
                if time - quietSince >= 0.42 { home = gravity }
            } else {
                quietSince = time
                bias = upward
            }
            return nil
        }

        acceleration += (upward - bias - acceleration) * min(1, interval / 0.09)
        if phase == .ready && companionProgress == 0 {
            previewVelocity = 0
        } else {
            previewVelocity = previewVelocity * exp(-interval / 0.9) + acceleration * interval
            companionProgress = min(1, max(0, companionProgress + previewVelocity * interval / 0.26))
        }
        switch phase {
        case .ready:
            if acceleration > 0.58 {
                phase = .lifting
                liftStart = time
                liftGravity = gravity
                braked = false
                upwardImpulse = acceleration * interval
                previewVelocity = upwardImpulse
                topSince = nil
            }
        case .lifting:
            upwardImpulse += max(0, acceleration) * interval
            if acceleration <= -0.06 { braked = true }
            // Small rebounds around the top should not restart confirmation.
            if acceleration > 0.70 {
                topSince = nil
            } else if topSince == nil && acceleration <= 0.45 {
                topSince = time
            }
            if let topSince, time - topSince >= 0.09 {
                // A vanished acceleration pulse can also be an aborted lift.
                // Require braking or a measured wrist change to confirm the top.
                if upwardImpulse >= 0.40, time - liftStart >= 0.18,
                   braked || angle(liftGravity, gravity) >= 0.09 {
                    companionProgress = 1
                    previewVelocity = 0
                    beginLowering(at: time)
                    return UpperBodyCycle(start: liftStart, end: time)
                }
                if upwardImpulse < 0.40 || time - topSince > 0.24 { phase = .ready }
            } else if time - liftStart > 2.2 {
                beginLowering(at: time)
            }
        case .lowering:
            if time - previousEnd >= 0.20 {
                downwardImpulse = downwardImpulse * exp(-interval / 0.9) + max(0, -acceleration) * interval
                if downwardImpulse >= 0.30 { phase = .ready }
            }
        }
        return nil
    }

    private mutating func beginLowering(at time: Double) {
        phase = .lowering
        previousEnd = time
        downwardImpulse = 0
    }
}

// Streaming rules for the selected movement, not exercise recognition. Only a
// qualified upward stroke can complete; lowering rearms the next repetition.
// Hands by the ears: learn the resting wrist direction, then count once at
// the top. A held contraction stays locked until the next distinct return.
private struct CrunchStream {
    private enum Phase { case waiting, ready, rising(start: Double) }
    private var phase = Phase.waiting
    private var filteredGravity: SIMD3<Double>?
    private var filteredSpeed = 0.0
    private var bottom: SIMD3<Double>?
    private var quietSince: Double?
    private var quietSum = SIMD3<Double>.zero
    private var quietSamples = 0
    private var nearBottomSince: Double?
    private var returnedAt: Double?
    private var topSince: Double?
    private var lastCompletion: Double?
    private(set) var companionProgress = 0.0

    mutating func append(gravity: SIMD3<Double>, speed: Double, acceleration: Double,
                         at time: Double, interval: Double) -> UpperBodyCycle? {
        let alpha = 1 - exp(-interval / 0.065)
        let previous = filteredGravity ?? gravity
        let filtered = previous + alpha * (gravity - previous)
        filteredSpeed = filteredGravity == nil ? speed : filteredSpeed + alpha * (speed - filteredSpeed)
        filteredGravity = filtered
        let length = norm(filtered)
        guard length > 0.5 else { self = Self(); return nil }
        let current = filtered / length
        let degrees = bottom.map { angle($0, current) * 180 / .pi } ?? 0
        companionProgress = min(1, max(0, (degrees - 12) / 53))

        switch phase {
        case .waiting:
            // If the wrist moves while lying down, retain the previous baseline.
            // Only a sustained return followed by a new departure can rearm it.
            if let lastCompletion, bottom != nil, time - lastCompletion >= 0.6, degrees <= 18 {
                if nearBottomSince == nil { nearBottomSince = time }
                if time - (nearBottomSince ?? time) >= 0.25 { returnedAt = time }
            } else {
                nearBottomSince = nil
            }
            if let returnedAt, time - returnedAt < 2.5, degrees > 34 {
                phase = .rising(start: time)
                clearReturn()
                return nil
            }
            guard current.z >= 0.8, filteredSpeed <= 0.75, acceleration < 0.22 else {
                quietSince = nil
                return nil
            }
            if quietSince == nil {
                quietSince = time
                quietSum = .zero
                quietSamples = 0
            }
            quietSum += current
            quietSamples += 1
            if quietSamples >= 3, time - (quietSince ?? time) + min(0.025, interval / 2) >= 0.15 {
                bottom = quietSum / norm(quietSum)
                phase = .ready
                clearReturn()
            }
        case .ready:
            if degrees >= 18 {
                phase = .rising(start: time)
            } else if degrees < 12, filteredSpeed < 0.5, let bottom {
                let adjusted = 0.95 * bottom + 0.05 * current
                self.bottom = adjusted / norm(adjusted)
            }
        case .rising(let start):
            guard (12...110).contains(degrees), time - start <= 2.5 else {
                phase = .waiting
                bottom = nil
                topSince = nil
                return nil
            }
            guard degrees >= 50, filteredSpeed <= 0.75 else { topSince = nil; return nil }
            if topSince == nil { topSince = time }
            guard time - (topSince ?? time) >= 0.18, time - start >= 0.35,
                  lastCompletion.map({ time - $0 >= 1.2 }) ?? true else { return nil }
            topSince = nil
            phase = .waiting
            lastCompletion = time
            return UpperBodyCycle(start: start, end: time)
        }
        return nil
    }

    private mutating func clearReturn() {
        quietSince = nil
        nearBottomSince = nil
        returnedAt = nil
    }
}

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
        guard values.allSatisfy(\.isFinite), (0.5...1.5).contains(norm(sample.gravity.value)) else {
            markInterrupted(); return nil
        }
        let impact = norm(sample.user_acceleration.value) > 4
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
        let gravity = sample.gravity.value / norm(sample.gravity.value)
        if crunch != nil {
            let interval = lastTime.map { sample.t - $0 } ?? 0
            if lastTime != nil && (interval <= 0 || interval > 0.15) {
                markInterrupted()
                if interval <= 0 { return nil }
            }
            let dt = lastTime == nil ? 0 : interval
            lastTime = sample.t
            guard let cycle = crunch?.append(gravity: gravity, speed: norm(sample.rotation_rate.value),
                                             acceleration: norm(sample.user_acceleration.value),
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
        let rate = norm(sample.rotation_rate.value)
        if arc != nil {
            let projected = dot(sample.user_acceleration.value, gravity) * 9.80665
            guard let cycle = arc?.append(gravity: gravity, rotationSpeed: rate, verticalAcceleration: projected, at: sample.t, interval: dt) else { return nil }
            cycles.append(cycle)
            return cycle
        }
        // Gravity points downward. This projection is independent of crown side
        // and wrist rotation; raw device X/Y/Z are never treated as world up.
        let upward = -dot(sample.user_acceleration.value, gravity) * 9.80665
        if press != nil {
            guard let cycle = press?.append(gravity: gravity, upward: upward, rotation: rate,
                                            at: sample.t, interval: dt) else { return nil }
            cycles.append(cycle)
            return cycle
        }

        guard home != nil else {
            guard rate < 0.35, norm(sample.user_acceleration.value) < 0.065 else {
                quietSince = nil; quietGravity = nil; return nil
            }
            if let reference = quietGravity, angle(reference, gravity) < 0.12 {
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
