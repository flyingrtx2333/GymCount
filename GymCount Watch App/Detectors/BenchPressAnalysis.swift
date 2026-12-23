import Foundation

// Shared by Watch and iPhone. Input is sensor time and fused motion only;
// repetition labels, video markers and callback arrival time are never inputs.
struct BenchVector: Codable {
    let x: Double
    let y: Double
    let z: Double
    var value: SIMD3<Double> { SIMD3(x, y, z) }
}

struct BenchMotionSample: Decodable {
    let t: Double
    let gravity: BenchVector
    let user_acceleration: BenchVector
    let rotation_rate: BenchVector
}

struct BenchCycle: Codable, Equatable {
    let start: Double
    let turn: Double
    let end: Double
}

struct BenchAnalysis {
    static let version = "bench-live-top-return-20261214-v4"
    var cycles: [BenchCycle] = []
    var status = "insufficient_data"
    var count: Int? { status == "estimated" || status == "low_motion" ? cycles.count : nil }
}

enum BenchPressAnalysis {
    static func analyze(_ samples: [BenchMotionSample]) -> BenchAnalysis {
        let stream = BenchPressStream()
        for sample in samples { _ = stream.append(sample) }
        return stream.snapshot()
    }
}

// The Watch and offline replay consume the same irreversible top-return events.
// Callback age affects feedback only. A snapshot never finishes a partial press.
final class BenchPressStream {
    private(set) var cycles: [BenchCycle] = []
    private(set) var interrupted = false
    private var hasInterval = false
    private var last: Double?
    private var top: SIMD3<Double>?
    private var quiet: [(Double, SIMD3<Double>)] = []
    private var state = 0
    private var acceleration = 0.0, velocity = 0.0
    private var start = 0.0, turn = 0.0, span = 0.0, down = 0.0, up = 0.0
    private var strictTopSince: Double?
    private var heldSince: Double?
    private var skippedTopRotation = false

    var companionProgress: Double {
        guard state != 0 else { return 0 }
        let depth = min(1, max(0, down / 0.19))
        return state == 1 ? depth : depth * max(0, 1 - up / max(0.04, down))
    }

    private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x*b.x + a.y*b.y + a.z*b.z }
    private func norm(_ v: SIMD3<Double>) -> Double { sqrt(dot(v, v)) }
    private func angle(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { acos(max(-1, min(1, dot(a, b)))) }
    private func clearPhase() {
        top = nil; quiet = []; state = 0; velocity = 0; acceleration = 0; heldSince = nil; strictTopSince = nil
        skippedTopRotation = false
    }
    func reset() {
        clearPhase()
        last = nil
        cycles = []
        interrupted = false
        hasInterval = false
    }

    func markInterrupted() {
        clearPhase()
        last = nil
        interrupted = true
    }

    func snapshot(stoppedAt: Double? = nil) -> BenchAnalysis {
        let missingTail = stoppedAt.flatMap { stop in last.map { stop - $0 > 1 } } ?? false
        let status = interrupted || missingTail || !hasInterval ? "insufficient_data"
            : (cycles.isEmpty ? "low_motion" : "estimated")
        return BenchAnalysis(cycles: cycles, status: status)
    }

    func append(_ sample: BenchMotionSample) -> BenchCycle? {
        let values = [sample.t, sample.gravity.x, sample.gravity.y, sample.gravity.z,
                      sample.user_acceleration.x, sample.user_acceleration.y, sample.user_acceleration.z,
                      sample.rotation_rate.x, sample.rotation_rate.y, sample.rotation_rate.z]
        guard values.allSatisfy(\.isFinite), norm(sample.gravity.value) >= 0.5 else { markInterrupted(); return nil }
        guard let previous = last else { last = sample.t; return nil }
        guard sample.t > previous else { markInterrupted(); return nil }
        let dt = sample.t - previous
        last = sample.t
        guard dt <= 0.25 else { clearPhase(); interrupted = true; return nil }
        hasInterval = true
        let g = sample.gravity.value/norm(sample.gravity.value)
        let rate = norm(sample.rotation_rate.value)
        acceleration += (dot(sample.user_acceleration.value, g)*9.80665 - acceleration)*min(1, dt/0.08)
        velocity = velocity*exp(-dt/4) + acceleration*dt
        guard let top else {
            quiet.append((sample.t, g)); quiet.removeAll { sample.t - $0.0 > 0.5 }
            if let first = quiet.first, sample.t - first.0 >= 0.45,
               quiet.allSatisfy({ angle(g, $0.1) < 0.10 }) {
                self.top = g; velocity = 0; acceleration = 0; quiet = []
            }
            return nil
        }
        let distance = angle(g, top)
        if rate > 3, state == 2, distance < 0.10, !skippedTopRotation {
            // One sharp wrist adjustment at lockout must be followed by a fresh top hold.
            skippedTopRotation = true
            heldSince = nil
            strictTopSince = nil
            return nil
        }
        guard distance <= 0.7, rate <= 3 else { clearPhase(); return nil }
        skippedTopRotation = false
        if state == 0 {
            if distance < 0.07, rate < 0.35, abs(acceleration) < 0.5 { velocity *= 0.6 }
            // An unrack moving away from the reference is not a repetition.
            if velocity > 0.09, distance > 0.08 { clearPhase(); return nil }
            if velocity < -0.10, distance > 0.10 {
                state = 1; start = sample.t; span = distance; down = 0; up = 0
            }
        } else {
            span = max(span, distance)
            guard sample.t - start <= 10 else { clearPhase(); return nil }
            if state == 1 {
                down += max(0, -velocity)*dt
                // Integrated velocity can drift during a slow press. A substantial
                // reversal of the measured wrist angle also identifies the ascent.
                let rising = velocity > 0.08 || (span > 0.16 && distance < span * 0.7)
                if rising, sample.t - start > 0.25 { state = 2; turn = sample.t }
            } else {
                up += max(0, velocity)*dt
                // Conservative face-plane gate excludes standing preparation in
                // current recordings. Other wrist postures require device validation.
                // A brief wrist roll can interrupt the hold even when the bar
                // has returned. Only bridge it after a substantial down/up cycle
                // already entered the top zone. Never trigger while rolling.
                let rollingAtTop = heldSince.map { sample.t - $0 <= 0.20 } == true && down >= 0.15 && up >= 0.10 &&
                    span >= 0.25 && distance < 0.15 && rate <= 2.5
                let returned = distance < (heldSince == nil ? 0.10 : 0.15) &&
                    abs(top.z) < 0.5 && (rate < 1.5 || rollingAtTop)
                // On a slow press, integrated speed drifts toward zero before lockout.
                // Require a deep descent, a sustained ascent, and a near-full return.
                let slowPress = sample.t - turn >= 1 && span >= 0.25 &&
                    distance < span * 0.30 && down >= 0.15 && up >= 0.02
                if returned, sample.t - turn > 0.25, sample.t - start >= 1,
                   span >= 0.15, down >= 0.04, up >= 0.035 || slowPress {
                    if heldSince == nil { heldSince = sample.t }
                    strictTopSince = distance < 0.08 && rate < 1.5 ? (strictTopSince ?? sample.t) : nil
                    let held = sample.t - (heldSince ?? sample.t)
                    let centered = sample.t - (strictTopSince ?? sample.t) >= 0.25
                    // A wrist may roll outward again while the arms stay extended.
                    if rate < 1.5 && (centered || (held >= 0.25 && distance >= 0.105) || (held >= 0.42 && strictTopSince == nil)) {
                        let cycle = BenchCycle(start: start, turn: turn, end: sample.t)
                        state = 0; velocity = 0; acceleration = 0; heldSince = nil; strictTopSince = nil
                        cycles.append(cycle)
                        return cycle
                    }
                } else { heldSince = nil; strictTopSince = nil }
            }
        }
        return nil
    }
}
