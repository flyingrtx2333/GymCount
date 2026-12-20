import Foundation
import simd

/// One simulation per visible surface. Tracer positions are world-space centimetres.
/// Rotating the camera never applies a force, and the shared renderer owns no history.
struct CompanionDynamics {
    typealias V = SIMD3<Float>
    typealias M = simd_float4x4
    typealias F = SIMD4<Float>

    // Kept in sync with Metal. Soft parts use xyz offsets and w for flex.
    // Feiyu's hoops and zipper tab use rigid rotations about their hinges.
    struct Deformation {
        var fall = F.zero, ends = F.zero
        var leftLock = F.zero, rightLock = F.zero
        var leftCurl = F.zero, rightCurl = F.zero
        var leftFold = F.zero, leftHem = F.zero
        var rightFold = F.zero, rightHem = F.zero
        var leftSleeve = F.zero, rightSleeve = F.zero
        var mantle = F.zero
        var tips = F.zero, hairpin = F.zero, tab = F.zero
        var leftCharm = F.zero, rightCharm = F.zero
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
    private var leftSleeve = Spring(), rightSleeve = Spring()
    private var tips = Spring(), hairpin = Spring(), tab = Spring()
    private var leftCharm = Spring(), rightCharm = Spring()
    private var character: CompanionCharacter?
    private var move: CompanionPose.Move?
    private var last: TimeInterval?

    mutating func apply(to pose: inout CompanionPose, at time: TimeInterval?) {
        let expression = pose.dynamics.expression
        var result = Deformation()
        result.expression = expression
        guard let time else {
            last = nil
            pose.dynamics = result
            return
        }
        let gap = time - (last ?? time)
        let continuous = character == pose.character && move == pose.move && gap > 0 && gap <= 0.12
        let dt: Float = continuous ? Float(gap) : 0
        character = pose.character
        last = time
        move = pose.move
        // Sample the same shoulder frames for either outfit. The elastic
        // cuff on Xinglan's sleeve holds the end in place, so its free
        // section is shorter than the loose sleeve of the tracksuit.
        let ribs = pose.joints[CompanionBone.jacket.rawValue]
        let puff = pose.character == .xinglan
        for side: Float in [-1,1] {
            let left = side < 0
            let arm = pose.joints[(left ? CompanionBone.leftArm : .rightArm).rawValue]
            var cuff = left ? leftSleeve : rightSleeve
            var sleeve = cuff.bend(arm, root: [side*5,0,0], end: [side*5,puff ? -8 : -14,0],
                                   frequency: puff ? 24 : 28, damping: 0.69,
                                   gravity: puff ? 0.12 : 0.07, limit: puff ? 0.96 : 1.15, dt: dt)
            let raised = Self.lift(arm, ribs)
            // Axial sag opposes the pull at shoulder height. Keep the
            // seam visibly gathered while a raised arm is held still.
            sleeve.w = 0.32*sleeve.w + 0.78*raised
            if left {
                leftSleeve = cuff
                result.leftSleeve = sleeve
            } else {
                rightSleeve = cuff
                result.rightSleeve = sleeve
            }
        }
        if pose.character == .feiyu {
            trackSuit(pose.joints, dt: dt, result: &result)
            pose.dynamics = result
            return
        }
        let tail = pose.joints[CompanionBone.bun.rawValue]
        let head = pose.joints[CompanionBone.head.rawValue]
        let hips = pose.joints[CompanionBone.hips.rawValue]
        let belt = pose.joints[CompanionBone.lumbar.rawValue]
        result.mantle = mantle.bend(ribs, root: [-8,38,8], end: [7,31,12], frequency: 17,
                                    damping: 0.62, gravity: 0.23, limit: 1.94, dt: dt)
        result.tab = tab.bend(ribs, root: [7,31,12], end: [16,24,11], parent: result.mantle.xyz,
                              frequency: 12.7, damping: 0.56, gravity: 0.34, limit: 2.3, dt: dt)
        // The clasp follows the left clavicle, the opposite free corner
        // lifts with the right arm and settles after the arm stops.
        result.mantle.w = 0.42*result.mantle.w + max(0,result.rightSleeve.w)
        // Three progressively softer links. Only the outer curls travel the
        // full last arc, so the lock settles from the tie towards the ends.
        let knot = V(-10,-10,-8), bend = V(-18,-24,-7), lower = V(-19,-36,-6)
        result.fall = fall.bend(tail, root: knot, end: bend, frequency: 15.8, damping: 0.58,
                                gravity: 0.42, limit: 4.5, dt: dt)
        // Keep the inner edge of the fall clear of the ear.
        result.fall.x = min(1.45,result.fall.x)
        result.ends = ends.bend(tail, root: bend, end: lower, parent: result.fall.xyz,
                                frequency: 11.6, damping: 0.51, gravity: 0.62, limit: 5.7, dt: dt)
        result.ends.x = min(2.7,result.ends.x)
        result.tips = tips.bend(tail, root: lower, end: [-18,-46,-4], parent: result.ends.xyz,
                                frequency: 9.1, damping: 0.53, gravity: 0.75, limit: 4.2, dt: dt)
        result.tips.x = min(3.6,result.tips.x)
        result.hairpin = hairpin.bend(head, root: [-11,25,10], end: [-15,6,0],
                                      frequency: 13.6, damping: 0.5, gravity: 0.5, limit: 3.4, dt: dt)
        result.hairpin.x = min(0.76,result.hairpin.x)
        for side: Float in [-1,1] {
            let left = side < 0
            var lock = left ? leftLock : rightLock
            var curl = left ? leftCurl : rightCurl
            var fold = left ? leftFold : rightFold
            var hem = left ? leftHem : rightHem
            var chain = left ? leftCharm : rightCharm
            let loop = chain.bend(belt, root: [side*5,9,8], end: [side*5,6.5,9.8],
                                  frequency: 21, damping: 0.46, gravity: 0.78, limit: 1.26, dt: dt)
            let strand = lock.bend(head, root: [side*8.1,15.14,1.24], end: [side*5.1,-5.64,5.74],
                                   frequency: 18+side, damping: 0.51, gravity: 0.37, limit: 2.8, dt: dt)
            // The inner temple lock ends above the collar. Its second
            // spring moves more quickly than the longer outside curl.
            let tip = curl.bend(head, root: [side*8.7,14.12,0.82], end: [side*4.11,-1.98,4.37],
                                frequency: 22+side, damping: 0.56, gravity: 0.29, limit: 1.93, dt: dt)
            // The sash follows the lower spine. Transfer its travel (including
            // a seated shift of weight) without rotating the hem with the torso.
            let waist = V(side*10,8.5,-6), pleat = V(side*14,-13,-10)
            let travel = CompanionPose.apply(belt,waist) - CompanionPose.apply(hips,waist)
            let local = (simd_transpose(hips) * F(travel,0)).xyz
            let pull = local * (0.52 / sqrt(1 + simd_length_squared(local)/16))
            let middle = fold.bend(hips, root: waist, end: pleat, parent: pull, frequency: 13+side*0.45,
                                   damping: 0.61, gravity: 0.72, limit: 6, dt: dt)
            var edge = hem.bend(hips, root: pleat, end: [side*15,-36,-10], parent: middle.xyz,
                                frequency: 8.3+side*0.38, damping: 0.51, gravity: 1, limit: 9, dt: dt)
            // Open the pleat locally where the leg lifts. The back seam
            // remains free to fall even when both thighs are horizontal.
            let thigh = pose.joints[(left ? CompanionBone.leftThigh : .rightThigh).rawValue]
            let lift = Self.lift(thigh,hips)
            edge.x += side*1.48*lift
            edge.y += 0.6*lift
            edge.w += 1.12*lift
            if left {
                leftCharm = chain; result.leftCharm = loop
                leftLock = lock; leftCurl = curl; leftFold = fold; leftHem = hem
                result.leftLock = strand; result.leftCurl = tip
                result.leftFold = middle; result.leftHem = edge
            } else {
                rightCharm = chain; result.rightCharm = loop
                rightLock = lock; rightCurl = curl; rightFold = fold; rightHem = hem
                result.rightLock = strand; result.rightCurl = tip
                result.rightFold = middle; result.rightHem = edge
            }
        }
        pose.dynamics = result
    }

    private static func lift(_ limb: M, _ body: M) -> Float {
        max(0,min(1,1-simd_dot(limb.columns.1.xyz,body.columns.1.xyz)))
    }

    // Constrain the free end to the outside of the cheek or collar and
    // rotate the whole piece, including its inlay, without stretching it.
    private static func hinge(_ axis: V, _ offset: V, outward: V) -> F {
        let displacement = offset - outward * min(0,simd_dot(offset,outward))
        return simd_quatf(from: simd_normalize(axis), to: simd_normalize(axis+displacement)).vector
    }

    // The outer nape follows the shorter layers. The tuft and the feather
    // ornament have independent roots, stiffness and recovery times.
    private mutating func trackSuit(_ joints: [M], dt: Float, result: inout Deformation) {
        let head = joints[CompanionBone.head.rawValue]
        let waist = joints[CompanionBone.lumbar.rawValue]
        let ribs = joints[CompanionBone.jacket.rawValue]
        let hips = joints[CompanionBone.hips.rawValue]
        result.ends = ends.bend(head, root: [1,26.53,2], end: [-5.3,30.38,1],
                                frequency: 13.3, damping: 0.45, gravity: 0.21, limit: 2.45, dt: dt)
        let pin = CompanionBone.featherPin
        result.hairpin = hairpin.bend(head, root: pin, end: pin + V(-5,4,-3),
                                      frequency: 28, damping: 0.55, gravity: 0.09, limit: 0.69, dt: dt)
        let slider = CompanionBone.zipperHinge, axis = V(0,-3.46,0.82)
        let pull = tab.bend(ribs, root: slider, end: slider+axis, frequency: 20,
                            damping: 0.46, gravity: 0.88, limit: 1.78, dt: dt)
        result.tab = Self.hinge(axis,pull.xyz,outward: [0,0,1])
        for s: Float in [-1,1] {
            let left = s < 0
            let arm = joints[(left ? CompanionBone.leftArm : .rightArm).rawValue]
            var nape = left ? leftLock : rightLock
            var fringe = left ? leftCurl : rightCurl
            var edge = left ? leftHem : rightHem
            var hoop = left ? leftCharm : rightCharm
            let stud = CompanionBone.hoopHinge * V(s,1,1), drop = V(0,-2.44,0)
            let swing = hoop.bend(head, root: stud, end: stud+drop, frequency: 21.5,
                                  damping: 0.39, gravity: 0.95, limit: 1.49, dt: dt)
            let rotation = Self.hinge(drop,swing.xyz,outward: [s,0,0])
            let back = nape.bend(head, root: [s*6,15,-8], end: [s*8,2.5,-9],
                                 frequency: 15.1+s, damping: 0.49, gravity: 0.24, limit: 2.6, dt: dt)
            let front = fringe.bend(head, root: [s*6,21,6], end: [s*9,10.4,6.5],
                                    frequency: 22+s, damping: 0.58, gravity: 0.16, limit: 1.65, dt: dt)
            var hem = edge.bend(waist, root: [s*10,19,0], end: [s*14,5.3,0],
                                frequency: 17.2, damping: 0.59, gravity: 0.16, limit: 1.95, dt: dt)
            // Keep the inertial offsets in xyz. Fold tension also depends
            // on how far the shoulder has lifted the fabric on this side.
            let raised = Self.lift(arm, ribs)
            let seam = simd_distance(arm.columns.3.xyz,CompanionPose.apply(hips,[s*13,6,0]))
            hem.w = 0.47*hem.w + max(-0.65,min(1,(seam-32.7)*0.15 + raised*0.24))
            if left {
                leftCharm = hoop; result.leftCharm = rotation
                leftLock = nape; leftCurl = fringe; leftHem = edge
                result.leftLock = back; result.leftCurl = front
                result.leftHem = hem
            } else {
                rightCharm = hoop; result.rightCharm = rotation
                rightLock = nape; rightCurl = fringe; rightHem = edge
                result.rightLock = back; result.rightCurl = front
                result.rightHem = hem
            }
        }
        let nape = (result.leftLock.xyz + result.rightLock.xyz)*0.5
        result.tips = tips.bend(head, root: [0,9,-12], end: [0,2,-13], parent: nape,
                                frequency: 12.4, damping: 0.53, gravity: 0.36, limit: 1.6, dt: dt)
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
