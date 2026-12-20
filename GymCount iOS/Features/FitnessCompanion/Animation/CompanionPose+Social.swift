import simd
import Foundation

extension CompanionPose {
    /// One time sample in model space, independent of rendering cadence.
    struct Social {
        let action: CompanionBehavior?
        let age: Float
        let emotion: CompanionEmotion
        let intensity: Float
        let response: CompanionEmotion?
        let answer: Float
        let breath: Float
        var tilt: Float = 0
        var turn: Float = 0
        var nod: Float = 0
        var shrug: Float = 0
        var forward: Float = 0
        var heel: Float = 0
        var glance: Float = 0
        var reach: Float = 0

        init(action: CompanionBehavior?, age: Float, feeling: CompanionFeeling,
             now: Date = .now, time: Float = 0, response: CompanionEmotion? = nil, responseAge: Float = 0) {
            self.action = action
            self.age = age
            let pulse = CompanionPose.pulse
            emotion = feeling.emotion
            intensity = feeling.strength(at: now) * (feeling.since == nil ? pulse(time,0,0.4,7,22) : 1)
            self.response = response
            answer = pulse(responseAge,0,0.34,2.2,6)
            breath = 0.5 - 0.5*cos(time*2.36)
            let hold = pulse(age,0.08,0.78,1.48,2.38)
            let beat = pulse(age,0.24,0.56,0.7,1.12)
            switch action {
            case .watch: glance = hold
            case .tilt:
                tilt = -0.235*hold
                nod = 0.12*beat
                turn = 0.09*hold
            case .wink:
                tilt = 0.19*hold
                shrug = 1.75*beat
                nod = -0.105*beat
            case .notice:
                nod = 0.12*beat-0.08*hold
                tilt = 0.085*hold
            case .hair:
                reach = hold
                tilt = -0.135*hold
                turn = -0.17*beat
                nod = 0.11*hold
            case .sleeve:
                glance = 0.94*pulse(age,0.02,0.65,1.59,2.47)
                reach = pulse(age,0.24,0.94,1.43,2.15)
            case .shoulders:
                let arc = (age-0.1)*3.65
                shrug = (1.5-2.5*cos(arc))*hold
                forward = 2.9*sin(arc)*hold
                tilt = 0.12*hold
            case .hips:
                reach = hold
                tilt = 0.13*hold
                nod = -0.125*hold
            case .bounce:
                heel = 0.25*(beat+0.72*pulse(age,1.1,1.42,1.55,1.98))
                nod = -0.09*hold
                shrug = 2.9*heel
            default: break
            }
        }
    }

    // Head roll, yaw, pitch and eyelid compression. The same emotion uses
    // different body language, even without a discrete gesture playing.
    private func attitude(_ emotion: CompanionEmotion) -> SIMD4<Float> {
        let vivid = character == .feiyu
        switch emotion {
        case .calm: return .zero
        case .happy: return vivid ? [0.14,0.07,-0.08,0.21] : [-0.12,-0.07,0.04,0.26]
        case .expectant: return vivid ? [-0.09,-0.14,-0.14,0] : [0.12,-0.17,-0.10,0]
        case .focused: return [0,-0.08,0.115,0.08]
        case .excited: return vivid ? [-0.16,-0.06,-0.12,0.12] : [0.14,0.04,-0.055,0.25]
        case .gentle: return vivid ? [0.105,-0.11,0.08,0.17] : [0.16,-0.09,0.095,0.19]
        case .shy: return vivid ? [0.12,0.16,0.11,0.16] : [-0.105,0.23,0.185,0.31]
        }
    }

    private mutating func expressEmotion(_ emotion: CompanionEmotion, strength: Float, breath: Float) {
        let vivid = character == .feiyu
        switch emotion {
        case .calm: break
        case .happy:
            smile = max(smile, (vivid ? 0.89 : 0.71)*strength)
            features.z += 0.32*strength
            features.w = max(features.w, (vivid ? 0.63 : 0.37)*strength*breath)
        case .excited:
            smile = max(smile,0.98*strength)
            features.z += (vivid ? 0.56 : 0.34)*strength
            features.w = max(features.w,(vivid ? 1 : 0.89)*strength*(0.35+0.65*breath))
        case .expectant:
            features.y += 0.27*strength
            features.z += 0.57*strength
            features.w = max(features.w,0.32*strength)
        case .focused:
            features.x *= 1-strength
            features.z -= 0.49*strength
            features.w *= 1-0.82*strength
            smile *= 1-0.72*strength
        case .gentle, .shy:
            smile = max(smile,0.68*strength)
            features.w *= 1-0.58*strength
            features.z -= 0.13*strength
            if emotion == .shy {
                features.x -= 0.55*strength
                features.y -= 0.34*strength
            }
        }
    }

    mutating func expressSocial(_ sample: Social) -> V {
        let vivid = character == .feiyu
        let hold = Self.pulse(sample.age,0.06,0.52,1.52,2.35)
        let beat = Self.pulse(sample.age,0.24,0.43,0.55,0.87)
        // The touch fades back into the current training mood, even when the
        // underlying workout celebration is still in progress.
        let neutral = (features, smile)
        var pose = attitude(sample.emotion)*sample.intensity
        expressEmotion(sample.emotion, strength: sample.intensity, breath: sample.breath)
        if let response = sample.response, sample.answer > 0 {
            let base = (features, smile)
            (features, smile) = neutral
            pose += (attitude(response)-pose)*sample.answer
            expressEmotion(response, strength: 1, breath: sample.breath)
            features = base.0 + (features - base.0)*sample.answer
            smile = base.1 + (smile - base.1)*sample.answer
        }
        // Preserve the watch sightline, hair contact and the leading wink.
        if sample.action != nil { pose *= 1-0.87*hold }
        blink = simd_max(blink,SIMD2(repeating: pose.w*(0.53+0.47*sample.breath)))
        if sample.action == .notice || sample.action == .tilt || sample.action == .wink {
            features.x *= 1-hold
            smile = max(smile,(vivid ? 1 : 0.82)*hold)
            if sample.action == .wink {
                blink.x = max(blink.x,beat)
                blink.y *= 1-beat
                dynamics.expression.z = max(dynamics.expression.z,beat)
                features.w = max(features.w,0.67*hold)
            } else if sample.action == .tilt {
                blink = simd_max(blink,SIMD2(repeating: beat))
            }
        }
        if sample.action == .hair { features.y -= 0.4*hold }
        if sample.action == .bounce || sample.action == .hips { smile = max(smile,0.94*hold) }
        features = simd_clamp(features, SIMD4(-1,-1,-1,0), SIMD4(repeating: 1))
        dynamics.expression.x = max(dynamics.expression.x,smile*0.74)
        return V(pose.x,pose.y,pose.z)
    }

    // Solve in shoulder space, with a forward arc to keep fingers clear
    // of the torso. The other forearm is already posed when straightening a cuff.
    func socialArm(_ sample: Social, side: Float, shoulder: V, elbow: inout V, wrist: inout V,
                   palm: inout M, curl: inout Float) {
        let f = sample.reach
        guard f > 0, side > 0 || sample.action == .hips else { return }
        let target: V, direction: V, axis: V, arc: V, pole: V
        let stroke = Self.pulse(sample.age,0.78,1.32,1.48,2.08)
        switch sample.action {
        case .hair:
            let head = joints[CompanionBone.head.rawValue]
            target = Self.apply(head,[16.7,5+3*stroke,8-9*stroke])
            direction = [-0.24,1,-0.15-0.25*stroke]
            axis = [0,0,1]
            arc = [30,0,72]
            pole = [1,-1,0.12]
        case .sleeve:
            let cuff = joints[CompanionBone.leftForearm.rawValue]
            target = Self.apply(cuff,[0,-14+4*stroke,0]) + V(9,6,6)
            direction = [-1,-0.43,-0.24]
            axis = [0,1,0]
            arc = [20,0,49]
            pole = [1,-0.6,0.22]
        case .hips:
            target = Self.apply(joints[CompanionBone.lumbar.rawValue],[side*17,10,4])
            direction = [-side*0.37,-1,0.24]
            axis = [0,0,1]
            arc = [side*27,0,19]
            pole = [side,-0.3,-0.34]
        default: return
        }
        let proposed = wrist+(target-wrist)*f+arc*f*(1-f)
        let delta = proposed-shoulder
        let distance = simd_length(delta)
        wrist = shoulder + delta * min(1,(character.upperArmLength+24.97)/max(0.01,distance))
        let start = elbow - shoulder
        let guide = simd_normalize(start)*max(0,1-f) + pole*f
        elbow = Self.bend(shoulder,wrist,guide,character.upperArmLength,25)
        let rotation = Self.grasp(.zero,direction:direction,axis:axis)
        palm = Self.translation(wrist) * M(simd_slerp(simd_quatf(palm),simd_quatf(rotation),f))
        curl += (0.25-curl)*f
    }
}
