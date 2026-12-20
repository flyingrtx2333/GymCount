import simd
import Foundation

extension CompanionPose {
    static func translation(_ p: V) -> M {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(p,1)
        return m
    }
    static func x(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[1,0,0])) }
    static func y(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[0,1,0])) }
    static func z(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[0,0,1])) }
    static func apply(_ m: M, _ p: V) -> V {
        let q = m * SIMD4(p,1)
        return V(q.x,q.y,q.z)
    }
    static func safeUnit(_ vector: V, fallback: V) -> V {
        let l = simd_length(vector)
        return l > 0.00001 ? vector/l : fallback
    }

    // Two-link inverse kinematics. Fixed endpoints are soles, the bench and the bar.
    static func bend(_ a: V, _ b: V, _ pole: V, _ upper: Float, _ lower: Float) -> V {
        let delta = b-a
        let length = min(upper+lower, max(0.001,simd_length(delta)))
        let along = safeUnit(delta, fallback: [0,-1,0])
        let normal = safeUnit(pole - simd_dot(pole,along)*along, fallback: [0,0,1])
        let d = (upper*upper - lower*lower + length*length)/(2*length)
        return a + along*d + normal*sqrt(max(0,upper*upper - d*d))
    }

    static func link(_ a: V, _ b: V, _ length: Float) -> M {
        let axis = safeUnit(b-a,fallback:[0,-1,0])
        var m = M(simd_quatf(from: [0,-1,0] as V, to: axis))
        m.columns.1 *= simd_distance(a,b)/length
        m.columns.3 = SIMD4(a,1)
        return m
    }

    // Carry one cross section through the bend without introducing a twist
    // when the wrist turns up. Keep attachment points on the original bones.
    mutating func hinge(_ first: CompanionBone, _ upper: M, _ lower: M) {
        let u = V(upper.columns.1.x, upper.columns.1.y, upper.columns.1.z)
        let v = V(lower.columns.1.x, lower.columns.1.y, lower.columns.1.z)
        let bend = simd_quatf(from: simd_normalize(u), to: simd_normalize(v))
        let base = first.rawValue
        let straight = simd_quatf(angle: 0, axis: [0,0,1])
        // All sections rotate about one pivot. Keep the skin's midpoint
        // full across the bend without changing wrist or ankle locations.
        let flex = max(0,1-bend.real*bend.real)
        for (i, weight): (Int, Float) in [Float(0),0.5,1,1].enumerated() {
            var frame = M(simd_slerp(straight, bend, weight)) * upper
            frame.columns.3 = lower.columns.3
            if i == 1 {
                frame.columns.0 *= 1 + 0.075*flex
                frame.columns.2 *= 1 + 0.045*flex
            }
            if i == 3 { frame.columns.1 = lower.columns.1 }
            joints[base+i] = frame
        }
    }

    static func pulse(_ t: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
        func ramp(_ f: Float) -> Float {
            let u = min(1,max(f,0))
            return u*u*(3-2*u)
        }
        return ramp((t-a)/(b-a))*(1-ramp((t-c)/(d-c)))
    }
}
