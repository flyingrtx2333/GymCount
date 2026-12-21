import simd
import Foundation

extension CompanionPose {
    mutating func poseArm(_ s: Float, _ motion: Motion, lean: Float, shrug: Float,
                                  advance: Float, bar: V, portrait: Portrait) {
        func bone(_ left: CompanionBone, _ right: CompanionBone) -> Int { (s < 0 ? left : right).rawValue }
        let tr = Self.translation, rx = Self.x, ry = Self.y, rz = Self.z
        let armLength = character.upperArmLength
        let move = motion.move, t = motion.time, p = motion.progress, mid = motion.mid
        let greeting = motion.greeting, reach = greeting.arm, glance = motion.glance
        let drive = motion.drive, air = motion.air
        let body = joints[CompanionBone.jacket.rawValue]
        let waist = joints[CompanionBone.lumbar.rawValue]
        let head = joints[CompanionBone.head.rawValue]
        let raise = shrug + (s > 0 ? 2.41*reach : -0.71*reach)
        let forward = advance + (s > 0 ? 1.4*reach : 0)
        let radius = character.shoulderOffset
        let collar = body * Self.around([0,37,0],rz(s*raise/radius) * ry(-s*forward/radius))
        joints[bone(.leftClavicle,.rightClavicle)] = collar
        let shoulder = Self.apply(collar,[radius*s,37,0])
        var wrist: V, elbow: V
        var palm: M?
        var touch: Float?
        var watch: M?
        var gripAxis: V?
        var gripDirection: V?
        var curl: Float = 0.43, fan: Float = 0.01
        switch move {
        case .idle where portrait == .goal:
            if s < 0 {
                wrist = Self.apply(body,[0.3,28.4+air*0.38,31.4])
                elbow = Self.bend(shoulder,wrist,[-0.74,-0.96,0.25],armLength,25)
                let reading = Self.grasp(elbow,direction:wrist-elbow,axis:[0,-1,-0.6])
                watch = reading
                palm = tr(wrist) * M(simd_quatf(reading)) * ry(1.52) * rx(-0.23)
                curl = 0.43
            } else {
                let reading = joints[CompanionBone.leftForearm.rawValue]
                let press = max(Self.pulse(t,0.23,0.57,0.64,1),Self.pulse(t,3.9,4.25,4.34,4.75),
                                Self.pulse(motion.editAge,0.16,0.52,0.63,1))
                // Solve from the pad to the wrist, then from the wrist to the
                // elbow. Use the actual curled finger, including its last joint.
                let axis = V(0,0.49,-1)
                let direction = V(-1,-0.19-0.11*press,0.42)
                let point = Self.grasp(.zero,direction:direction,axis:axis)
                let index = CompanionDigit(s,3)
                let (bend,spread) = Self.pointingIndex(press)
                let tip = Self.finger(index,bend,spread).2
                let offset = Self.apply(point * tip,index.pad)
                let gap = index.padRadius + 3.4*(1-press)
                let pad = Self.apply(reading,CompanionBone.dial - V(gap,0,0))
                wrist = pad - offset
                elbow = Self.bend(shoulder,wrist,[1,-0.12,-0.13],armLength,25)
                palm = tr(wrist) * point
                touch = press
            }
        case .idle where portrait == .writing:
            let pen = joints[CompanionBone.pen.rawValue], board = joints[CompanionBone.clipboard.rawValue]
            let grip = s < 0 ? Self.apply(pen,[0,7,0]) : Self.apply(board,[13,-2,0])
            let direction = simd_normalize(V(-s,0.19,0.58))
            wrist = grip - 3*direction
            elbow = Self.bend(shoulder,wrist,[s*0.72,-1,-0.34],armLength,25)
            gripDirection = direction
            let axis = (s < 0 ? pen : board).columns.1
            gripAxis = V(axis.x,axis.y,axis.z)
        case .bench:
            wrist = bar + V(s*29,-3,0)
            elbow = Self.bend(shoulder,wrist,[s,-1,0.52],armLength,25)
            gripAxis = [1,0,0]
            gripDirection = [0,1,0]
        case .press:
            let width = 23.9 - 5.35*p + 2.02*mid
            let extensionHeight = 37.6 + (armLength-25)
            wrist = shoulder + V(s*width,8+extensionHeight*p,6.7-4*p+1.16*mid)
            elbow = Self.bend(shoulder,wrist,[s,-0.62,-0.57+0.28*p],armLength,25)
            gripAxis = [1,0,s*(0.26-0.18*p)]
            gripDirection = simd_normalize(wrist-elbow) + [0,1.64,0]
        case .curl, .hammer:
            // Tuck the elbows on the way up. Only the regular curl
            // supinates the forearm as the weights clear the thighs.
            let a = 0.29 + 2.09*p
            let tuck: Float = 5.3 - 2.15*mid
            let forward = 0.93 + 4.76*p*p - 1.2*mid + 0.63*drive
            elbow = shoulder + armLength*simd_normalize(V(s*tuck,-24,forward))
            let out = s*(0.126 - 0.27*p + 0.013*drive)
            wrist = elbow + 25*simd_normalize(V(out,-cos(a),sin(a)))
            let roll = move == .hammer ? 1.49-0.072*p : 0.98*(1-p)*(1-p)+0.04
            gripAxis = [cos(roll),s*sin(a)*sin(roll),s*cos(a)*sin(roll)]
        case .lateral, .front:
            let lateral = move == .lateral
            let a = 0.139 + (lateral ? 1.415 : 1.31)*p
            let path: V = lateral ? [s*0.988,0,0.155] : [s*0.084,0,0.996]
            let upper = path*sin(a) + V(s*(lateral ? 0 : 0.208*(1-p)), -cos(a),0)
            elbow = shoulder + armLength*simd_normalize(upper)
            let follow = a + (lateral ? -0.079 : 0.14) - 0.063*mid*drive
            let bend: V = lateral ? [0,-cos(follow),0.176+0.093*mid] : [s*(0.16-0.32*p),-cos(follow),0]
            wrist = elbow + 25*simd_normalize(path*sin(follow)+bend)
            gripAxis = lateral ? V(0.21,0.056*s,-s) : V(1,0.11*s,s*(0.55-0.52*p))
        case .squat:
            let weight = body * tr([0,27.6+1.04*p,25.3+1.43*mid]) * rx(-lean*0.76)
            wrist = Self.apply(weight,[s*5.2,1.76,-1.54])
            elbow = Self.bend(shoulder,wrist,[s*(0.45+0.26*p),-1,-0.21],armLength,25)
            if s < 0 { joints[CompanionBone.leftBell.rawValue] = weight * rz(.pi/2) }
        case .crunch:
            wrist = Self.apply(head,[s*23.3,6,5.3])
            let pole = Self.apply(body,[s*(1.2-0.51*p),-0.36,0.77+0.4*p]) - Self.apply(body,.zero)
            elbow = Self.bend(shoulder,wrist,pole,armLength,25)
            let scale = 1 / character.headScale
            let rotation = head * M(diagonal: [scale,scale,scale,1])
            var hand = rotation * rz(.pi + s*0.31) * ry(1.39*s)
            hand.columns.3 = SIMD4(wrist,1)
            palm = hand
            curl = 0.24
        case .twist, .split:
            let hands: V = move == .twist
                ? [s*4.12+1.6*drive,16+7.1*mid,36+3.46*mid]
                : [s*4.28,30+2.19*p,23.4+2.16*mid]
            wrist = Self.apply(body,hands)
            let pole = Self.apply(body,[s*0.56,-1,-0.32]) - Self.apply(body,.zero)
            elbow = Self.bend(shoulder,wrist,pole,armLength,25)
        case .idle, .rest:
            if s < 0 {
                // Turn the watch towards the face before lowering the arm.
                let hip: V = [-18.2,7.7,5.1]
                let start: V
                let relaxed: M
                if motion.relaxedStance {
                    // As the torso turns to wave, the other hand needs to
                    // pass outside the planted leg rather than follow the hip.
                    let space = 1.83*reach + 1.02*greeting.prepare + 0.94*greeting.settle
                    start = shoulder + V(-7.08-space,-52.71+0.15*space,5.25)
                    relaxed = rz(-0.081+0.024*air) * ry(0.88+0.04*air) * rx(-0.08)
                } else if move == .idle {
                    start = Self.apply(waist,hip)
                    relaxed = rz(0.36+0.056*air) * ry(1.01) * rx(0.17)
                } else {
                    start = [-20.8,motion.rest == nil ? 55.46 : 60.2,25.5]
                    relaxed = rx(-1.38+0.052*air) * ry(2.5)
                }
                let target = Self.apply(body,[1.7,31.2,32.1])
                let arc: V = motion.relaxedStance ? [-11,0,16] : [0,0,9.58]
                wrist = start + (target-start)*glance + arc*glance*(1-glance)
                var pole = motion.relaxedStance
                    ? V(-0.33,-0.22,-0.86) + glance*V(-0.08,-0.78,1)
                    : V(-1+0.54*glance,-0.51-0.49*glance,-0.37+0.51*glance)
                // As she reaches forward, tuck the supporting elbow beside
                // the ribs. Keep the watch hand planted on the same knee.
                if let rest = motion.rest, rest.action == .invite {
                    pole += V(0.77,-0.42,-0.16)*rest.closeUp
                }
                elbow = Self.bend(shoulder,wrist,pole,armLength,25)
                let up = Self.grasp(elbow,direction:wrist-elbow,axis:[0,-1,0.22])
                watch = up
                let reading = simd_quatf(up * ry(1.47) * rx(-0.27))
                // The palm can turn past 180° between the hip and the
                // watch. Interpolate through an inward-facing wrist so
                // that the short arc cannot switch sides halfway up.
                var from = simd_quatf(relaxed)
                var to = reading
                if move == .idle {
                    let midway = simd_quatf(rz(1.12) * ry(-0.69) * rx(-0.53))
                    from = simd_slerp(from,midway,glance)
                    to = simd_slerp(midway,to,glance)
                }
                palm = tr(wrist) * M(simd_slerp(from,to,glance))
                let loose: Float = motion.relaxedStance ? 0.54 + 0.025*air : 0.26
                curl = loose + (0.74-loose)*glance
            } else {
                let sitting = move == .rest
                let lift = greeting.wave
                // Keep the wrist near the thigh with a soft elbow. Fade to
                // the original greeting as the arm leads the hand upward.
                let recovery = 0.03*greeting.prepare + 0.022*greeting.settle
                let clearance = motion.relaxedStance ? (-0.028 - 0.017*air + recovery)*(1-reach) : 0
                let target = greeting.target
                let arm = 0.223 + 0.027*air + (target.raise-0.223)*reach + 0.082*greeting.sweep + clearance
                let swingPhase = sin(t*2.04)
                let restAngle = motion.relaxedStance ? -0.04 + 0.038*swingPhase
                    : (sitting ? 0.32 : -0.043 + 0.073*swingPhase)
                let swing = restAngle + (target.push-restAngle)*reach - 0.12*greeting.prepare
                let upper = V(sin(arm),-cos(arm),swing)
                elbow = shoulder + armLength*simd_normalize(upper)
                let flexion: Float = motion.relaxedStance ? 0.26 : 0.213
                let start = sitting ? 1.38 : flexion + 0.061*sin(2.04*t-0.39)
                let angle = start + (target.angle-start)*lift - 0.063*greeting.settle
                let outward: Float = motion.relaxedStance ? 0.067 : 0.041
                let sweep = outward + (target.sweep-outward)*lift + 0.251*greeting.sweep
                let lower = rz(sweep) * rx(-angle)
                wrist = elbow + Self.apply(lower,[0,-25,0])
                let twist: Float = sitting ? -2.49 : -1.23 + 0.045*air
                let roll = twist + (target.roll - twist)*greeting.open
                let flick = (greeting.gesture == .wave ? 0.21 : 0.296)*greeting.flick + target.flick*lift
                let fold = 0.107 + 0.11*greeting.settle - 0.096*greeting.open
                palm = tr(wrist) * rz(sweep+flick) * rx(fold-angle) * ry(roll)
                curl = 0.53 + 0.24*greeting.prepare + (target.curl-0.53)*greeting.open - 0.071*greeting.flick
                fan = (target.fan + 0.18*sin(t*11.5-1.91))*greeting.open
            }
        }

        if let social = motion.social, var hand = palm, move == .idle {
            socialArm(social, side:s, shoulder:shoulder, elbow:&elbow, wrist:&wrist, palm:&hand, curl:&curl)
            palm = hand
        }
        if let rest = motion.rest, var hand = palm, move == .rest {
            if s > 0 {
                wrist = [21,60.7,29.5]
                elbow = Self.bend(shoulder,wrist,[0.78,-1,-0.51],armLength,25)
                hand = tr(wrist) * rx(-1.37) * ry(-2.49)
                curl = 0.26
            }
            restArm(rest, side:s, shoulder:shoulder, elbow:&elbow, wrist:&wrist, palm:&hand, curl:&curl, fan:&fan)
            palm = hand
        }
        let upper = Self.link(shoulder,elbow,armLength)
        let lower = Self.link(elbow,wrist,25)
        joints[bone(.leftArm,.rightArm)] = upper
        if character == .feiyu {
            // Measure elevation relative to the rib cage, including on the
            // bench. Tuck the underside of a raised sleeve into the jacket.
            let down = simd_dot(body.columns.1,upper.columns.1)
            let raised = max(0,min(1,(0.94-down)/1.65))
            var cap = upper
            cap.columns.3 -= body.columns.0 * (s*(0.32 + 1.68*raised))
            cap.columns.3 += body.columns.1 * (0.24 + 1.12*raised*raised)
            joints[bone(.leftSleeveHead,.rightSleeveHead)] = cap
        }
        hinge(s < 0 ? .leftElbowTop : .rightElbowTop,upper,lower)
        if let palm {
            var forearm = joints[bone(.leftRadius,.rightRadius)]
            if let watch, portrait == .goal {
                forearm = watch
            } else if let watch, glance > 0 {
                let rotation = simd_slerp(simd_quatf(forearm),simd_quatf(watch),glance)
                forearm = tr(elbow) * M(rotation)
            }
            joints[bone(.leftForearm,.rightForearm)] = forearm
            let victory: Float = s > 0 && greeting.gesture == .victory ? greeting.open : 0
            let wave = portrait == .standard && greeting.gesture == .wave && s > 0 ? greeting.open : 0
            let hanging = move == .idle && portrait == .standard
                ? (s > 0 ? 1-greeting.open : motion.relaxedStance ? 1-glance : 0) : 0
            openHand(s,palm,curl:curl,fan:fan,time:t,press:touch,victory:victory,
                     wave:wave,hanging:hanging*(1-(motion.social?.reach ?? 0)))
        } else if let axis = gripAxis {
            let grip = Self.grasp(wrist,direction:gripDirection ?? wrist-elbow,axis:axis)
            let forearm = Self.grasp(elbow,direction:wrist-elbow,axis:axis)
            joints[bone(.leftForearm,.rightForearm)] = forearm * M(diagonal:[1,simd_distance(wrist,elbow)/25,1,1])
            joints[bone(.leftHand,.rightHand)] = grip
            if move != .bench && portrait == .standard {
                joints[bone(.leftBell,.rightBell)] = grip * tr([0,-3,0])
            }
        } else {
            let forearm = joints[bone(.leftRadius,.rightRadius)]
            joints[bone(.leftForearm,.rightForearm)] = forearm
            joints[bone(.leftHand,.rightHand)] = forearm * tr([0,-25,0])
        }
    }
}
