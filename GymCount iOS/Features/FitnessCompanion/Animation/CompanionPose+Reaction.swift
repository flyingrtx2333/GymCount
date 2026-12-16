import Foundation
import simd

extension CompanionPose.Greeting {
    struct Expression {
        var forward: Float = 0
        var nod: Float = 0
        var tilt: Float = 0
        var lean: Float = 0
        var roll: Float = 0
    }

    var pump: Float {
        let pulse = CompanionPose.pulse
        return pulse(age,0.42,0.64,0.70,0.92) + 0.76*pulse(age,0.93,1.12,1.19,1.39)
    }

    var expression: Expression {
        let pulse = CompanionPose.pulse
        let dip = pulse(age,0.38,0.68,0.78,1.21)
        switch gesture {
        case .wave: return Expression()
        case .nod:
            let second = pulse(age,0.94,1.11,1.16,1.39)
            return Expression(forward: 0.8*open, nod: 0.18*dip + 0.12*second, tilt: -0.11*arm)
        case .heart:
            return Expression(nod: 0.21*dip, tilt: -0.22*arm, lean: 0.094*arm, roll: 0.07*open)
        case .highFive:
            return Expression(forward: 2.1*open, nod: -0.11*dip, tilt: 0.076*arm, lean: 0.15*dip)
        case .fistPump:
            return Expression(nod: -0.096*pump, tilt: -0.13*open, lean: 0.074*(arm-pump), roll: 0.067*pump)
        case .victory:
            return Expression(nod: 0.056*dip, tilt: -0.24*open, roll: -0.065*wave)
        }
    }

    // Vary shoulder abduction, forward swing and elbow flexion. The existing
    // forward kinematics retains both bone lengths throughout the transition.
    struct Arm {
        var raise: Float = 1.164
        var push: Float = 0.317
        var angle: Float = 2.91
        var sweep: Float = 0.171
        var roll: Float = -2.89
        var fan: Float = 1.21
        var curl: Float = 0.089
        var flick: Float = 0.086
    }

    var target: Arm {
        switch gesture {
        case .wave: return Arm()
        case .nod: return Arm(raise: 0.82, push: 0.38, angle: 2.70, sweep: 0.22, fan: 0.64, curl: 0.23)
        case .heart:
            return Arm(raise: 0.24, push: 0.31, angle: 2.84, sweep: 0.64,
                       roll: 0.03, fan: 0.16, curl: 0.34, flick: 0.08)
        case .highFive:
            let press = CompanionPose.pulse(age,0.42,0.71,0.87,1.23)
            return Arm(raise: 0.58, push: 0.79+0.91*press, angle: 2.69-0.32*press, sweep: 0.13,
                       roll: -2.82, fan: 1.37, curl: 0.04, flick: -0.18)
        case .fistPump:
            return Arm(raise: 0.62+0.53*pump, push: 0.49, angle: 2.81-0.22*pump, sweep: 0.34,
                       roll: -1.82, fan: 0, curl: 1.51, flick: -0.08)
        case .victory:
            return Arm(raise: 0.84, push: 0.46, angle: 2.79, sweep: 0.55,
                       roll: -2.94, fan: 0.12, curl: 1.42, flick: -0.62)
        }
    }
}

extension CompanionPose {
    mutating func react(to greeting: Greeting) {
        let t = greeting.age
        let focus = Self.pulse(t,0,0.25,1.66,2.23)
        let beat = Self.pulse(t,0.38,0.56,0.79,1.12)
        switch greeting.gesture {
        case .wave: break
        case .nod, .heart:
            let shy = greeting.gesture == .heart
            let close = Self.pulse(t,0.43,0.59,0.76,1.02)
            // A downward glance precedes the nod. Lift the eyes before the head.
            features.y -= (shy ? 0.51 : 0.29)*Self.pulse(t,0.13,0.33,0.52,0.79)
            features.x += shy ? 0.37*beat : 0
            features.z -= 0.32*focus
            features.w *= 1 - 0.73*focus
            dynamics.expression.z *= 1-focus
            blink = blink*(1-focus) + SIMD2<Float>(repeating: max(0.075,close))*focus
        case .highFive:
            features.z = min(1,features.z+0.25*beat)
            features.w = max(features.w,0.86*beat)
        case .fistPump:
            features.w = max(features.w,greeting.pump)
            features.z = min(1,features.z+0.30*greeting.pump)
            blink = simd_max(blink, SIMD2<Float>(repeating: Self.pulse(t,0.97,1.06,1.13,1.26)))
        case .victory:
            blink.x = max(blink.x,Self.pulse(t,0.32,0.49,1.14,1.36))
            dynamics.expression.z = max(dynamics.expression.z,0.9*beat)
        }
        smile = max(smile,greeting.open)
    }
}
