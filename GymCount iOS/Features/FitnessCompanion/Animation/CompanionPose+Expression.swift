import simd
import Foundation

extension CompanionPose {
    // The body has a one-shot action, but the face has its own clock. Eyes
    // find the target before the head moves, then lids, brows and jaw follow.
    mutating func animateFace(time: Float, portrait: Portrait, lookingUp: Float,
                                      glance: Float, tap: Float, rep: Float, effort: Float, checking: Float) {
        let cycle = time.truncatingRemainder(dividingBy: 11.6)
        let pulse = Self.pulse
        var shut = max(pulse(cycle,1.29,1.38,1.46,1.61),pulse(cycle,4.20,4.29,4.36,4.51),
                       pulse(cycle,6.89,6.98,7.04,7.17),pulse(cycle,9.83,9.92,9.98,10.12))
        // Avoid blinking over the wink and the smile that acknowledges a rep.
        shut *= 1 - max(pulse(tap,0,0.12,2.2,2.36),pulse(rep,-0.15,0,0.4,0.57))
        let wink = pulse(tap,0.14,0.25,0.49,0.63)
        let respond = max(pulse(tap,0.14,0.49,1.21,1.83),pulse(rep,0,0.17,0.38,0.77))
        let notice = max(pulse(cycle,1.04,1.19,3.17,3.43),pulse(cycle,6.61,6.77,8.59,8.79))
        let engaged = portrait == .standard ? respond : lookingUp
        let side = pulse(cycle,5.72,5.91,6.47,6.68) - pulse(cycle,9.31,9.55,10.63,10.81)
        let lively = max(respond,pulse(cycle,6.62,7.23,8.05,9.08))
        let wide = pulse(cycle,1.41,1.66,2.04,2.39)
        let laugh = pulse(cycle,2.47,2.65,2.89,3.14)
        let happy = portrait == .standard ? max(respond,0.65*lively) : engaged
        let squint = 0.12*effort + 0.056*happy
        let shutBoth = max(shut, laugh*happy, squint)
        blink = SIMD2(max(shutBoth,wink),shutBoth)
        smile = min(1, max(smile,0.22+0.78*happy+0.10*sin(2.3*time)))
        let down = portrait == .standard ? glance : max(1-notice,checking)
        let follow = portrait == .writing ? 0.44*sin(2.92*time) : -0.18
        let gazeX = 0.55*side + 0.025*(1-down) + follow*down
        let gazeY = 0.06 + 0.15*wide - 0.74*down - 0.28*effort + 0.065*sin(3.2*time)
        let brow = 0.71*happy + 0.32*wide + 0.24*side - 0.18*down - 0.38*effort
        let open = 0.09 + 0.08*sin(3.15*time) + 0.24*effort
        let beat = 0.79 + 0.13*cos(8.6*time+2.72) - 0.55*pulse(cycle,2.03,2.26,2.32,2.62)
        features = SIMD4(gazeX,gazeY,brow,min(1,open+beat*happy))
    }

    // Lead a turn with the eyes, then release the mouth before the cheeks settle.
    mutating func express(time: Float, portrait: Portrait, tap: Float, rep: Float, effort: Float,
                          greeting: Greeting, lookingUp: Float, glance: Float) {
        let pulse = Self.pulse
        let clock = time.truncatingRemainder(dividingBy: 11.6)
        let still = move == .idle || move == .rest
        let hello = portrait == .standard && still
        let wave = hello ? greeting.open : 0
        let answer = pulse(rep,0,0.19,0.39,0.85)
        let grin = hello ? pulse(tap,1.38,1.74,2.05,2.65) : 0
        let wink = hello ? pulse(tap,0.13,0.26,0.47,0.69) : 0
        let lift = portrait == .standard ? 0 : lookingUp
        let delight = max(wave,answer,grin,lift,0.78*pulse(clock,6.94,7.37,7.84,8.92))
        let focus = still ? 0 : effort * (1-answer)
        let exhale = focus * (0.64+0.36*effort)
        if character == .feiyu {
            let lift = (1-focus)*(1-glance)
            smile = max(smile, (0.46+0.07*sin(2.5*time))*lift)
            features.z += 0.13*lift
            features.w = max(features.w, 0.26*lift+0.71*delight)
        }
        let cheek = min(1,max(delight,smile*0.68))
        let asymmetry = 0.84*wink + 0.31*wave - 0.27*lift
        let anticipate = hello ? pulse(tap,0,0.09,0.14,0.38) : 0
        let round = max(exhale,anticipate,0.65*wave*pulse(tap,0.7,0.86,0.94,1.1))
        dynamics.expression = SIMD4(cheek,round,asymmetry,focus)
        smile = min(1,max(0,max(smile,delight) - 0.28*focus - 0.14*glance))
        // The far eye stays open during the wink. The eyes smile together
        // only once the waving hand starts to descend.
        let laugh = hello ? pulse(tap,1.58,1.71,1.86,2.04) : 0
        let squeeze = max(laugh,0.15*focus + 0.08*cheek)
        blink.x = max(blink.x,squeeze,wink)
        blink.y = max(blink.y,squeeze*(1-wink))
        let dart = pulse(clock,3.73,3.81,4.07,4.18) - pulse(clock,8.18,8.27,8.52,8.64)
        features.x += (0.32*dart - 0.2*anticipate + 0.12*wink) * (1-glance)
        features.y += 0.19*anticipate + 0.14*answer - 0.08*focus
        features.z = min(1,features.z + 0.58*anticipate + 0.16*wave - 0.3*focus - 0.34*grin)
        if hello {
            let smileGap = max(0.07, 0.47*grin, 0.17*anticipate)
            features.w += (smileGap-features.w)*pulse(tap,0,0.1,2.32,2.64)
        }
        features.w = min(1,max(features.w,0.6*exhale,0.88*answer))
    }
}

extension CompanionPose {
    // Camera direction in head space. Fade out at profile and defer to
    // authored downward glances (watch, water bottle and focused effort).
    mutating func followViewer(orbit: Float) {
        let head = view * joints[CompanionBone.head.rawValue]
        let scale = character.headScale
        let front = max(0, min(1, (head.columns.2.z / scale - 0.18) / 0.55))
        let attention = max(0, min(1, (features.y + 0.55) * 3))
        let weight = front * attention * min(1, abs(sin(orbit))*4)
        let look = max(-0.88, min(0.88, head.columns.0.z / scale * 1.65))
        features.x += (look - features.x) * weight * (character == .xinglan ? 0.74 : 0.9)
    }

    mutating func acknowledge(_ target: CompanionTouch, age: Float) {
        let vivid = character == .feiyu
        let strength = Self.pulse(age,0,vivid ? 0.13 : 0.22,0.42,vivid ? 0.74 : 1.04)
        guard strength > 0 else { return }
        switch target {
        case .head, .playful:
            let shut = Self.pulse(age,0.04,0.18,0.29,0.51)
            blink.x = max(blink.x, shut)
            blink.y = max(blink.y, vivid ? 0.12*shut : shut)
            features.y += (0.32-features.y)*strength
        case .watch:
            features.y += (-0.74-features.y)*strength
            features.x += (-0.28-features.x)*strength
        case .outfit:
            features.y += (-0.4-features.y)*strength
            features.z += (0.45-features.z)*strength
        case .palm:
            features.z += (0.84-features.z)*strength
            features.y += (0.14-features.y)*strength
        }
        smile += ((vivid ? 0.97 : 0.78)-smile)*strength
    }
}
