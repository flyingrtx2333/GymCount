import simd
import Foundation

extension CompanionPose {
    // Use a common pivot for both skinning transforms across a crease.
    static func around(_ point: V, _ rotation: M) -> M {
        translation(point) * rotation * translation(-point)
    }

    static func finger(_ digit: CompanionDigit, _ bend: V, _ spread: Float) -> (M,M,M) {
        let root = around(digit.base, z(spread) * x(-bend.x))
        let middle = root * around(digit.along(digit.first),x(-bend.y))
        let end = digit.thumb ? middle : middle * around(digit.along(digit.second),x(-bend.z))
        return (root, middle, end)
    }

    static func pointingIndex(_ press: Float) -> (bend: V, spread: Float) {
        (V(0.55,0.33,0.1) - V(0.045,0.03,0.02)*press, 0.21)
    }

    mutating func openHand(_ s: Float, _ palm: M, curl: Float, fan: Float, time: Float,
                                   press: Float? = nil, victory: Float = 0,
                                   wave: Float = 0, hanging: Float = 0) {
        joints[(s < 0 ? CompanionBone.leftPalm : .rightPalm).rawValue] = palm
        for i in 0..<5 {
            let digit = CompanionDigit(s,i)
            var bend: V
            var spread: Float
            if let press {
                // Index uncurls slightly on contact. The other digits rest
                // against the palm, with a little more flex on the ulnar side.
                if i == 3 {
                    (bend,spread) = Self.pointingIndex(press)
                } else if digit.thumb {
                    bend = V(0.55,0.33,0)
                    spread = 0.80
                } else {
                    let f = Float(2-i)
                    // The longer upper arm approaches the dial more obliquely.
                    let fold: Float = 1.04
                    bend = V(fold,1.16,0.54) + V(0.032,0.03,0.02)*f
                    spread = -0.025*f
                }
            } else {
                let value = max(0,curl + 0.038*sin(time*5.3 - 0.67*Float(i)))
                if digit.thumb {
                    bend = V(0.22+value*0.51,0.10+value*0.34,0)
                    spread = s*(0.59 + 0.31*fan)
                } else {
                    let extended = i == 2 || i == 3 ? victory : 0
                    bend = V(0.51,0.95,0.51)*value*(1.08-0.13*Float(i))*(1-extended)
                    let natural = (Float(i)-1.5)*s*(0.035+0.14*fan)
                    spread = natural*(1-extended) + (i == 2 ? -0.24 : 0.24)*extended
                }
            }
            if wave > 0 || hanging > 0 {
                // The little finger trails the index. Wrist motion peaks
                // before finger extension, then the fingers settle in sequence.
                let ulnar = max(0,Float(3-i)/3)
                let trailing = sin(time*11.5 - 1.45 - 0.94*ulnar)
                if digit.thumb {
                    spread += (s*0.80-spread)*wave - s*0.16*hanging
                    bend += V(0.015,0.045,0)*wave + V(0.025,0.035,0)*hanging
                } else {
                    let opening: Float = character == .feiyu ? 0.079 : 0.061
                    let relaxed = V(0.19,0.32,0.14) + V(0.125,0.275,0.14)*ulnar + V(0.02,0.04,0.02)*sin(time*2.04-0.7*ulnar)
                    let flex = 0.12 + 0.17*ulnar*ulnar + 0.084*trailing
                    let lifted = V(0.52,1,0.48)*flex
                    bend += (lifted-bend)*wave + (relaxed-bend)*hanging
                    let angle = Float(i)-1.5
                    let fanAngle = angle*opening + 0.039*trailing - 0.035*ulnar*ulnar
                    spread += (s*fanAngle-spread)*wave + (s*angle*0.01-spread)*hanging
                }
            }
            let (root,middle,end) = Self.finger(digit,bend,spread)
            joints[digit.root.rawValue] = palm * root
            joints[digit.middle.rawValue] = palm * middle
            if !digit.thumb { joints[digit.end.rawValue] = palm * end }
        }
    }

    // Keep the handle across the palm and the watch on the forearm. A
    // projected axis avoids the 180° spin of a shortest-arc wrist rotation.
    static func grasp(_ wrist: V, direction: V, axis: V) -> M {
        let up = -simd_normalize(direction)
        let normal = safeUnit(simd_cross(axis,up),fallback:[0,0,1])
        let across = simd_cross(up,normal)
        return M(SIMD4(across,0),SIMD4(up,0),SIMD4(normal,0),SIMD4(wrist,1))
    }
}
