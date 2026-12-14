import simd
import Foundation

extension CompanionPose {
    // The body has a one-shot action, but the face has its own clock. Eyes
    // find the target before the head moves, then lids, brows and jaw follow.
    mutating func animateFace(time: Float, portrait: Portrait, lookingUp: Float,
                                      glance: Float, tap: Float, rep: Float, effort: Float, checking: Float) {
        let cycle = time.truncatingRemainder(dividingBy: 11.6)
        let pulse = Self.pulse
        let shut = max(pulse(cycle,1.29,1.38,1.46,1.61),pulse(cycle,4.20,4.29,4.36,4.51),
                       pulse(cycle,6.89,6.98,7.04,7.17),pulse(cycle,9.83,9.92,9.98,10.12))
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
}
