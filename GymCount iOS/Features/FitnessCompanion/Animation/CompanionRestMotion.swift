import Foundation
import simd

/// Seconds since the Watch recognised the rest. Sample directly, so dropping
/// frames, opening the model or returning from the background never queues acts.
struct CompanionRestMotion {
    static let cue: TimeInterval = 6.5
    static let end: TimeInterval = 13
    static let waterStart: Float = 15.5

    // Leave enough time to finish the current short reply before the sip.
    static func allowsVoice(group: Int, elapsed: Float) -> Bool {
        group.isMultiple(of: 2) || !(waterStart-1.8...waterStart+3.7).contains(elapsed)
    }

    enum Action { case hair, wipe, stretch, water, invite }
    enum PalmCue {
        case offer(Float), impact(Float)
    }
    var palmCue: PalmCue?
    var closeUp: Float = 0
    var social: CompanionPose.Social
    var action: Action?
    var reach: Float = 0
    var stroke: Float = 0
    var contactBeat: Float = 0
    var lift: Float = 0
    var sip: Float = 0
    // A single clock for the whole body, including when a viewer opens
    // midway through the break. 0 is seated, 1 is standing at the bench.
    let standing: Float
    let hasBottle: Bool
    var applause: Float = 0
    var clap: Float = 0
    var flight: Float = 0
    var crouch: Float = 0
    var pump: Float = 0

    init(time t: Float, character: CompanionCharacter, group: Int, preparation: Float,
         invites: Bool, contact: Float? = nil, tap: Float = 12, record: Bool = false) {
        let vivid = character == .feiyu
        let pulse = CompanionPose.pulse
        let odd = !group.isMultiple(of: 2)
        hasBottle = odd
        let sit = vivid ? Float(1.06) : 1.32
        let rise = vivid ? Float(1.18) : 1.52
        func ramp(_ t: Float) -> Float {
            let x = max(0,min(1,t))
            return x*x*(3-2*x)
        }
        let delay: Float = record ? 2.05 : 0
        standing = 1-ramp((t-delay)/sit)+ramp((t-preparation-0.32)/rise)
        if record, t < delay {
            if vivid {
                // Ballistic hop between a preparatory dip and a soft landing.
                let air = max(0,min(0.25,t-0.42))
                flight = 490*air*(0.25-air)
                crouch = 6*pulse(t,0,0.23,0.25,0.42) + 5*pulse(t,0.67,0.82,0.85,1.12)
                pump = pulse(t,0.08,0.49,1.2,1.92)
            } else {
                applause = pulse(t,0,0.56,1.39,2)
                clap = max(pulse(t,0.56,0.72,0.75,0.94),pulse(t,0.94,1.11,1.15,1.38))
            }
        }
        let cue = Float(Self.cue)
        let finish = Float(Self.end)
        let hit = contact.map { t - $0 } ?? 12
        let opener: Action = vivid ? (odd ? .wipe : .stretch) : (odd ? .hair : .wipe)
        let mood: CompanionEmotion = vivid ? .happy : .gentle
        var behavior: CompanionBehavior?
        var age = t
        if t < 5.4 {
            action = record ? nil : opener
            age = t - sit
        } else if t < 15 {
            age = t - cue
            if invites {
                action = .invite
                // Let the hand settle before offering it, then keep the face
                // in frame long enough to see the response, even on a late tap.
                let release = contact.map { $0 + (vivid ? 0.45 : 0.56) } ?? finish
                reach = pulse(t, cue - (vivid ? 0.86 : 1.04), cue, release, release + 0.85)
                closeUp = pulse(t, cue - 1.08, cue, release + 0.23, release + 1.30)
                contactBeat = pulse(hit, 0, 0.10, 0.145, vivid ? 0.39 : 0.48)
                if contact != nil {
                    if (0..<0.62).contains(hit) { palmCue = .impact(hit) }
                } else if t >= cue && t < finish {
                    palmCue = .offer(age)
                }
            } else {
                behavior = vivid ? .wink : .notice
            }
        } else if t < 22 {
            age = t - Self.waterStart
            action = hasBottle ? .water : (vivid ? .wipe : .stretch)
        } else if t >= preparation - 3.6 {
            age = t - preparation + 3.6
            if age < 2.8 { behavior = .watch }
            else {
                age -= 2.8
                behavior = vivid ? .wink : .notice
            }
        } else {
            // Longer breaks have quiet gaps. Do not start a stretch just
            // before the Watch gives the 15-second preparation cue.
            let slot = floor((t - 22) / 18)
            let start = 22 + 18*slot
            if start + 5 < preparation - 3.6 {
                age = t - start
                switch (Int(slot) + group) % 3 {
                case 0: action = vivid ? .stretch : .hair
                case 1: behavior = .watch
                default: behavior = vivid ? .shoulders : .tilt
                }
            }
        }
        social = .init(action: behavior, age: age, feeling: .init(emotion: mood), time: t,
                       response: vivid ? .excited : .happy, responseAge: min(hit,tap))
        let beat = pulse(age,0.35,0.96,1.61,2.48)
        switch action {
        case .hair, .wipe:
            reach = pulse(age,0,0.92,1.93,2.99)
            stroke = pulse(age,0.93,1.83,2.1,2.84)
            social.nod = 0.126*beat
            social.tilt = -0.12*reach
            social.turn = -0.11*beat
            social.shrug = 1.4*reach
        case .stretch:
            reach = pulse(age,0.08,1.39,2.38,3.87)
            social.nod = -0.17*reach
            social.tilt = (vivid ? 0.13 : -0.12)*beat
            social.shrug = 3.4*reach
            social.forward = -1.8*reach
        case .water:
            reach = pulse(age,0,0.92,4.74,5.83)
            lift = pulse(age,1.08,2.44,3.26,4.59)
            sip = pulse(age,2.42,2.86,3.05,3.32)
            social.turn = 0.68*(reach-lift) + 0.2*lift
            social.nod = 0.42*(reach-lift) - 0.15*lift - 0.15*sip
            social.tilt = 0.09*(reach-lift)
        case .invite:
            let answer = pulse(hit,0.08,0.29,0.38,0.82)
            social.turn = -0.16*reach
            social.tilt = (vivid ? -0.105 : 0.065)*reach + (vivid ? -0.11 : 0.055)*answer
            social.nod = -0.10*reach + (vivid ? 0.14 : 0.22)*answer
            social.forward = (vivid ? 4.6 : 3.5)*reach - (vivid ? 3.4 : 2.3)*contactBeat
            social.shrug = (vivid ? 2.15 : 1.13)*reach
        case nil: break
        }
        // A tap acknowledges the partner without interrupting a drink.
        social.nod += 0.14*pulse(tap,0,0.27,0.34,0.72)*(1-reach)
        social.nod += 0.09*clap - 0.065*pump
        social.tilt += 0.09*pump - 0.06*applause
    }
}

extension CompanionPose {
    mutating func restExpression(_ rest: CompanionRestMotion) {
        let joy = max(rest.pump,rest.applause)
        smile += (1-smile)*joy
        features.z += (0.72-features.z)*joy
        features.w = max(features.w,0.64*rest.pump + 0.32*rest.clap)
        blink = simd_max(blink,SIMD2(repeating:0.55*rest.clap))
        let f = rest.reach
        guard f > 0 else { return }
        features.x *= 1-f
        switch rest.action {
        case .invite:
            smile = max(smile,0.75*f + 0.25*rest.contactBeat)
            blink.x = max(blink.x, rest.contactBeat)
            if character == .xinglan { blink.y = max(blink.y,rest.contactBeat) }
        case .water:
            features.y -= 0.54*(f-rest.lift)
            features.w *= 1-rest.lift
            smile *= 1-rest.lift
            blink = simd_max(blink, SIMD2(repeating: rest.sip))
        case .wipe, .stretch:
            blink = simd_max(blink, SIMD2(repeating: f*f*0.93))
            features.w *= 1-0.81*f
        case .hair: features.y -= 0.35*f
        case nil: break
        }
    }

    // Place the bottle on the bench. Solve its spout against the head first,
    // then transport the grasp with it from pickup to release.
    mutating func restBottle(_ rest: CompanionRestMotion) -> M {
        let home = V(32,43.4,-7)
        let head = joints[CompanionBone.head.rawValue]
        let lips = Self.apply(head,[0,4.3,11.65])
        let amount = rest.lift
        let rotation = Self.y(0.16) * Self.x(-amount*(1.16+0.56*rest.sip)) * Self.z(0.26*amount)
        let target = lips - Self.apply(rotation,[0,12.5,0])
        let center = home + (target-home)*amount + V(32,12,56)*amount*(1-amount)
        let bottle = Self.translation(center)*rotation
        joints[CompanionBone.bottle.rawValue] = bottle
        // Local X follows the bottle up toward the thumb, local Z is the palm normal.
        return bottle * Self.y(-1.25*amount) * Self.translation([4.14,0,-5.2]) * Self.z(.pi/2) * Self.x(-.pi/2)
    }

    mutating func restArm(_ rest: CompanionRestMotion, side s: Float, shoulder: V, elbow: inout V,
                          wrist: inout V, palm: inout M, curl: inout Float, fan: inout Float) {
        let grip = s > 0 && rest.hasBottle ? restBottle(rest) : nil
        if rest.standing > 0 {
            // Clear the knees on the way up. Keep the elbow on the same
            // side of the shoulder and let the palm turn in last.
            let u = rest.standing
            let travel = 4*u*(1-u)
            var target = shoulder + V(s*7.8,-51.4,7.4)
            let cheer = max(rest.applause,rest.pump)
            let clapping = character == .xinglan
            let hands = clapping ? V(s*(12-9.75*rest.clap),-7,32)
                : V(s*22,s > 0 ? 18 : -5,24)
            let ready = V(0,shoulder.y,shoulder.z) + hands
            target += (ready-target)*cheer + V(s*7,0,9)*(4*cheer*(1-cheer))
            let path = wrist + u*(target-wrist) + travel*V(s*4,8,8)
            let delta = path - shoulder
            wrist = shoulder + delta*min(1,53.6/max(0.01,simd_length(delta)))
            let seated = s < 0 ? V(-1,-0.51,-0.37) : V(0.78,-1,-0.51)
            var pole = seated + (V(s*0.43,-0.17,-0.94)-seated)*u
            pole += (V(s*0.43,-1,-0.26)-pole)*cheer
            elbow = Self.bend(shoulder,wrist,pole,character.upperArmLength,25)
            let released = Self.z(s*0.1)*Self.y(-s*1.17)*Self.x(-0.13)
            let roll = simd_slerp(simd_quatf(palm),simd_quatf(released),u*u*(3-2*u))
            let upright = Self.x(-2.81)*Self.y(-s*1.57)
            let fist = Self.z(s*0.32)*Self.x(-2.64)*Self.y(-s*1.16)
            palm = Self.translation(wrist)*M(simd_slerp(roll,simd_quatf(clapping ? upright : fist),cheer))
            curl += (0.32-curl)*u
            curl += ((clapping ? 0.08 : 1.58)-curl)*cheer
            return
        }
        let f = rest.reach
        guard f > 0, s > 0 || rest.action == .stretch else { return }
        let target: V, aim: M, arc: V, pole: V
        var closing: Float = 0.18
        let head = joints[CompanionBone.head.rawValue]
        let stroke = rest.stroke
        switch rest.action {
        case .hair:
            target = Self.apply(head,[16.7,4+3*stroke,9-10*stroke])
            aim = Self.grasp(.zero,direction:[-0.24,1,-0.15-0.25*stroke],axis:[0,0,1])
            arc = [34,0,56]
            pole = [1,-1,0.12]
        case .wipe:
            target = Self.apply(head,[7+10*stroke,16.7,15-stroke*4])
            aim = Self.grasp(.zero,direction:[-1,0.31,0.05],axis:[0,0.94,0.33])
            arc = [23,0,58]
            pole = [1,-0.36,0.23]
            closing = 0.4
        case .stretch:
            target = shoulder + V(41*s,23,7)
            aim = Self.grasp(.zero,direction:[0.68*s,1,0.1],axis:[-1,s*0.76,0])
            arc = [45*s,0,26]
            pole = [s,-1,-0.52]
        case .water:
            guard let grip else { return }
            target = Self.apply(grip,.zero)
            aim = grip
            arc = [19,0,22]
            pole = [1,-0.78,-0.38]
            closing = 0.16+0.99*Self.pulse(rest.social.age,0.72,1.04,4.6,4.98)
        case .invite:
            let vivid = character == .feiyu
            let hit = rest.contactBeat
            // Present the palm to the viewer. The elbow absorbs the push
            // first, then the wrist folds slightly as the fingers relax.
            let drift = sin(2.1*rest.social.age)
            let push = vivid ? V(3,-3.8,-12) : V(2.1,-2.9,-9)
            target = V(17, (vivid ? 96 : 94) + 0.72*drift, vivid ? 45 : 42) + push*hit
            aim = Self.y(-0.4) * Self.z(-0.10+0.14*hit) * Self.x(-.pi+0.1+0.23*hit) * Self.y(-.pi)
            arc = [25,2,19]
            pole = [0.52,-1,-0.23]
            closing = 0.07 + 0.21*hit
            fan = (0.87 - 0.21*hit)*f
        case nil: return
        }
        let delta = wrist + (target-wrist)*f + arc*f*(1-f) - shoulder
        let limit = character.upperArmLength + 24.95
        wrist = shoulder + delta*min(1,limit/max(0.01,simd_length(delta)))
        let guide = simd_normalize(elbow-shoulder)*(1-f) + pole*f
        elbow = Self.bend(shoulder,wrist,guide,character.upperArmLength,25)
        palm = Self.translation(wrist) * M(simd_slerp(simd_quatf(palm),simd_quatf(aim),f))
        curl += (closing-curl)*f
    }
}
