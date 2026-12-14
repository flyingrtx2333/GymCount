import Foundation

struct DumbbellPressStream {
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
        if let home, rotation > 2.8 || upperBodyAngle(home, gravity) > 0.42 {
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
                   braked || upperBodyAngle(liftGravity, gravity) >= 0.09 {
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
