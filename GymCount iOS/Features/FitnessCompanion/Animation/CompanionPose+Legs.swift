import simd
import Foundation

extension CompanionPose {
    private struct Foot {
        let sole, shoe: M

        init(_ origin: V, toeOut: Float, pitch: Float = 0, heel: Float) {
            sole = translation(origin) * y(toeOut) * x(pitch)
            // Rock the heel about the ball of the foot, keeping the toe box planted.
            shoe = sole * around([0,-7,9],x(heel))
        }

        var ankle: V { apply(shoe,.zero) }

        private static let left = Foot([-9.1,7.2,-0.8], toeOut: -0.29, heel: 0)
        private static let right = Foot([11.7,7.2,2.1], toeOut: 0.29, heel: 0.023)
        static func relaxed(_ s: Float, heel: Float) -> Foot {
            if heel == 0 { return s < 0 ? left : right }
            return s < 0 ? Foot([-9.1,7.2,-0.8],toeOut:-0.29,heel:heel)
                         : Foot([11.7,7.2,2.1],toeOut:0.29,heel:0.023+heel)
        }
    }

    // Both shoes stay planted. Ease into the supporting leg's reach limit so
    // the knees never snap straight during breathing and weight transfers.
    func supportedHeight(_ pelvis: V, rotation: M, heel: Float) -> Float {
        var height = pelvis.y
        let reach = character.thighLength + character.shinLength - 0.11
        let ease: Float = 0.08
        for s: Float in [-1,1] {
            let offset = Self.apply(rotation,[character.hipOffset*s,0,0])
            let ankle = Foot.relaxed(s,heel:heel).ankle - offset
            let d = ankle - pelvis
            let limit = ankle.y + sqrt(max(0,reach*reach - d.x*d.x - d.z*d.z))
            let gap = height - limit
            height -= 0.5*(gap + sqrt(gap*gap + ease*ease))
        }
        return height
    }

    mutating func poseLeg(_ s: Float, _ motion: Motion, turn: Float, weightShift: Float) {
        let tr = Self.translation
        let hip = joints[CompanionBone.hips.rawValue]
        let move = motion.move, t = motion.time, p = motion.progress, mid = motion.mid
        let reach = motion.greeting.arm, air = motion.air
        func bone(_ left: CompanionBone, _ right: CompanionBone) -> Int { (s < 0 ? left : right).rawValue }
        let h = Self.apply(hip,[character.hipOffset*s,0,0])
        var heel: Float = 0
        var ankle = V(10.4*s,7.2,0), shoeAngle: Float = 0
        var kneePole = V(0.17*s,0,1)
        switch move {
        case .idle where motion.relaxedStance: break
        case .idle:
            ankle = s < 0 ? [-9.1,7.2,-3.6] : [11.7,7.2,9]
            heel = s > 0 ? 0.22*reach + 0.028*(1+air) : 0.113*weightShift
        case .crunch, .twist:
            ankle = move == .crunch ? V(14*s,7.2,60) : V(9*s,22,77)
            kneePole = [s*0.04,1,0]
            if move == .twist {
                ankle += [1.18*turn, 1.16*mid + 0.83*s*turn, -0.72*s*turn]
                shoeAngle = -0.71 + 0.081*mid + 0.031*s*turn
            }
        case .rest, .bench:
            ankle = [15.5*s,7.2,move == .bench ? 59 : 41+3*s]
            ankle.y += motion.rest?.flight ?? 0
            kneePole = [s*0.22,1,0.38]
            if move == .rest && s > 0 {
                let grounded = 1-min(1,(motion.rest?.standing ?? 0)*5)
                heel = grounded*(0.18*reach + 0.14*pow(0.5+0.5*sin(t*4.17),2))
            }
        case .squat:
            ankle.x = 24*s
            kneePole.x = (0.34+0.106*mid)*s
        case .split:
            ankle = s < 0 ? [-13,7.2,29] : [13,42.37,-66]
            if s > 0 { kneePole = [0,-1,0.27]; heel = 0.32 + 0.33*p }
        default: break
        }
        let toeOut = s*(move == .idle ? 0.29 : 0.16)
        let shoeSize = M(diagonal:[0.9,1,0.97,1])
        let foot = motion.relaxedStance ? Foot.relaxed(s,heel:motion.social?.heel ?? 0) : Foot(ankle,toeOut:toeOut,pitch:shoeAngle,heel:heel)
        ankle = foot.ankle
        joints[bone(.leftShoe,.rightShoe)] = foot.shoe * shoeSize
        joints[bone(.leftToe,.rightToe)] = foot.sole * shoeSize
        let knee = Self.bend(h,ankle,kneePole,character.thighLength,character.shinLength)
        let leg = Self.link(h,knee,character.thighLength)
        joints[bone(.leftThigh,.rightThigh)] = leg
        let seam = bone(.leftWaist,.rightWaist)
        let turnLeg = simd_quatf(from: V(0,-1,0), to: simd_normalize(knee-h))
        let neutral = simd_quatf(hip)
        for i in 0..<3 {
            joints[seam+i] = tr(h) * M(simd_slerp(neutral, turnLeg, Float(i)*0.25))
        }
        joints[bone(.leftCalf,.rightCalf)] = Self.link(knee,ankle,character.shinLength)
        hinge(s < 0 ? .leftKneeTop : .rightKneeTop,
              joints[bone(.leftThigh,.rightThigh)], joints[bone(.leftCalf,.rightCalf)])
    }
}
