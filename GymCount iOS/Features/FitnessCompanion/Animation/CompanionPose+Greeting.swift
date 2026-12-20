import simd
import Foundation

extension CompanionPose {
    // The upper arm starts the greeting. Forearm, wrist and fingertips
    // follow a little later, including on the way down.
    struct Greeting {
        var prepare: Float = 0
        var arm: Float = 0
        var wave: Float = 0
        var open: Float = 0
        var settle: Float = 0
        var sweep: Float = 0
        var flick: Float = 0

        let gesture: CompanionGesture
        let age: Float

        init(_ move: Move, _ t: Float, _ tap: Float, gesture: CompanionGesture = .wave, automaticWave: Bool = true) {
            self.gesture = gesture
            age = tap
            guard move == .idle || move == .rest else { return }
            let automatic = automaticWave && move == .idle ? t.truncatingRemainder(dividingBy: 13.6) - 5.22 : -1
            func beat(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
                max(pulse(tap,a,b,c,d),pulse(automatic,a,b,c,d))
            }
            prepare = beat(0,0.13,0.16,0.37)
            arm = beat(0.08,0.48,1.35,1.86)
            wave = beat(0.16,0.57,1.39,1.92)
            open = beat(0.25,0.6,1.42,1.98)
            settle = beat(1.48,1.76,1.80,2.18)
            sweep = sin(11.5*t) * wave
            flick = sin(11.5*t - 1.03) * open
            if gesture != .wave {
                sweep *= 0.14
                flick *= 0.16
            }
        }
    }
}
