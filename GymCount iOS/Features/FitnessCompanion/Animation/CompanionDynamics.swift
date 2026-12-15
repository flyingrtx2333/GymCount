import Foundation
import simd

/// One simulation per visible surface. Tracer positions are world-space centimetres.
/// Rotating the camera never applies a force, and the shared renderer owns no history.
struct CompanionDynamics {
    typealias V = SIMD3<Float>
    typealias M = simd_float4x4
    typealias F = SIMD4<Float>

    // Kept in sync with the Metal Deformation struct. xyz are rest-space offsets,
    // w carries the flex of the outer strands and cloth folds.
    struct Deformation {
        var fall = F.zero, ends = F.zero
        var leftLock = F.zero, rightLock = F.zero
        var leftCurl = F.zero, rightCurl = F.zero
        var leftFold = F.zero, leftHem = F.zero
        var rightFold = F.zero, rightHem = F.zero
        var mantle = F.zero
        var expression = F.zero // cheek lift, lip rounding, asymmetry, concentration
        var viewAxis = F.zero // camera axis in head space
        var turn = F.zero // side, three-quarter sweep, profile, clearance over far eye

        // Only the transient copy for a draw receives view correctives.
        // These offsets never feed back into the springs or bone transforms.

        mutating func orient(_ facing: M) {
            let scale = max(0.0001, simd_length(facing.columns.0))
            let lateral = -facing.columns.0.z / scale
            let forward = facing.columns.2.z / scale
            func smooth(_ value: Float) -> Float {
                let t = min(1, max(0, value))
                return t*t*(3-2*t)
            }
            viewAxis = F(-lateral, facing.columns.1.z / scale, forward, 0)
            let side = abs(lateral)
            let sweep = smooth(side/0.48) * smooth((forward-0.517)/0.37)
            let profile = smooth((side-0.69)/0.31) * smooth((forward+0.46)/0.37)
            // Lift the points at intermediate angles to clear the far iris.
            let clearance = smooth((side-0.46)/0.257) * smooth((0.939-side)/0.199) * smooth(forward/0.33)
            turn = [lateral < 0 ? -1 : 1, sweep, profile, clearance]
        }
    }

    private struct Spring {
        var target = V.zero, point = V.zero, velocity = V.zero

        // Interpolate the moving anchor over substeps. A tether projects the
        // free displacement onto an arc, preserving length through a reversal.
        mutating func bend(_ frame: M, root: V, end: V, parent: V = .zero,
                           frequency: Float, damping: Float, gravity: Float,
                           limit: Float, dt: Float) -> F {
            let axis = end - root
            let length = simd_length(axis)
            let scale = simd_length(frame.columns.1)
            let destination = CompanionPose.apply(frame, end + parent)
            let down = V(-frame.columns.0.y,-frame.columns.1.y,-frame.columns.2.y) / scale
            let weight = (down + V(0,1,0)) * (gravity * length)
            let goal = destination + CompanionPose.applyDirection(frame, weight)
            if dt == 0 {
                point = goal
                velocity = .zero
            } else {
                let count = Int(ceil(dt * 120))
                let h = dt / Float(count)
                let step = (goal - target) / Float(count)
                for i in 0..<count {
                    let error = target + step * (Float(i) + 0.5) - point
                    velocity += (error * (frequency * frequency) - velocity * (2*damping*frequency)) * h
                    point += velocity * h
                }
            }
            target = goal
            let lag = point - destination
            let local = V(simd_dot(frame.columns.0.xyz,lag),simd_dot(frame.columns.1.xyz,lag),
                          simd_dot(frame.columns.2.xyz,lag)) / (scale*scale)
            // A tracking jump may move the character by a whole stride. Bound
            // both the visible angle and the energy carried to the next frame.
            let radius = simd_length(local)
            if radius > 2 * limit {
                point = destination + lag * (2 * limit / radius)
                velocity *= (2 * limit / radius)
            }
            let deflection = local * (limit / sqrt(limit*limit + radius*radius))
            let arc = simd_normalize(axis + deflection) * length - axis
            return F(parent + arc, simd_dot(deflection,axis) / length)
        }
    }

    private var fall = Spring(), ends = Spring(), mantle = Spring()
    private var leftLock = Spring(), rightLock = Spring()
    private var leftCurl = Spring(), rightCurl = Spring()
    private var leftFold = Spring(), leftHem = Spring()
    private var rightFold = Spring(), rightHem = Spring()
    private var move: CompanionPose.Move?
    private var last: TimeInterval?

    mutating func apply(to pose: inout CompanionPose, at time: TimeInterval?) {
        let expression = pose.dynamics.expression
        var result = Deformation()
        result.expression = expression
        guard pose.character == .xinglan, let time else {
            last = nil
            pose.dynamics = result
            return
        }
        let gap = time - (last ?? time)
        let dt: Float = move == pose.move && gap > 0 && gap <= 0.12 ? Float(gap) : 0
        last = time
        move = pose.move
        let tail = pose.joints[CompanionBone.bun.rawValue]
        let head = pose.joints[CompanionBone.head.rawValue]
        let hips = pose.joints[CompanionBone.hips.rawValue]
        result.mantle = mantle.bend(pose.joints[CompanionBone.jacket.rawValue],
                                    root: [7,38,7], end: [15,24,11], frequency: 18,
                                    damping: 0.61, gravity: 0.27, limit: 2.35, dt: dt)
        let knot = V(-10,-10,-8), bend = V(-18,-25,-7)
        result.fall = fall.bend(tail, root: knot, end: bend, frequency: 15, damping: 0.53,
                                gravity: 0.38, limit: 4.8, dt: dt)
        // Keep the inner edge of the fall clear of the ear.
        result.fall.x = min(1.45,result.fall.x)
        result.ends = ends.bend(tail, root: bend, end: [-18,-43,-4], parent: result.fall.xyz,
                                frequency: 11.2, damping: 0.47, gravity: 0.55, limit: 7.1, dt: dt)
        result.ends.x = min(3.1,result.ends.x)
        for side: Float in [-1,1] {
            let left = side < 0
            var lock = left ? leftLock : rightLock
            var curl = left ? leftCurl : rightCurl
            var fold = left ? leftFold : rightFold
            var hem = left ? leftHem : rightHem
            let strand = lock.bend(head, root: [side*8.1,15.14,1.24], end: [side*5.1,-5.64,5.74],
                                   frequency: 18+side, damping: 0.51, gravity: 0.37, limit: 2.8, dt: dt)
            // The inner temple lock ends above the collar. Its second
            // spring moves more quickly than the longer outside curl.
            let tip = curl.bend(head, root: [side*8.7,14.12,0.82], end: [side*4.11,-1.98,4.37],
                                frequency: 22+side, damping: 0.56, gravity: 0.29, limit: 1.93, dt: dt)
            let waist = V(side*10,8,-6), pleat = V(side*17,-13,-13)
            let middle = fold.bend(hips, root: waist, end: pleat, frequency: 14+side*0.45,
                                   damping: 0.6, gravity: 0.39, limit: 5.6, dt: dt)
            let edge = hem.bend(hips, root: pleat, end: [side*23,-36,-17], parent: middle.xyz,
                                frequency: 9.4+side*0.38, damping: 0.5, gravity: 0.64, limit: 9, dt: dt)
            if left {
                leftLock = lock; leftCurl = curl; leftFold = fold; leftHem = hem
                result.leftLock = strand; result.leftCurl = tip
                result.leftFold = middle; result.leftHem = edge
            } else {
                rightLock = lock; rightCurl = curl; rightFold = fold; rightHem = hem
                result.rightLock = strand; result.rightCurl = tip
                result.rightFold = middle; result.rightHem = edge
            }
        }
        pose.dynamics = result
    }
}

private extension SIMD4 where Scalar == Float {
    var xyz: SIMD3<Float> { [x,y,z] }
}

private extension CompanionPose {
    static func applyDirection(_ m: M, _ v: V) -> V {
        (m * SIMD4(v,0)).xyz
    }
}
