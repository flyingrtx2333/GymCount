import simd
import Foundation

struct CompanionPose {
    enum Portrait: Equatable {
        case standard, writing, goal, response(CompanionGesture)

        var gesture: CompanionGesture? {
            switch self {
            case .standard: .wave
            case .response(let gesture): gesture
            case .goal, .writing: nil
            }
        }
    }
    typealias V = SIMD3<Float>
    typealias M = simd_float4x4
    enum Move: String, CaseIterable {
        case idle, rest, curl = "bicep_curl", hammer = "hammer_curl", press = "dumbbell_shoulder_press"
        case lateral = "lateral_raise", front = "front_raise", squat, split = "bulgarian_split_squat"
        case bench = "bench_press", crunch, twist = "russian_twist"
    }

    let character: CompanionCharacter
    let move: Move
    var joints = [M](repeating: M(diagonal: [0,0,0,1]), count: CompanionBone.allCases.count)
    var view = matrix_identity_float4x4
    var span: Float = 195
    var palmCue: CompanionRestMotion.PalmCue?
    var palmFocus: Float = 0
    var blink = SIMD2<Float>.zero
    var smile: Float = 0
    var clothSupport: Float = 0.6
    var features = SIMD4<Float>.zero  // gaze X/Y, brow lift, jaw opening
    var dynamics = CompanionDynamics.Deformation()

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

    struct Motion {
        let move: Move
        let time, progress, mid, drive, air: Float
        let editAge: Float
        let greeting: Greeting
        let glance: Float
        let relaxedStance: Bool
        let social: Social?
        let rest: CompanionRestMotion?
    }

    init(_ move: Move, character: CompanionCharacter, progress: Float, time t: Float = 0, tap: Float = 12,
         rep: Float = 12, sway: Float = 0, orbit: Float = 0, tilt: Float = 0,
         portrait: Portrait = .standard, faceTime: Float? = nil, editAge: Float = 12, social: Social? = nil,
         rest: CompanionRestMotion? = nil, training: Bool = false, reaction: CompanionTrainingMotion? = nil,
         framePalm: Bool = true) {
        let social = rest?.social ?? social
        self.character = character
        self.move = move
        let gesture = move == .idle || social != nil ? portrait.gesture ?? .wave : .wave
        let portrait: Portrait = portrait.gesture == nil ? portrait : .standard
        let relaxedStance = character == .feiyu && move == .idle && portrait == .standard
        let extraLeg = character.thighLength + character.shinLength - 72
        let extraHeight = extraLeg + character.spineExtension
        let tr = Self.translation, rx = Self.x, ry = Self.y, rz = Self.z
        let pulse = Self.pulse
        let p = min(1,max(0,progress))
        let life = faceTime ?? t
        let phase = social == nil ? t*2.14 : t*(character == .xinglan ? 1.63 : 2.03)
        let breath = 0.5-0.5*cos(phase)
        let nod = max(pulse(tap,0,0.18,0.22,0.45),pulse(rep,0,0.14,0.21,0.43))
        let bounce = max(pulse(tap,0.22,0.42,0.55,0.89),pulse(rep,0.22,0.42,0.5,0.82))
        let greeting = Greeting(move,t,tap,gesture:gesture,automaticWave:social == nil)
        let floorPose = move == .crunch || move == .twist
        if move == .rest || move == .bench { clothSupport = 35.6 }
        let quiet = floorPose || move == .bench
        let lowerBody = move == .squat || move == .split
        let drive = min(1,max(-1,sway / (lowerBody ? 0.34 : 0.11)))
        let mid = 4*p*(1-p)
        let weightShift = pulse(t.truncatingRemainder(dividingBy: 13.6),1.38,3.12,3.69,5.23)
        let glance: Float
        if let social {
            glance = social.glance
        } else if move == .idle || move == .rest {
            let clock = (t + (move == .rest ? 6.1 : 0)).truncatingRemainder(dividingBy: 13.6)
            glance = pulse(clock,8.84,9.55,10.68,11.39) * (1-greeting.arm)
        } else {
            glance = 0
        }
        let air = sin(phase - 0.71)*(1 + (reaction?.breath ?? 0))
        let reach = greeting.arm
        let standingHeight: Float = 78.8 + extraLeg - 0.21*breath
        var pelvis: V = [0.69*sin(1.37*t),standingHeight,-0.36]
        var focus: V = [0,90.8,0]
        span = 196
        var lean: Float = 0.035, turn: Float = 0.018*sin(t*1.8), pitch: Float = 0
        var flex: Float = -0.044 - 0.021*air
        var bank: Float = 0, hipRoll: Float = 0, hipTurn: Float = 0, hipPitch: Float = 0
        var chestRoll: Float = 0.01*sin(t*1.24)
        var yaw: Float = 0.42, elevation: Float = 0.085
        var headTurn: Float = -0.21 + 0.046*sin(1.6*t), headRoll: Float = 0
        var lift: Float = 0, advance: Float = 0
        let seconds = life.truncatingRemainder(dividingBy: 11.6)
        let checking = pulse(editAge,0,0.38,0.78,1.2)
        let lookUp = (1-checking) * max(pulse(seconds,1.16,1.9,3.31,3.96),pulse(seconds,6.75,7.38,8.72,9.45))
        switch move {
        case .idle where portrait == .goal:
            focus = [0,131.5 + extraHeight,0]
            span = 81
            yaw = 0.20
            elevation = 0.04
            turn = 0.10
            lean = 0.08
            headTurn = 0.11 - 0.31*lookUp
            pitch = 0.445 - 0.414*lookUp
            headRoll = 0.052*lookUp
        case .idle where portrait == .writing:
            focus = [0,132 + extraHeight,0]
            span = 81
            yaw = -0.17
            elevation = 0.045
            turn = -0.12
            lean = 0.07
            headTurn = -0.19 + 0.36*lookUp
            pitch = 0.43 - 0.37*lookUp
            headRoll = -0.055*lookUp
            // The pen tip follows the page, then lifts as the writer looks up.
            let board = tr([0,105+extraHeight+0.55*breath,30]) * ry(-0.13) * rx(0.79) * rz(0.07)
            let x = -5.5 + 2.1*sin(2.92*t) + 0.41*sin(15*t)
            let y = 4 + 0.64*sin(13*t)
            joints[CompanionBone.clipboard.rawValue] = board
            joints[CompanionBone.pen.rawValue] = board * tr([x,y,-0.93-1.6*lookUp]) * rx(-1.06) * rz(0.51+0.055*sin(9*t))
        case .idle:
            let dip = greeting.prepare*2.85 + greeting.settle*1.16
            pelvis = [-3.7 + 7.8*weightShift - 1.52*reach + 0.67*sin(t*1.43),
                      77.85 + extraLeg + 0.23*air - dip + 0.18*reach, -0.7+1.2*weightShift]
            lean = 0.024 + 0.046*dip - 0.042*reach
            if relaxedStance {
                pelvis.x *= 0.74
                pelvis.y += 1.1
                // Lift through the lower spine and let the rib cage settle back.
                lean += 0.042
                flex -= 0.068
                lift = -1.28 + 0.56*reach
                advance = 0.14
            }
            hipRoll = 0.011*pelvis.x
            hipTurn = 0.085 - 0.14*weightShift
            bank = pelvis.x*0.016
            chestRoll = -hipRoll*0.86 - reach*0.053 + 0.023*air
            turn = -0.12 - 0.19*reach + 0.27*weightShift + 0.064*sin(t*1.83)
            flex += 0.061*reach
            headTurn = -0.264 + 0.31*weightShift - 0.118*reach + 0.081*sin(t*1.9)
            headRoll = 0.072*reach + 0.022*greeting.flick - 0.047*weightShift
            pitch = 0.087*weightShift + 0.041*greeting.settle
            smile = max(smile,0.86*greeting.open)
            let emotion = greeting.expression
            advance += emotion.forward
            pitch += emotion.nod
            headRoll += emotion.tilt
            lean += emotion.lean
            chestRoll += emotion.roll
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
            if framePalm, let rest, rest.closeUp > 0 {
                // Slide the framing between face and palm while keeping the
                // same orthographic scale for the model and touch projection.
                let u = rest.closeUp
                // Leave room on the leading side for Xinglan's ponytail.
                focus += V(5.8,24,24)*u
                span /= 1 + 1.10*u
                yaw -= 0.21*u
                elevation -= 0.06*u
                palmCue = rest.palmCue
                palmFocus = u
            }
            joints[CompanionBone.bench.rawValue] = tr([0,35,-12]) * ry(.pi/2)
            if let u = rest?.standing, u > 0 {
                // Transfer weight over the planted feet before extending
                // the knees. The bench and bottle stay in world space.
                let brace = 4*u*(1-u)
                pelvis.y += u*(49.4+0.24*air) + (rest?.flight ?? 0) - (rest?.crouch ?? 0)
                pelvis.z += 41*u+3.5*brace
                lean += 0.36*brace + (0.054-lean)*u
                flex *= 1-u
                pitch += 0.12*brace-0.07*u
                headTurn += 0.14*u
                focus += V(0,20,41)*u
                // Keep the far end of the bench in view on a steep orbit.
                span += (20 + abs(tilt)*130)*u
                yaw -= 0.20*u
            }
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
            yaw = side ? 0.22 : 0.82
            if !side { elevation = 0.23 }
            if side { span = 201 }
        case .press:
            lift = 0.8 + 2.94*p
            advance = 0.63 + 0.81*p
            lean = 0.016 - 0.042*mid
            pitch = -0.097*p + 0.042*mid
            span = 220; yaw = 0.18; focus.y = 102.5
        case .bench:
            pelvis = [0,45,6]; lean = -.pi/2; pitch = -1.46
            turn = 0; headTurn = 0; chestRoll = 0
            flex = -0.042*mid
            advance = 2.1 - 3.1*p
            // Look down the shaft just enough to separate the near plate
            // from the wrist without losing the feet or the top of the lift.
            focus = [0,51,-17]; span = 208 + max(0,tilt)*27
            yaw = 0.76; elevation = 0.70
            joints[CompanionBone.bench.rawValue] = tr([0,35,-23])
        case .crunch:
            pelvis = [0,10,0]; lean = -1.435 + 0.335*p
            hipPitch = -0.62 + 0.11*p
            turn = 0; headTurn = 0; chestRoll = 0
            flex = 0.073 + 0.407*p + 0.046*mid
            pitch = lean + flex + 0.24 + 0.12*p + 0.064*mid
            advance = 1.3*p
            focus = [0,41,-19]; span = 206; yaw = 0.73; elevation = 0.28
        case .twist:
            pelvis = [0,10,0]; lean = -0.71 + 0.068*mid
            hipPitch = -0.32
            flex = 0.126 - 0.057*mid
            turn = (2*p-1)*0.94
            chestRoll = -turn*0.13
            headTurn = turn*0.91 + drive*0.085
            pitch = -0.14 + 0.14*abs(turn)
            focus = [0,48,3]; span = 195; yaw = 0.14; elevation = 0.32
        case .squat:
            pelvis = [0,77.3+extraLeg-43.2*p,-22.8*p-4*mid]
            hipPitch = 0.32*p + 0.098*mid
            lean = 0.075 + 0.49*p + 0.089*mid
            turn = 0; chestRoll = 0
            flex -= 0.064*mid + 0.034*drive
            pitch = 0.145*p + 0.046*drive
            headTurn = -0.12
            yaw = 0.88
        case .split:
            pelvis = [-1.42-2.42*p,72.49-30.16*p,-2-3*p+1.1*mid]
            pelvis.y += extraLeg*(1-0.2*p)
            hipPitch = 0.178*p
            hipRoll = 0.046*p
            turn = 0.047 - 0.079*p
            lean = 0.101 + 0.26*p + 0.067*mid
            chestRoll = -0.048*p
            pitch = 0.107*p
            yaw = 1.27
            focus = [0,85,-12]; span = 212 + max(0,tilt)*55
            joints[CompanionBone.bench.rawValue] = tr([0,35,-55]) * ry(.pi/2)
        }
        animateFace(time: life, portrait: portrait, lookingUp: lookUp, glance: glance,
                    tap: tap, rep: rep, effort: p, checking: checking)
        express(time: life, portrait: portrait, tap: tap, rep: rep, effort: p,
                greeting: greeting, lookingUp: lookUp, glance: glance)
        if gesture != .wave { react(to: greeting) }
        if let social {
            let attitude = expressSocial(social)
            headRoll += social.tilt + attitude.x
            headTurn += social.turn + attitude.y
            pitch += social.nod + attitude.z
            lift += social.shrug
            advance += social.forward
            if relaxedStance { pelvis.y += social.heel*8.2 }
        }
        if let rest { restExpression(rest) }
        if training {
            train(reaction, effort: p, rep: rep, pitch: &pitch, headTurn: &headTurn, roll: &headRoll)
        }
        if life > t {
            // Keep the main gesture settled. Only small movements accompany the eyes.
            let idle = life - t
            headTurn += 0.041*sin(1.65*idle)
            pitch += 0.033*sin(2.1*idle)
        }
        turn += 0.165*glance
        lean += 0.087*glance
        pitch += 0.576*glance
        headTurn += (-0.13-headTurn)*glance
        let hipRotation = ry(hipTurn) * rz(hipRoll) * rx(hipPitch)
        if relaxedStance {
            pelvis.y = supportedHeight(pelvis, rotation: hipRotation, heel: social?.heel ?? 0)
        }
        let root = tr(pelvis)
        let hip = root * hipRotation
        let waist = root * rx(lean) * ry(turn*0.33) * rz(bank)
        // Add length along the lower spine. The shoulder, neck and props
        // then follow the rib cage through bends and floor exercises.
        let spine = Self.apply(waist,[0,18+character.spineExtension,0])
        let breathing = quiet ? 0.17*breath : 0.64*breath - 0.53*nod + 0.38*bounce
        let ribs = rx(lean+flex) * ry(turn) * rz(chestRoll)
        let body = tr(spine) * ribs * tr([0,-18+breathing,0])
        pitch += (0.126*nod - 0.052*bounce + 0.019*sin(2.11*t)) * (quiet ? 0.33 : 1)
        let scale = character.headScale
        // Flex at the base of the neck first. Resolve the remaining
        // rotation at the base of the skull, behind and below the ears.
        var facing = ry(headTurn) * rx(pitch - 0.035) * rz(headRoll)
        if move == .twist {
            // A reclined torso turns about its own spine. A world-space
            // yaw here forces the neck sideways as the shoulders rotate.
            facing = ribs * ry(headTurn-turn) * rx(0.72*(pitch-lean-flex)-0.035) * rz(headRoll)
        } else if move == .squat || move == .rest {
            // Soften the counter-rotation against a forward lean.
            facing = M(simd_slerp(simd_quatf(facing),simd_quatf(ribs),0.25))
        }
        let neckTilt = simd_slerp(simd_quatf(ribs), simd_quatf(facing), 0.32)
        // Follow the forward slope of the track collar without tipping the face.
        let base: V = [0,44.8,relaxedStance ? 1.04 : 0]
        let hinge: V = [0,53.6,0.04]
        let pivot = Self.apply(body,base) + neckTilt.act(hinge-base)
        let neck = tr(pivot) * facing * tr(-hinge)
        let chin = neck * tr([0,49.24,0.91])
        let head = chin * M(diagonal: [scale,scale,scale,1])
        joints[CompanionBone.hips.rawValue] = hip
        joints[CompanionBone.lumbar.rawValue] = waist
        joints[CompanionBone.jacket.rawValue] = body
        joints[CompanionBone.neck.rawValue] = neck
        joints[CompanionBone.head.rawValue] = head
        joints[CompanionBone.bun.rawValue] = head * tr(CompanionBone.crown) * rz(-0.079)
        joints[CompanionBone.bob.rawValue] = head
        if elevation+tilt > 0 { joints[CompanionBone.floor.rawValue] = matrix_identity_float4x4 }
        view = rx(elevation+tilt) * ry(yaw+orbit) * tr(-focus)
        // Face the goal controls on the leading side of the settings page.
        if portrait == .goal { view = M(diagonal: [-1,1,1,1]) * view }
        // The wrists follow the same bar. Leave a soft bend at the top.
        let bar: V = [0,100-36*p,-34+11*p]
        if move == .bench { joints[CompanionBone.bar.rawValue] = tr(bar) }
        let motion = Motion(move: move, time: t, progress: p, mid: mid, drive: drive, air: air,
                            editAge: editAge, greeting: greeting, glance: glance, relaxedStance: relaxedStance,
                            social: social, rest: rest)
        let shrug = lift + (quiet ? 0 : 0.51*air + 0.57*bounce - 0.46*nod)
        let protraction = advance + (quiet ? 0 : 0.29*air)
        for side: Float in [-1,1] {
            poseLeg(side,motion,turn:turn,weightShift:weightShift)
            poseArm(side,motion,lean:lean,shrug:shrug,advance:protraction,bar:bar,portrait:portrait)
        }
    }
}
