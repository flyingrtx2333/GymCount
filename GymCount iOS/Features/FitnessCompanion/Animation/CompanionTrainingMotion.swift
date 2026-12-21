import Foundation
import simd

/// Drives the eyes, head and breathing independently of rep progress.
/// All weights fade to zero, so the same clock works in the enlarged view.
struct CompanionTrainingMotion {
    let kind: CompanionBeat
    let age: Float
    var strength: Float {
        CompanionPose.pulse(age,0,0.21,kind == .best ? 1.85 : 1.03,kind == .best ? 3.1 : 2.15)
    }

    var breath: Float {
        switch kind {
        case .slower: -strength*0.46
        case .two: strength*0.39
        case .more, .best: strength*0.26
        default: 0
        }
    }
}

extension CompanionPose {
    mutating func train(_ motion: CompanionTrainingMotion?, effort: Float, rep: Float,
                        pitch: inout Float, headTurn: inout Float, roll: inout Float) {
        let lively = character == .feiyu
        let look = Self.pulse(rep,0,0.14,0.46,0.87)
        // Follow the lift, then look back at the user after each count.
        let focus: Float
        switch move {
        case .press, .bench: focus = -0.07 + 0.39*effort
        case .curl, .hammer, .front: focus = -0.45 + 0.34*effort
        case .squat, .split, .lateral: focus = -0.1 - 0.12*effort
        case .crunch, .twist: focus = -0.16
        default: return
        }
        features.x *= 0.32
        features.y = features.y*0.25 + focus*(1-look) + 0.12*look
        if move != .bench && move != .crunch && move != .twist {
            pitch -= focus*0.12*(1-look)
            headTurn += (-0.26-headTurn)*0.43*look
        }
        guard let motion else { return }
        let t = motion.age, w = motion.strength
        let nod = Self.pulse(t,0.08,0.34,0.42,0.79)
        let second = Self.pulse(t,0.62,0.82,0.89,1.12)
        var grin: Float, brow: Float, dip: Float
        switch motion.kind {
        case .start:
            grin = lively ? 0.89 : 0.56
            brow = 0.32
            dip = (lively ? 0.08 : 0.22)*nod
        case .steady:
            grin = lively ? 0.81 : 0.55
            brow = lively ? 0.28 : 0.08
            dip = lively ? 0.115*nod + 0.078*second : 0.06*nod
        case .slower:
            grin = lively ? 0.14 : 0.35
            brow = lively ? -0.32 : 0.24
            dip = 0.09*nod
            roll += (lively ? 0.024 : -0.105)*w
            dynamics.expression.w += (lively ? 0.51 : 0.13)*w
        case .two:
            grin = lively ? 0.72 : 0.48
            brow = lively ? -0.18 : 0.23
            dip = 0.12*nod + (lively ? 0.12 : 0.05)*second
        case .more, .best:
            let surprise = Self.pulse(t,0,0.16,0.3,0.68)
            grin = 0.98 - 0.56*surprise
            brow = 0.32 + 0.64*surprise
            dip = -0.1*surprise + 0.12*second
            roll += (lively ? 0.097 : -0.056)*w
            let joy = Self.pulse(t,0.46,0.6,0.76,0.97)
            blink.x = max(blink.x, joy*(lively ? 0.97 : 0.47))
            if !lively { blink.y = max(blink.y,joy*0.47) }
            features.w = max(features.w,surprise*0.72)
        }
        let scale: Float = move == .bench || move == .crunch ? 0.22 : 1
        pitch += scale*dip
        features.y += (0.12-features.y)*w
        features.z += (brow-features.z)*w
        smile += (grin-smile)*w
        dynamics.expression.x += (grin-dynamics.expression.x)*w
        dynamics.expression.w = min(1,dynamics.expression.w)
    }
}
