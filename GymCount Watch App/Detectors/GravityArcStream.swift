import Foundation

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
        guard let reach = samples.last(where: { $0.time < peakTime && upperBodyDot($0.gravity, peakGravity) <= minimumDot }) else {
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
            let separation = upperBodyAngle(sample.gravity, peakGravity)
            if separation > farthestFromPeak {
                // Exclude any preceding return. Measure only the path toward this peak.
                farthestFromPeak = separation
                arcTravel = 0
            } else if let previousGravity {
                arcTravel += upperBodyAngle(previousGravity, sample.gravity)
            }
            previousGravity = sample.gravity
        }
        // A curl follows a single arc with a vertical push followed by braking.
        return displacement >= 0.12 && directedImpulse >= 0.55 * totalImpulse
            && arcTravel <= 1.30 * farthestFromPeak
    }
}

struct GravityArcStream {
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
        return min(1, upperBodyAngle(bottom, gravity) / (isCurl ? 2.25 : minimumSwing * 1.2))
    }

    mutating func append(gravity: SIMD3<Double>, rotationSpeed: Double, verticalAcceleration: Double, at time: Double, interval: Double) -> UpperBodyCycle? {
        guard let previous = filteredGravity else {
            filteredGravity = gravity
            return nil
        }
        // Compare gravity vectors, which removes the dependency on a fixed watch axis.
        let smoothed = previous + (gravity - previous) * min(1, interval / 0.065)
        let length = upperBodyNorm(smoothed)
        guard length > 0.5 else {
            reset()
            filteredGravity = gravity
            return nil
        }
        let current = smoothed / length
        filteredGravity = current
        let gravityStep = upperBodyAngle(previous, current)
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
        let swing = upperBodyAngle(bottom, current)
        switch phase {
        case .ready:
            if swing >= 0.28, speed >= 0.65, upperBodyDot(bottom, current) < upperBodyDot(bottom, previous) {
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
                      settled >= 0.4, upperBodyAngle(countedTop, current) > 0.55 {
                // After a break the resting wrist may never revisit the old bottom.
                self.bottom = current
                phase = .ready
            } else if isCurl, let countedTop {
                let distance = upperBodyAngle(countedTop, current)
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
