import Foundation

// Hands by the ears: learn the resting wrist direction, then count once at
// the top. A held contraction stays locked until the next distinct return.
struct CrunchStream {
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
        let length = upperBodyNorm(filtered)
        guard length > 0.5 else { self = Self(); return nil }
        let current = filtered / length
        let degrees = bottom.map { upperBodyAngle($0, current) * 180 / .pi } ?? 0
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
                bottom = quietSum / upperBodyNorm(quietSum)
                phase = .ready
                clearReturn()
            }
        case .ready:
            if degrees >= 18 {
                phase = .rising(start: time)
            } else if degrees < 12, filteredSpeed < 0.5, let bottom {
                let adjusted = 0.95 * bottom + 0.05 * current
                self.bottom = adjusted / upperBodyNorm(adjusted)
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
