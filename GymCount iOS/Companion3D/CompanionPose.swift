import simd
import Foundation

/// Studio portraits use frame time. Live exercises keep their sensor clock.
struct CompanionGreetingClock {
    private var lastFrame: TimeInterval?
    private var request = 0
    private var elapsed: Float = 0
    var finished: Bool { elapsed >= 5.35 }

    mutating func update(playing: Bool, request: Int) {
        // A tap during the wave still changes the reply without snapping the arm down.
        if !playing || (request != self.request && elapsed >= 2.4) {
            elapsed = 0
            lastFrame = nil
        }
        self.request = request
    }

    mutating func sample(resting: Bool, at frame: TimeInterval?, portrait: CompanionPose.Portrait = .standard) -> CompanionPose {
        // Begin at the first drawable. A slow launch or a missed frame must not
        // skip the wave. Stop just before the next automatic standing wave.
        if let frame, let lastFrame, !finished {
            elapsed += Float(min(1.0 / 15, max(0, frame - lastFrame)))
        }
        lastFrame = frame
        let t = min(elapsed, resting ? 5.35 : 5.2)
        if portrait != .standard { return CompanionPose(.idle, progress: 0, time: t, portrait: portrait) }
        return CompanionPose(resting ? .rest : .idle, progress: 0, time: t, tap: t - 0.18)
    }
}

struct CompanionPose {
    enum Portrait { case standard, writing, goal }
    typealias V = SIMD3<Float>
    typealias M = simd_float4x4
    enum Move: String, CaseIterable {
        case idle, rest, curl = "bicep_curl", hammer = "hammer_curl", press = "dumbbell_shoulder_press"
        case lateral = "lateral_raise", front = "front_raise", squat, split = "bulgarian_split_squat"
        case bench = "bench_press", crunch, twist = "russian_twist"
    }

    var joints = [M](repeating: M(diagonal: [0,0,0,1]), count: CompanionBone.allCases.count)
    var view = matrix_identity_float4x4
    var span: Float = 195
    var blink = SIMD2<Float>.zero
    var smile: Float = 0

    // Ground-plane contact points. Raised shoes cast a wider, lighter shadow.
    var contacts: [SIMD4<Float>] {
        func spot(_ joint: CompanionBone, _ local: V, width: Float, opacity: Float) -> SIMD4<Float> {
            let point = Self.apply(joints[joint.rawValue], local)
            let height = max(0,point.y)
            return SIMD4(point.x,point.z,width + height*0.25,opacity/(1+height*0.09))
        }
        return [spot(.leftShoe,[0,-7,4],width: 18,opacity: 0.22),
                spot(.rightShoe,[0,-7,4],width: 18,opacity: 0.22),
                spot(.hips,[0,-10,0],width: 32,opacity: 0.26)]
    }

    private static func translation(_ p: V) -> M {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(p,1)
        return m
    }
    private static func x(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[1,0,0])) }
    private static func y(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[0,1,0])) }
    private static func z(_ a: Float) -> M { M(simd_quatf(angle:a,axis:[0,0,1])) }
    private static func apply(_ m: M, _ p: V) -> V {
        let q = m * SIMD4(p,1)
        return V(q.x,q.y,q.z)
    }
    private static func safeUnit(_ vector: V, fallback: V) -> V {
        let l = simd_length(vector)
        return l > 0.00001 ? vector/l : fallback
    }

    // Two-link inverse kinematics. Fixed endpoints are soles, the bench and the bar.
    private static func bend(_ a: V, _ b: V, _ pole: V, _ upper: Float, _ lower: Float) -> V {
        let delta = b-a
        let length = min(upper+lower, max(0.001,simd_length(delta)))
        let along = safeUnit(delta, fallback: [0,-1,0])
        let normal = safeUnit(pole - simd_dot(pole,along)*along, fallback: [0,0,1])
        let d = (upper*upper - lower*lower + length*length)/(2*length)
        return a + along*d + normal*sqrt(max(0,upper*upper - d*d))
    }

    private static func link(_ a: V, _ b: V, _ length: Float) -> M {
        let axis = safeUnit(b-a,fallback:[0,-1,0])
        var m = M(simd_quatf(from: [0,-1,0] as V, to: axis))
        m.columns.1 *= simd_distance(a,b)/length
        m.columns.3 = SIMD4(a,1)
        return m
    }

    // Carry one cross section through the bend without introducing a twist
    // when the wrist turns up. Keep attachment points on the original bones.
    private mutating func hinge(_ first: CompanionBone, _ upper: M, _ lower: M) {
        let u = V(upper.columns.1.x, upper.columns.1.y, upper.columns.1.z)
        let v = V(lower.columns.1.x, lower.columns.1.y, lower.columns.1.z)
        let bend = simd_quatf(from: simd_normalize(u), to: simd_normalize(v))
        let base = first.rawValue
        let straight = simd_quatf(angle: 0, axis: [0,0,1])
        for (i, weight): (Int, Float) in [Float(0.11),0.5,0.89,1].enumerated() {
            var frame = M(simd_slerp(straight, bend, weight)) * upper
            frame.columns.3 = lower.columns.3
            if i == 0 { frame.columns.3 += upper.columns.1 * 3 }
            if i == 2 { frame.columns.3 -= lower.columns.1 * 3 }
            if i == 3 { frame.columns.1 = lower.columns.1 }
            joints[base+i] = frame
        }
    }

    private static func pulse(_ t: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
        func ramp(_ f: Float) -> Float {
            let u = min(1,max(f,0))
            return u*u*(3-2*u)
        }
        return ramp((t-a)/(b-a))*(1-ramp((t-c)/(d-c)))
    }

    // The upper arm starts the greeting. Forearm, wrist and fingertips
    // follow a little later, including on the way down.
    private struct Greeting {
        var prepare: Float = 0
        var arm: Float = 0
        var wave: Float = 0
        var open: Float = 0
        var settle: Float = 0
        var sweep: Float = 0
        var flick: Float = 0

        init(_ move: Move, _ t: Float, _ tap: Float) {
            guard move == .idle || move == .rest else { return }
            let automatic = move == .idle ? t.truncatingRemainder(dividingBy: 13.6) - 5.22 : -1
            func beat(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
                max(pulse(tap,a,b,c,d),pulse(automatic,a,b,c,d))
            }
            prepare = beat(0,0.13,0.16,0.37)
            arm = beat(0.08,0.48,1.35,1.86)
            wave = beat(0.16,0.57,1.39,1.92)
            open = beat(0.25,0.6,1.42,1.98)
            settle = beat(1.48,1.76,1.80,2.18)
            sweep = sin(11.5*t) * wave
            flick = sin(11.5*t - 1.03) * open
        }
    }

    // Use a common pivot for both skinning transforms across a crease.
    private static func around(_ point: V, _ rotation: M) -> M {
        translation(point) * rotation * translation(-point)
    }

    private mutating func openHand(_ s: Float, _ palm: M, curl: Float, fan: Float, time: Float, pointing: Bool = false) {
        joints[(s < 0 ? CompanionBone.leftPalm : .rightPalm).rawValue] = palm
        let first = (s < 0 ? CompanionBone.leftLittle : .rightLittle).rawValue
        for digit in 0..<5 {
            let thumb = digit == 4
            let i = (Float(digit)-1.5)*s
            let base: V = thumb ? [s*2.5,-2.5,0] : [i*1.75,-5,0]
            let mid: V = thumb ? [s*4.6,-5.55,0.84] : [i*2.31,-8.2,0.19]
            let spread = (thumb ? 0.28*s : 0.092*i) * (fan-0.72)
            let offset = 0.047 * sin(time*5.3 - 0.67*Float(digit))
            let bend = (thumb ? 0.48 : (1.1-0.145*Float(digit))) * (pointing && digit == 3 ? 0 : curl) + offset
            let root = palm * Self.around(base, Self.z(spread) * Self.x(-bend*0.63))
            joints[first+digit] = root
            joints[first+digit+5] = root * Self.around(mid,Self.x(-bend))
        }
    }

    // Keep the handle across the palm and the watch on the forearm. A
    // projected axis avoids the 180° spin of a shortest-arc wrist rotation.
    private static func grasp(_ wrist: V, direction: V, axis: V) -> M {
        let up = -simd_normalize(direction)
        let normal = safeUnit(simd_cross(axis,up),fallback:[0,0,1])
        let across = simd_cross(up,normal)
        return M(SIMD4(across,0),SIMD4(up,0),SIMD4(normal,0),SIMD4(wrist,1))
    }

    init(_ move: Move, progress: Float, time t: Float = 0, tap: Float = 12,
         rep: Float = 12, sway: Float = 0, orbit: Float = 0, tilt: Float = 0, portrait: CompanionPose.Portrait = .standard) {
        let tr = Self.translation, rx = Self.x, ry = Self.y, rz = Self.z
        let pulse = Self.pulse
        let p = min(1,max(0,progress))
        let cycle = t.truncatingRemainder(dividingBy: 9.6)
        let breath = 0.5-0.5*cos(t*2.14)
        let nod = max(pulse(tap,0,0.18,0.22,0.45),pulse(rep,0,0.14,0.21,0.43))
        let bounce = max(pulse(tap,0.22,0.42,0.55,0.89),pulse(rep,0.22,0.42,0.5,0.82))
        let shut = max(pulse(cycle,1.55,1.66,1.72,1.86),pulse(cycle,4.26,4.36,4.40,4.52),
                       pulse(cycle,4.54,4.62,4.66,4.78),pulse(cycle,8.17,8.25,8.31,8.40))
        blink = SIMD2(max(shut,pulse(tap,0.1,0.19,0.55,0.63)),shut)
        smile = max(pulse(tap,0.17,0.27,0.81,1.12),pulse(rep,0.06,0.14,0.47,0.62))

        let greeting = Greeting(move,t,tap)
        let floorPose = move == .crunch || move == .twist
        let quiet = floorPose || move == .bench
        let lowerBody = move == .squat || move == .split
        let drive = min(1,max(-1,sway / (lowerBody ? 0.34 : 0.11)))
        let mid = 4*p*(1-p)
        let weightShift = pulse(t.truncatingRemainder(dividingBy: 13.6),1.38,3.12,3.69,5.23)
        let glance: Float
        if move == .idle || move == .rest {
            let clock = (t + (move == .rest ? 6.1 : 0)).truncatingRemainder(dividingBy: 13.6)
            glance = pulse(clock,8.84,9.55,10.68,11.39) * (1-greeting.arm)
        } else {
            glance = 0
        }
        let air = sin(2.14*t - 0.71)
        let reach = greeting.arm
        var pelvis: V = [0.69*sin(1.37*t),77.95-0.43*breath,-0.36]
        var focus: V = [0,87,0]
        span = 199
        var lean: Float = 0.035, turn: Float = 0.018*sin(t*1.8), pitch: Float = 0
        var flex: Float = -0.044 - 0.021*air
        var bank: Float = 0, hipRoll: Float = 0, hipTurn: Float = 0, hipPitch: Float = 0
        var chestRoll: Float = 0.01*sin(t*1.24)
        var yaw: Float = 0.42, elevation: Float = 0.085
        var headTurn: Float = -0.21 + 0.046*sin(1.6*t), headRoll: Float = 0
        var lift: Float = 0, advance: Float = 0
        let lookUp = pulse(t,1.74,2.56,3.17,3.91)
        switch move {
        case .idle where portrait == .goal:
            focus = [0,135.5,0]
            span = 89
            yaw = 0.20
            elevation = 0.04
            turn = 0.10
            lean = 0.08
            headTurn = 0.11 - 0.31*lookUp
            pitch = 0.51 - 0.46*lookUp
            smile = 0.28 + 0.65*lookUp
        case .idle where portrait == .writing:
            focus = [0,136,0]
            span = 89
            yaw = -0.17
            elevation = 0.045
            turn = -0.12
            lean = 0.07
            headTurn = -0.19 + 0.36*lookUp
            pitch = 0.43 - 0.37*lookUp
            smile = 0.33 + 0.62*lookUp
            // The pen tip follows the page, then lifts as the writer looks up.
            let board = tr([0,105+0.55*breath,30]) * ry(-0.13) * rx(0.79) * rz(0.07)
            let x = -5.5 + 2.1*sin(2.92*t) + 0.41*sin(15*t)
            let y = 4 + 0.64*sin(13*t)
            joints[CompanionBone.clipboard.rawValue] = board
            joints[CompanionBone.pen.rawValue] = board * tr([x,y,-0.93-1.6*lookUp]) * rx(-1.06) * rz(0.51+0.055*sin(9*t))
        case .idle:
            let dip = greeting.prepare*2.85 + greeting.settle*1.16
            pelvis = [-3.7 + 7.8*weightShift - 1.52*reach + 0.67*sin(t*1.43),
                      76.86 + 0.47*air - dip + 0.86*reach, -0.7+1.2*weightShift]
            hipRoll = 0.011*pelvis.x
            hipTurn = 0.085 - 0.14*weightShift
            bank = pelvis.x*0.016
            chestRoll = -hipRoll*0.86 - reach*0.053 + 0.023*air
            turn = -0.12 - 0.19*reach + 0.27*weightShift + 0.064*sin(t*1.83)
            lean = 0.024 + 0.046*dip - 0.042*reach
            flex += 0.061*reach
            headTurn = -0.264 + 0.31*weightShift - 0.118*reach + 0.081*sin(t*1.9)
            headRoll = 0.072*reach + 0.022*greeting.flick - 0.047*weightShift
            pitch = 0.087*weightShift + 0.041*greeting.settle
            smile = max(smile,0.86*greeting.open)
            yaw = 0.36
        case .rest:
            pelvis = [0,45,-5]
            turn = -0.21*reach + 0.06*sin(t*1.66)
            lean = 0.22 - 0.107*breath - 0.19*reach + 0.082*greeting.prepare
            flex = 0.097 - 0.093*breath - 0.057*reach
            bank = 0.036*air + 0.042*reach
            chestRoll = -0.076*reach
            headTurn = -0.35 - 0.097*reach + 0.128*sin(t*1.56)
            pitch = 0.13 - 0.153*breath - 0.061*reach
            headRoll = 0.046*reach
            focus = [0,71,0]; span = 184; yaw = 0.60
            joints[CompanionBone.bench.rawValue] = tr([0,35,-12]) * ry(.pi/2)
        case .curl, .hammer:
            pelvis.z -= 1.5*mid
            lean = 0.061 - 0.087*p
            flex += 0.077*p - 0.03*drive
            lift = 0.85*p - 0.77*mid
            advance = 1.94*p - 0.83*mid
            pitch = 0.147*mid + 0.025*drive
        case .lateral, .front:
            let side = move == .lateral
            lean = side ? 0.09 + 0.041*mid : 0.063 - 0.078*p
            flex -= 0.034*mid
            lift = (side ? 2.19 : 1.44)*p + 0.25*drive
            advance = side ? -0.8*p : 2.12*p
            pitch = side ? 0.055*mid : 0.088*mid
            yaw = side ? 0.22 : 0.89
            if side { span = 201 }
        case .press:
            lift = 0.8 + 2.94*p
            advance = 0.63 + 0.81*p
            lean = 0.016 - 0.042*mid
            pitch = -0.097*p + 0.042*mid
            span = 201; yaw = 0.18; focus.y = 89
        case .bench:
            pelvis = [0,45,6]; lean = -.pi/2; pitch = -1.46
            turn = 0; headTurn = 0; chestRoll = 0
            flex = -0.042*mid
            advance = 2.1 - 3.1*p
            focus = [0,51,-17]; span = 208; yaw = 1.35; elevation = 0.34
            joints[CompanionBone.bench.rawValue] = tr([0,35,-23])
        case .crunch:
            pelvis = [0,10,0]; lean = -1.435 + 0.335*p
            hipPitch = -0.62 + 0.11*p
            turn = 0; headTurn = 0; chestRoll = 0
            flex = 0.073 + 0.407*p + 0.046*mid
            pitch = lean + flex + 0.24 + 0.12*p + 0.064*mid
            advance = 1.3*p
            focus = [0,41,-19]; span = 206; yaw = 1.03; elevation = 0.24
        case .twist:
            pelvis = [0,10,0]; lean = -0.71 + 0.068*mid
            hipPitch = -0.32
            flex = 0.126 - 0.057*mid
            turn = (2*p-1)*0.94
            chestRoll = -turn*0.13
            headTurn = turn*0.91 + drive*0.085
            pitch = -0.14 + 0.14*abs(turn)
            focus = [0,48,3]; span = 195; yaw = 0.73; elevation = 0.17
        case .squat:
            pelvis = [0,76.95-35*p,-18.7*p-3.3*mid]
            hipPitch = 0.32*p + 0.098*mid
            lean = 0.075 + 0.49*p + 0.089*mid
            turn = 0; chestRoll = 0
            flex -= 0.064*mid + 0.034*drive
            pitch = 0.145*p + 0.046*drive
            headTurn = -0.12
            yaw = 0.88
        case .split:
            pelvis = [-1.42-2.42*p,72.49-30.16*p,-2-3*p+1.1*mid]
            hipPitch = 0.178*p
            hipRoll = 0.046*p
            turn = 0.047 - 0.079*p
            lean = 0.101 + 0.26*p + 0.067*mid
            chestRoll = -0.048*p
            pitch = 0.107*p
            yaw = 0.90
            focus = [0,81,-12]; span = 204 + max(0,tilt)*55
            joints[CompanionBone.bench.rawValue] = tr([0,35,-55]) * ry(.pi/2)
        }
        turn += 0.165*glance
        lean += 0.087*glance
        pitch += 0.576*glance
        headTurn += (-0.13-headTurn)*glance
        let root = tr(pelvis)
        let hipRotation = ry(hipTurn) * rz(hipRoll) * rx(hipPitch)
        let hip = root * hipRotation
        let waist = root * rx(lean) * ry(turn*0.33) * rz(bank)
        let spine = Self.apply(waist,[0,18,0])
        let breathing = quiet ? 0.17*breath : 0.64*breath - 0.53*nod + 0.38*bounce
        let ribs = rx(lean+flex) * ry(turn) * rz(chestRoll)
        let body = tr(spine) * ribs * tr([0,-18+breathing,0])
        pitch += (0.126*nod - 0.052*bounce + 0.019*sin(2.11*t)) * (quiet ? 0.33 : 1)
        let facing = ry(headTurn) * rx(pitch - 0.09) * rz(headRoll)
        let neckAngle = simd_slerp(simd_quatf(ribs), simd_quatf(facing), 0.52)
        let neck = tr(Self.apply(body,[0,42,0])) * M(neckAngle) * tr([0,-42,0])
        let head = tr(Self.apply(neck,[0,48.9,0])) * facing * tr([0,0.9,1.55])
        joints[CompanionBone.hips.rawValue] = hip
        joints[CompanionBone.lumbar.rawValue] = waist
        joints[CompanionBone.jacket.rawValue] = body
        joints[CompanionBone.neck.rawValue] = neck
        joints[CompanionBone.head.rawValue] = head
        let swing = sin(t*2.8)*0.038 + 0.12*bounce - 0.13*nod + sway + 0.11*greeting.settle
        let settle = sin(t*1.73-0.54) + 1.17*greeting.flick
        joints[CompanionBone.bun.rawValue] = head * tr([0,37.61,0.69]) * rz(-0.079) * rx(swing*0.72) * rz(0.056*settle)
        joints[CompanionBone.bob.rawValue] = head * Self.around([0,23,0],rx(swing*0.31) * rz(0.032*settle))
        if elevation+tilt > 0 { joints[CompanionBone.floor.rawValue] = matrix_identity_float4x4 }
        view = rx(elevation+tilt) * ry(yaw+orbit) * tr(-focus)
        // Face the goal controls on the leading side of the settings page.
        if portrait == .goal { view = M(diagonal: [-1,1,1,1]) * view }
        let bar: V = [0,93-29*p,-34+11*p]
        if move == .bench { joints[CompanionBone.bar.rawValue] = tr(bar) }
        let motion = Motion(move: move, time: t, progress: p, mid: mid, drive: drive, air: air,
                            greeting: greeting, glance: glance)
        let shrug = lift + (quiet ? 0 : 0.51*air + 0.57*bounce - 0.46*nod)
        let protraction = advance + (quiet ? 0 : 0.29*air)
        for side: Float in [-1,1] {
            poseLeg(side,motion,turn:turn,weightShift:weightShift)
            poseArm(side,motion,lean:lean,shrug:shrug,advance:protraction,bar:bar,portrait:portrait)
        }
    }

    private struct Motion {
        let move: Move
        let time, progress, mid, drive, air: Float
        let greeting: Greeting
        let glance: Float
    }

    private mutating func poseLeg(_ s: Float, _ motion: Motion, turn: Float, weightShift: Float) {
        let tr = Self.translation, rx = Self.x, ry = Self.y
        let hip = joints[CompanionBone.hips.rawValue]
        let move = motion.move, t = motion.time, p = motion.progress, mid = motion.mid
        let reach = motion.greeting.arm, air = motion.air
        func bone(_ left: CompanionBone, _ right: CompanionBone) -> Int { (s < 0 ? left : right).rawValue }
        let h = Self.apply(hip,[9.35*s,0,0])
        var heel: Float = 0
        var ankle = V(15*s,7.2,0), shoeAngle: Float = 0
        var kneePole = V(0.17*s,0,1)
        switch move {
        case .idle:
            ankle = s < 0 ? [-12.1,7.2,-4.0] : [17,7.2,10.5]
            heel = s > 0 ? 0.22*reach + 0.028*(1+air) : 0.113*weightShift
        case .crunch, .twist:
            ankle = move == .crunch ? V(14*s,7.2,49) : V(9*s,22,63)
            kneePole = [s*0.04,1,0]
            if move == .twist {
                ankle += [1.18*turn, 1.16*mid + 0.83*s*turn, -0.72*s*turn]
                shoeAngle = -0.71 + 0.081*mid + 0.031*s*turn
            }
        case .rest, .bench:
            ankle = [21*s,7.2, move == .bench ? 52 : 32+3*s]
            kneePole = [s*0.22,1,0.38]
            if move == .rest && s > 0 {
                heel = 0.18*reach + 0.14*pow(0.5+0.5*sin(t*4.17),2)
            }
        case .squat:
            ankle.x = 24*s
            kneePole.x = (0.34+0.106*mid)*s
        case .split:
            ankle = s < 0 ? [-13,7.2,27] : [13,42.37,-60]
            if s > 0 { kneePole = [0,-1,0.27]; heel = 0.32 + 0.33*p }
        default: break
        }
        let toeOut = s*(move == .idle ? 0.29 : 0.16)
        let shoeSize = M(diagonal:[1.25,1,1.12,1])
        let sole = tr(ankle) * ry(toeOut) * rx(shoeAngle)
        // Rock the heel about the ball of the foot, keeping the toe box planted.
        let shoe = sole * Self.around([0,-7,9],rx(heel))
        ankle = Self.apply(shoe,.zero)
        joints[bone(.leftShoe,.rightShoe)] = shoe * shoeSize
        joints[bone(.leftToe,.rightToe)] = sole * shoeSize
        let knee = Self.bend(h,ankle,kneePole,36,36)
        let leg = Self.link(h,knee,36)
        joints[bone(.leftThigh,.rightThigh)] = leg
        let seam = bone(.leftWaist,.rightWaist)
        let turnLeg = simd_quatf(from: V(0,-1,0), to: simd_normalize(knee-h))
        let neutral = simd_quatf(hip)
        for i in 0..<4 {
            joints[seam+i] = tr(h) * M(simd_slerp(neutral, turnLeg, Float(i)*0.25))
        }
        joints[bone(.leftCalf,.rightCalf)] = Self.link(knee,ankle,36)
        hinge(s < 0 ? .leftKneeTop : .rightKneeTop,
              joints[bone(.leftThigh,.rightThigh)], joints[bone(.leftCalf,.rightCalf)])
    }

    private mutating func poseArm(_ s: Float, _ motion: Motion, lean: Float, shrug: Float,
                                  advance: Float, bar: V, portrait: Portrait) {
        func bone(_ left: CompanionBone, _ right: CompanionBone) -> Int { (s < 0 ? left : right).rawValue }
        let tr = Self.translation, rx = Self.x, ry = Self.y, rz = Self.z
        let move = motion.move, t = motion.time, p = motion.progress, mid = motion.mid
        let greeting = motion.greeting, reach = greeting.arm, glance = motion.glance
        let drive = motion.drive, air = motion.air
        let body = joints[CompanionBone.jacket.rawValue]
        let waist = joints[CompanionBone.lumbar.rawValue]
        let head = joints[CompanionBone.head.rawValue]
        let raise = shrug + (s > 0 ? 2.41*reach : -0.71*reach)
        let forward = advance + (s > 0 ? 1.4*reach : 0)
        let collar = body * Self.around([0,37,0],rz(s*raise/16.7) * ry(-s*forward/16.7))
        joints[bone(.leftClavicle,.rightClavicle)] = collar
        let shoulder = Self.apply(collar,[16.7*s,37,0])
        var wrist: V, elbow: V
        var palm: M?
        var watch: M?
        var gripAxis: V?
        var gripDirection: V?
        var curl: Float = 0.43, fan: Float = 0.01
        switch move {
        case .idle where portrait == .goal:
            if s < 0 {
                wrist = Self.apply(body,[3,25+air*0.44,31])
                elbow = Self.bend(shoulder,wrist,[-0.55,-1,0.20],25,25)
                let reading = Self.grasp(elbow,direction:wrist-elbow,axis:[0,-1,-0.66])
                watch = reading
                palm = tr(wrist) * M(simd_quatf(reading)) * ry(1.47) * rx(-0.16)
                curl = 0.67
            } else {
                // The watch arm is solved first. Follow its face during the tap
                // so that the fingertip stays aligned even while breathing.
                let dial = Self.apply(joints[CompanionBone.leftForearm.rawValue],[-5.38,-21.58,0.23])
                let press = max(Self.pulse(t,0.23,0.57,0.64,1),Self.pulse(t,3.9,4.25,4.34,4.75))
                let point = rz(-1.09 + 0.17*press) * ry(0.54) * rx(-0.12)
                let tip = dial + V(0,0.96+2.5*(1-press),0.48)
                wrist = tip - Self.apply(point,[4.4,-11,0.86])
                elbow = Self.bend(shoulder,wrist,[0.77,-1,0.05],25,25)
                palm = tr(wrist) * point
                curl = 1.1
                fan = 0.72
            }
        case .idle where portrait == .writing:
            let pen = joints[CompanionBone.pen.rawValue], board = joints[CompanionBone.clipboard.rawValue]
            let grip = s < 0 ? Self.apply(pen,[0,7,0]) : Self.apply(board,[13,-2,0])
            let direction = simd_normalize(V(-s,0.19,0.58))
            wrist = grip - 3*direction
            elbow = Self.bend(shoulder,wrist,[s*0.72,-1,-0.34],25,25)
            gripDirection = direction
            let axis = (s < 0 ? pen : board).columns.1
            gripAxis = V(axis.x,axis.y,axis.z)
        case .bench:
            wrist = bar + V(s*29,-3,0)
            elbow = Self.bend(shoulder,wrist,[s,-1,0.52],25,25)
            gripAxis = [1,0,0]
            gripDirection = [0,1,0]
        case .press:
            let width = 23.9 - 5.35*p + 2.02*mid
            wrist = shoulder + V(s*width,8+37.6*p,6.7-4*p+1.16*mid)
            elbow = Self.bend(shoulder,wrist,[s,-0.62,-0.57+0.28*p],25,25)
            gripAxis = [1,0,s*(0.26-0.18*p)]
            gripDirection = simd_normalize(wrist-elbow) + [0,1.64,0]
        case .curl, .hammer:
            // Tuck the elbows on the way up. Only the regular curl
            // supinates the forearm as the weights clear the thighs.
            let a = 0.29 + 2.09*p
            let tuck = 6.12 - 2.15*mid
            let forward = 0.93 + 4.76*p*p - 1.2*mid + 0.63*drive
            elbow = shoulder + 25*simd_normalize(V(s*tuck,-24,forward))
            let out = s*(0.126 - 0.27*p + 0.013*drive)
            wrist = elbow + 25*simd_normalize(V(out,-cos(a),sin(a)))
            let roll = move == .hammer ? 1.49-0.072*p : 0.98*(1-p)*(1-p)+0.04
            gripAxis = [cos(roll),s*sin(a)*sin(roll),s*cos(a)*sin(roll)]
        case .lateral, .front:
            let lateral = move == .lateral
            let a = 0.139 + (lateral ? 1.415 : 1.31)*p
            let path: V = lateral ? [s*0.988,0,0.155] : [s*0.084,0,0.996]
            let upper = path*sin(a) + V(s*(lateral ? 0 : 0.208*(1-p)), -cos(a),0)
            elbow = shoulder + 25*simd_normalize(upper)
            let follow = a + (lateral ? -0.079 : 0.14) - 0.063*mid*drive
            let bend: V = lateral ? [0,-cos(follow),0.176+0.093*mid] : [s*(0.16-0.32*p),-cos(follow),0]
            wrist = elbow + 25*simd_normalize(path*sin(follow)+bend)
            gripAxis = lateral ? V(0.21,0.056*s,-s) : V(1,0.11*s,s*(0.55-0.52*p))
        case .squat:
            let weight = body * tr([0,27.6+1.04*p,25.3+1.43*mid]) * rx(-lean*0.76)
            wrist = Self.apply(weight,[s*5.2,1.76,-1.54])
            elbow = Self.bend(shoulder,wrist,[s*(0.45+0.26*p),-1,-0.21],25,25)
            if s < 0 { joints[CompanionBone.leftBell.rawValue] = weight * rz(.pi/2) }
        case .crunch:
            wrist = Self.apply(head,[s*23.3,6,5.3])
            let pole = Self.apply(body,[s*(1.2-0.51*p),-0.36,0.77+0.4*p]) - Self.apply(body,.zero)
            elbow = Self.bend(shoulder,wrist,pole,25,25)
            var hand = head * rz(.pi + s*0.31) * ry(1.39*s)
            hand.columns.3 = SIMD4(wrist,1)
            palm = hand
            curl = 0.24
        case .twist, .split:
            let hands: V = move == .twist
                ? [s*4.12+1.6*drive,16+7.1*mid,36+3.46*mid]
                : [s*4.28,30+2.19*p,23.4+2.16*mid]
            wrist = Self.apply(body,hands)
            let pole = Self.apply(body,[s*0.56,-1,-0.32]) - Self.apply(body,.zero)
            elbow = Self.bend(shoulder,wrist,pole,25,25)
        case .idle, .rest:
            if s < 0 {
                // Turn the watch towards the face before lowering the arm.
                let start = move == .idle ? Self.apply(waist,[-20.74,7.68,5.49]) : V(-20.8,55.46,25.5)
                let target = Self.apply(body,[1.7,31.2,32.1])
                wrist = start + (target-start)*glance + V(0,0,9.58*glance*(1-glance))
                let pole = V(-1+0.54*glance,-0.51-0.49*glance,-0.37+0.51*glance)
                elbow = Self.bend(shoulder,wrist,pole,25,25)
                let relaxed = move == .idle ? rz(0.36+0.056*air) * ry(1.01) * rx(0.17)
                                            : rx(-1.38+0.052*air) * ry(2.5)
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
                curl = 0.26 + 0.48*glance
            } else {
                let sitting = move == .rest
                let lift = greeting.wave
                let arm = 0.223 + 0.027*air + 0.941*reach + 0.082*greeting.sweep
                let raise = sitting ? 0.32 : -0.043 + 0.073*sin(t*2.04)
                let swing = raise + (0.317-raise)*reach - 0.12*greeting.prepare
                let upper = V(sin(arm),-cos(arm),swing)
                elbow = shoulder + 25*simd_normalize(upper)
                let start = sitting ? 1.38 : 0.213 + 0.061*sin(2.04*t-0.39)
                let angle = start + (2.91-start)*lift - 0.063*greeting.settle
                let sweep = 0.041 + 0.13*lift + 0.251*greeting.sweep
                let lower = rz(sweep) * rx(-angle)
                wrist = elbow + Self.apply(lower,[0,-25,0])
                let twist: Float = sitting ? -2.49 : -1.29
                let roll = twist + (-2.89 - twist)*greeting.open
                let flick = 0.296*greeting.flick + 0.086*lift
                let fold = 0.107 + 0.11*greeting.settle - 0.096*greeting.open
                palm = tr(wrist) * rz(sweep+flick) * rx(fold-angle) * ry(roll)
                curl = 0.53 + 0.24*greeting.prepare - 0.441*greeting.open - 0.071*greeting.flick
                fan = (1.21 + 0.18*sin(t*11.5-1.91))*greeting.open
            }
        }

        let upper = Self.link(shoulder,elbow,25)
        let lower = Self.link(elbow,wrist,25)
        joints[bone(.leftArm,.rightArm)] = upper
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
            openHand(s,palm,curl:curl,fan:fan,time:t,pointing:portrait == .goal && s > 0)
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
