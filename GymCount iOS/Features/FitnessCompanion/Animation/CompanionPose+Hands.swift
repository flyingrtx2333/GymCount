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
                                   press: Float? = nil) {
        joints[(s < 0 ? CompanionBone.leftPalm : .rightPalm).rawValue] = palm
        for i in 0..<5 {
            let digit = CompanionDigit(s,i)
            let bend: V
            let spread: Float
            if let press {
                // Index uncurls slightly on contact. The other digits rest
                // against the palm, with a little more flex on the ulnar side.
                if i == 3 {
                    (bend,spread) = Self.pointingIndex(press)
                } else if digit.thumb {
                    bend = V(0.55,0.33,0)
                    spread = character == .xinglan ? 0.80 : 0.62
                } else {
                    let f = Float(2-i)
                    // The longer upper arm approaches the dial more obliquely.
                    let fold: Float = character == .xinglan ? 1.04 : 0.96
                    bend = V(fold,1.16,0.54) + V(0.032,0.03,0.02)*f
                    spread = -0.025*f
                }
            } else {
                let value = max(0,curl + 0.038*sin(time*5.3 - 0.67*Float(i)))
                if digit.thumb {
                    bend = V(0.22+value*0.51,0.10+value*0.34,0)
                    spread = s*(0.59 + 0.31*fan)
                } else {
                    bend = V(0.51,0.95,0.51)*value*(1.08-0.13*Float(i))
                    spread = (Float(i)-1.5)*s*(0.035+0.14*fan)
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
