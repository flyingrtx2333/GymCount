import simd
import Foundation

extension CompanionPose {
    mutating func poseLeg(_ s: Float, _ motion: Motion, turn: Float, weightShift: Float) {
        let tr = Self.translation, rx = Self.x, ry = Self.y
        let hip = joints[CompanionBone.hips.rawValue]
        let move = motion.move, t = motion.time, p = motion.progress, mid = motion.mid
        let reach = motion.greeting.arm, air = motion.air
        func bone(_ left: CompanionBone, _ right: CompanionBone) -> Int { (s < 0 ? left : right).rawValue }
        let h = Self.apply(hip,[character.hipOffset*s,0,0])
        let star = character == .xinglan
        var heel: Float = 0
        var ankle = V((star ? 10.4 : 15)*s,7.2,0), shoeAngle: Float = 0
        var kneePole = V(0.17*s,0,1)
        switch move {
        case .idle:
            ankle = star ? (s < 0 ? [-9.1,7.2,-3.6] : [11.7,7.2,9])
                         : (s < 0 ? [-12.1,7.2,-4.0] : [17,7.2,10.5])
            heel = s > 0 ? 0.22*reach + 0.028*(1+air) : 0.113*weightShift
        case .crunch, .twist:
            ankle = move == .crunch ? V(14*s,7.2,49) : V(9*s,22,63)
            if star { ankle.z += move == .crunch ? 11 : 14 }
            kneePole = [s*0.04,1,0]
            if move == .twist {
                ankle += [1.18*turn, 1.16*mid + 0.83*s*turn, -0.72*s*turn]
                shoeAngle = -0.71 + 0.081*mid + 0.031*s*turn
            }
        case .rest, .bench:
            ankle = star ? [15.5*s,7.2, move == .bench ? 59 : 41+3*s]
                         : [21*s,7.2, move == .bench ? 52 : 32+3*s]
            kneePole = [s*0.22,1,0.38]
            if move == .rest && s > 0 {
                heel = 0.18*reach + 0.14*pow(0.5+0.5*sin(t*4.17),2)
            }
        case .squat:
            ankle.x = 24*s
            kneePole.x = (0.34+0.106*mid)*s
        case .split:
            ankle = s < 0 ? [-13,7.2,star ? 29 : 27] : [13,42.37,star ? -66 : -60]
            if s > 0 { kneePole = [0,-1,0.27]; heel = 0.32 + 0.33*p }
        default: break
        }
        let toeOut = s*(move == .idle ? 0.29 : 0.16)
        let shoeSize = star ? M(diagonal:[0.9,1,0.97,1]) : M(diagonal:[1.25,1,1.12,1])
        let sole = tr(ankle) * ry(toeOut) * rx(shoeAngle)
        // Rock the heel about the ball of the foot, keeping the toe box planted.
        let shoe = sole * Self.around([0,-7,9],rx(heel))
        ankle = Self.apply(shoe,.zero)
        joints[bone(.leftShoe,.rightShoe)] = shoe * shoeSize
        joints[bone(.leftToe,.rightToe)] = sole * shoeSize
        let knee = Self.bend(h,ankle,kneePole,character.thighLength,character.shinLength)
        let leg = Self.link(h,knee,character.thighLength)
        joints[bone(.leftThigh,.rightThigh)] = leg
        let seam = bone(.leftWaist,.rightWaist)
        let turnLeg = simd_quatf(from: V(0,-1,0), to: simd_normalize(knee-h))
        let neutral = simd_quatf(hip)
        for i in 0..<4 {
            joints[seam+i] = tr(h) * M(simd_slerp(neutral, turnLeg, Float(i)*0.25))
        }
        joints[bone(.leftCalf,.rightCalf)] = Self.link(knee,ankle,character.shinLength)
        hinge(s < 0 ? .leftKneeTop : .rightKneeTop,
              joints[bone(.leftThigh,.rightThigh)], joints[bone(.leftCalf,.rightCalf)])
    }
}
