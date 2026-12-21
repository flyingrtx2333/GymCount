// Run ./scripts/check.sh companion from the repo root.
import Foundation
import simd

@main enum VerifyCompanion3D {
    // Each continuous limb should meet the unmodified hand or shoe even
    // when the elbow is fully folded or the knee points away from the camera.
    static func verifyAttachments(_ pose: CompanionPose) {
        func check(_ bend: CompanionBone, _ lower: CompanionBone,
                   _ skin: CompanionBone, _ end: CompanionBone, _ length: Float) {
            let joints = pose.joints
            let pivot = joints[bend.rawValue].columns.3
            let extremity = joints[skin.rawValue] * SIMD4(0, -length, 0, 1)
            precondition(simd_distance(pivot, joints[lower.rawValue].columns.3) < 0.001, "\(bend) shifted")
            precondition(simd_distance(extremity, joints[end.rawValue].columns.3) < 0.001, "\(end) detached")
        }
        let left: CompanionBone = pose.joints[CompanionBone.leftPalm.rawValue].columns.1 == .zero
            ? .leftHand : .leftPalm
        let right: CompanionBone = pose.joints[CompanionBone.rightPalm.rawValue].columns.1 == .zero
            ? .rightHand : .rightPalm
        check(.leftElbow, .leftForearm, .leftRadius, left, 25)
        check(.rightElbow, .rightForearm, .rightRadius, right, 25)
        check(.leftKnee, .leftCalf, .leftShin, .leftShoe, pose.character.shinLength)
        check(.rightKnee, .rightCalf, .rightShin, .rightShoe, pose.character.shinLength)
    }

    // Replay at 60 Hz. In addition to full reps, include the automatic wave,
    // the watch glance and a tap interrupting that glance.
    static func verifyMotion(_ character: CompanionCharacter) {
        var total = 0
        for move in CompanionPose.Move.allCases {
            let casual = move == .idle || move == .rest
            let anchor = CompanionPose(move,character:character,progress:0)
            let taps: [Float] = casual ? [0.32,move == .idle ? 9.69 : 3.59] : [0.27]
            for tap in taps {
                var previous = anchor
                for i in 1...(casual ? 840 : 240) {
                    let t = Float(i)/60
                    let p = 0.5-0.5*cos(.pi*t)
                    let swing: Float = move == .squat || move == .split ? 0.34 : 0.11
                    let pose = CompanionPose(move,character:character,progress:p,time:t,tap:t-tap,rep:casual ? 12 : t-1,
                                             sway:casual ? 0 : swing*sin(.pi*t))
                    verifyAttachments(pose)
                    func frame(_ b: CompanionBone) -> simd_float4x4 { pose.joints[b.rawValue] }
                    for bone in CompanionBone.allCases {
                        let now = frame(bone), last = previous.joints[bone.rawValue]
                        for axis in 0..<3 {
                            precondition(simd_distance(now[axis],last[axis]) < 0.45,
                                         "\(move) \(bone) flipped at frame \(i)")
                        }
                    }
                    for bone in [CompanionBone.leftCalf,.rightCalf,.leftRadius,.rightRadius] {
                        precondition(abs(simd_length(frame(bone).columns.1)-1) < 0.001,
                                     "\(move) \(bone) stretched at frame \(i)")
                    }
                    if move != .twist {
                        for toe in [CompanionBone.leftToe,.rightToe] {
                            let point = SIMD4<Float>(0,-7,12,1)
                            let planted = anchor.joints[toe.rawValue] * point
                            precondition(simd_distance(frame(toe)*point,planted) < 0.001, "\(move) foot slipped")
                            let height: Float = move == .split && toe == .rightToe ? 35.2 : 0
                            precondition(abs(planted.y-height) < 0.5, "\(move) lost contact")
                        }
                    }
                    if [.curl,.hammer,.press,.lateral,.front,.bench].contains(move) {
                        if move == .bench && p < 0.001 {
                            for (arm,radius) in [(CompanionBone.leftArm,CompanionBone.leftRadius),(.rightArm,.rightRadius)] {
                                let extensionAngle = simd_dot(frame(arm).columns.1,frame(radius).columns.1)
                                precondition(extensionAngle > 0.7 && extensionAngle < 0.9999, "Bench lockout")
                            }
                        }
                        for (hand,bell) in [(CompanionBone.leftHand,CompanionBone.leftBell),(.rightHand,.rightBell)] {
                            let grip = frame(hand)*SIMD4(0,-3,0,1)
                            let handle = move == .bench
                                ? frame(.bar)*SIMD4(hand == .leftHand ? -29 : 29,0,0,1)
                                : frame(bell).columns.3
                            precondition(simd_distance(grip,handle) < 0.001, "\(move) lost grip")
                        }
                    }
                    previous = pose
                    total += 1
                }
            }
        }
        print("PASS \(total) motion frames at 60 Hz")
    }

    static func verifyHandShape(_ character: CompanionCharacter) {
        var spread: [Float] = []
        for frame in 0...180 {
            let pose = CompanionPose.Preview.wave.sample(character: character, time: Float(frame)/60, orbit: 0)
            for side: Float in [-1,1] {
                let wrist = pose.joints[(side < 0 ? CompanionBone.leftPalm : .rightPalm).rawValue]
                func pad(_ index: Int) -> SIMD4<Float> {
                    let digit = CompanionDigit(side,index)
                    return wrist.inverse * pose.joints[digit.end.rawValue] * SIMD4(digit.pad,1)
                }
                if side > 0 && (48...88).contains(frame) {
                    let width = pad(3).x - pad(0).x
                    precondition((6...8.5).contains(width), "Wave spread outside the relaxed range")
                    spread.append(width)
                    precondition(pad(0).z > pad(3).z, "Little finger should curl more than index")
                }
                if frame == 180 && (side > 0 || character == .feiyu) {
                    precondition(pad(0).z > pad(3).z && pad(3).z > 1.6, "Straight fingers at rest")
                }
            }
        }
        precondition(spread.max()! - spread.min()! > 0.12, "Rigid wave")
    }

    static func verifyReactions(_ character: CompanionCharacter) {
        verifyHandShape(character)
        let palm = CompanionBone.rightPalm.rawValue
        for gesture in CompanionGesture.allCases {
            let portrait = CompanionPose.Portrait.response(gesture)
            var clock = CompanionGreetingClock()
            clock.update(playing: true, request: 0, portrait: portrait)
            var previous: CompanionPose?
            var peak: Float = 0
            for frame in 0...330 {
                let pose = clock.sample(character: character, resting: false, at: Double(frame)/60, portrait: portrait)
                verifyAttachments(pose)
                let wrist = pose.joints[palm].columns.3
                let projected = pose.view * wrist
                precondition(abs(projected.x) < pose.span/3.76, "Greeting clipped: \(gesture)")
                precondition(pose.smile.isFinite && pose.features.w >= 0 && pose.features.w <= 1)
                if let previous {
                    peak = max(peak, simd_distance(previous.joints[palm].columns.3, wrist))
                }
                if frame == 54 {
                    switch gesture {
                    case .heart: precondition(abs(projected.x) < 19 && pose.blink.y > 0.7)
                    case .victory: precondition(pose.blink.x - pose.blink.y > 0.65)
                    case .highFive: precondition(wrist.z > 30)
                    case .fistPump: precondition(wrist.y > 121)
                    case .nod: precondition(pose.blink.y > 0.7)
                    case .wave: break
                    }
                }
                previous = pose
            }
            precondition(peak < 8 && clock.gestureFinished, "\(character) \(gesture) wrist step \(peak)")
            clock.update(playing: false, request: 2, portrait: portrait)
            let frozen = clock.sample(character: character, resting: false, at: nil, portrait: portrait)
            let idle = CompanionPose(.idle, character: character, progress: 0)
            precondition(simd_distance(frozen.joints[palm].columns.3, idle.joints[palm].columns.3) < 0.01)
        }
        var clock = CompanionGreetingClock()
        let wave = CompanionPose.Portrait.response(.wave)
        clock.update(playing: true, request: 0, portrait: wave)
        var last: SIMD4<Float>?
        for i in 0...210 {
            let next = i < 40 ? wave : CompanionPose.Portrait.response(.heart)
            clock.update(playing: true, request: i < 40 ? 0 : min(i-39,4), portrait: next)
            let result = clock.sample(character: character, resting: false, at: Double(i)/60, portrait: next)
            let wrist = result.joints[palm].columns.3
            if let last { precondition(simd_distance(wrist,last) < 8, "Tap jumped at \(i) by \(simd_distance(wrist,last))") }
            if i == 198 { precondition(abs((result.view*wrist).x) < 19) }
            last = wrist
        }
        print("PASS six welcome reactions, shoulder and wrist continuity, queued taps and reduced motion")
    }

    static func verifyWelcome(_ character: CompanionCharacter) {
        verifyReactions(character)
        for resting in [false, true] {
            var clock = CompanionGreetingClock()
            clock.update(playing: true, request: 0)
            let initial = clock.sample(character: character, resting: resting, at: 60)
            let hand = CompanionBone.rightPalm.rawValue
            let first = initial.joints[hand].columns.3
            // A long wait between the first two frames cannot consume the whole greeting.
            _ = clock.sample(character: character, resting: resting, at: 80)
            var highest = first.y
            var smiled = false, winked = false
            for frame in 1...324 {
                if frame == 49 { clock.update(playing: true, request: 1) }
                let pose = clock.sample(character: character, resting: resting, at: 80 + Double(frame)/60)
                verifyAttachments(pose)
                let height = pose.joints[hand].columns.3.y
                if frame == 49 { precondition(height > first.y + 30, "Tap interrupted wave") }
                if frame == 186 { precondition(clock.cadence == .resting) }
                highest = max(highest, height)
                smiled = smiled || pose.smile > 0.9
                winked = winked || pose.blink.x - pose.blink.y > 0.9
            }
            precondition(highest > first.y + 30 && smiled && winked && clock.gestureFinished)
            precondition(clock.cadence == .settled)
            precondition(clock.cadence.fps(lowPower:false,thermal:.nominal) == 20)
            precondition(clock.cadence.fps(lowPower:true,thermal:.nominal) == 15)
            clock.update(playing: true, request: 2)
            precondition(!clock.gestureFinished && clock.cadence == .moving)
            precondition(clock.cadence.fps(lowPower:false,thermal:.nominal) == 60)
            precondition(clock.cadence.fps(lowPower:true,thermal:.nominal) == 30)
            precondition(clock.cadence.fps(lowPower:false,thermal:.serious) == 30)
            precondition(clock.cadence.fps(lowPower:false,thermal:.critical) == 15)
            _ = clock.sample(character: character, resting: resting, at: 99)
            _ = clock.sample(character: character, resting: resting, at: 99.05)
            clock.update(playing: false, request: 2)
            let still = clock.sample(character: character, resting: resting, at: nil)
            precondition(simd_distance(first, still.joints[hand].columns.3) < 0.001)
        }
        var cheer = CompanionGreetingClock()
        cheer.update(playing: true, request: 0, portrait: .response(.nod))
        var smiled = false
        for i in 0...180 {
            let pose = cheer.sample(character: character, resting: false, at: Double(i) / 60, portrait: .response(.nod))
            verifyAttachments(pose)
            smiled = smiled || pose.smile > 0.9
        }
        precondition(smiled)
        print("PASS standing, seated and milestone gestures, delayed draw, tap, replay and reduced motion")
    }

    static func verifyRecordPortrait(_ character: CompanionCharacter) {
        var clock = CompanionGreetingClock()
        let pen = CompanionBone.pen.rawValue, board = CompanionBone.clipboard.rawValue
        let still = clock.sample(character: character, resting: false, at: nil, portrait: .writing)
        var wrote = false, lifted = false
        for frame in 0...330 {
            let pose = clock.sample(character: character, resting: false, at: Double(frame)/60, portrait: .writing)
            verifyAttachments(pose)
            let tip = pose.joints[board].inverse * pose.joints[pen].columns.3
            precondition(abs(tip.x) < 13 && abs(tip.y) < 13 && tip.z <= -0.91)
            wrote = wrote || simd_distance(still.joints[pen].columns.3,pose.joints[pen].columns.3) > 1
            lifted = lifted || tip.z < -2
            for bell in [CompanionBone.leftBell, .rightBell] {
                precondition(pose.joints[bell.rawValue].columns.1 == .zero)
            }
        }
        precondition(clock.gestureFinished && wrote && lifted)
        clock.update(playing: false, request: 0)
        let reduced = clock.sample(character: character, resting: false, at: nil, portrait: .writing)
        precondition(reduced.joints[pen].columns.3 == still.joints[pen].columns.3)
        print("PASS record portrait, clipboard contact, look up and reduced motion")
    }

    static func verifyGoalPortrait(_ character: CompanionCharacter) {
        var clock = CompanionGreetingClock()
        let start = clock.sample(character: character, resting: false, at: nil, portrait: .goal)
        let watch = CompanionBone.leftForearm.rawValue
        let index = CompanionDigit(1,3)
        var nearest = Float.infinity, farthest: Float = 0, maxAngle: Float = 0
        var taps = 0, touching = false
        var previous = start
        for frame in 0...540 {
            if frame == 456 || frame == 470 {
                clock.update(playing: true, request: frame, portrait: .goal)
                precondition(!clock.gestureFinished)
            }
            let pose = clock.sample(character: character, resting: false, at: Double(frame)/60, portrait: .goal)
            verifyAttachments(pose)
            let joints = pose.joints
            // Editing while looking up must not jump back to the opening pose.
            for part in [CompanionBone.head, .rightPalm, index.end] {
                let prior = previous.joints[part.rawValue]
                let current = joints[part.rawValue]
                let delta = simd_distance(prior.columns.3,current.columns.3)
                precondition(delta < 1.1 && simd_dot(simd_normalize(prior.columns.1), simd_normalize(current.columns.1)) > 0.995,
                             "Abrupt change in \(part) during watch tap")
            }
            previous = pose
            let local = joints[watch].inverse
            let finger = joints[index.end.rawValue] * SIMD4(index.pad,1)
            let contact = local * finger - SIMD4(CompanionBone.dial,1)
            precondition(abs(contact.y) < 0.002 && abs(contact.z) < 0.002, "Missed watch centre")
            let gap = -contact.x - index.padRadius
            if gap < 0.001 && !touching { taps += 1 }
            touching = gap < 0.001
            nearest = min(nearest,gap)
            farthest = max(farthest,gap)
            let arm = joints[CompanionBone.rightForearm.rawValue].columns.1
            let hand = joints[CompanionBone.rightPalm.rawValue].columns.1
            maxAngle = max(maxAngle,acos(min(1,simd_dot(arm,hand))) * 180 / .pi)
            for i in [0,1,2,4] {
                let digit = CompanionDigit(1,i)
                let tip = joints[digit.end.rawValue] * SIMD4(digit.pad,1)
                let p = local * tip - SIMD4(CompanionBone.dial,1)
                // Check the pad against the full watch case, including its rim.
                let outside = SIMD3(abs(p.x-1.19),abs(p.y),abs(p.z)) - SIMD3(1.19,2.71,3.31)
                precondition(simd_length(simd_max(outside,.zero)) >= digit.padRadius, "Finger \(i) clips watch")
            }
            for part in [CompanionBone.leftBell, .rightBell, .pen, .clipboard] {
                precondition(joints[part.rawValue].columns.1 == .zero)
            }
        }
        precondition(clock.gestureFinished && taps == 3 && abs(nearest) < 0.001 && abs(farthest-3.4) < 0.001)
        precondition(maxAngle < 30, "Bent wrist")
        clock.update(playing: false, request: 470, portrait: .goal)
        let reduced = clock.sample(character: character, resting: false, at: nil, portrait: .goal)
        precondition(reduced.joints[index.end.rawValue].columns.3 == start.joints[index.end.rawValue].columns.3)
        print("PASS watch centre, finger clearance, rapid edits, wrist bend up to \(maxAngle) degrees")
    }

    static func verifyExpression(_ character: CompanionCharacter) {
        let cases: [(CompanionPose.Portrait,Bool)] = [(.standard,false),(.standard,true),(.goal,false),(.writing,false)]
        for (portrait,resting) in cases {
            var clock = CompanionGreetingClock()
            var low = SIMD4<Float>(repeating: .infinity), high = -low
            var blinked = false, opened = false
            let hand = CompanionBone.rightPalm.rawValue
            var settledHand: SIMD4<Float>?
            for frame in 0...360 {
                let pose = clock.sample(character: character, resting: resting, at: Double(frame)/30, portrait: portrait)
                guard clock.gestureFinished else { continue }
                low = simd_min(low,pose.features)
                high = simd_max(high,pose.features)
                blinked = blinked || pose.blink.min() > 0.95
                opened = opened || pose.blink.max() < 0.1
                if portrait == .standard {
                    let wrist = pose.joints[hand].columns.3
                    if let settledHand { precondition(simd_distance(wrist,settledHand) < 0.001, "Repeated wave") }
                    settledHand = wrist
                }
            }
            let range = high - low
            precondition(blinked && opened && range.x > 0.6 && range.y > 0.1 && range.z > 0.4 && range.w > 0.4)
            clock.update(playing: false, request: 0, portrait: portrait)
            let still = clock.sample(character: character, resting: resting, at: nil, portrait: portrait)
            let initial = CompanionPose(resting ? .rest : .idle, character: character, progress: 0, portrait: portrait)
            precondition(still.blink == initial.blink && still.features == initial.features)
        }
        // A counted rep has its own facial response without restarting the exercise.
        let lifting = CompanionPose(.curl,character:character,progress:0.6,time:4)
        let counted = CompanionPose(.curl,character:character,progress:0.6,time:4,rep:0.26)
        precondition(counted.features.w > lifting.features.w + 0.4 &&
                     counted.features.z > lifting.features.z + 0.4 && counted.smile > lifting.smile)
        print("PASS eye movement, blink, brow and jaw after the greeting, reduced motion and rep response")
    }

    static func verifySelectionMigration() {
        precondition(CompanionCharacter.allCases == [.xinglan, .feiyu])
        let suite = "GymCount.CompanionMigration." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = CompanionCharacter.selectionKey
        let visible = "training.companion.visible"
        for choice in ["lili", "xinglan", "feiyu"] {
            for shown in [true, false] {
                defaults.set(choice, forKey: key)
                defaults.set(shown, forKey: visible)
                CompanionCharacter.migrateSelection(in: defaults)
                CompanionCharacter.migrateSelection(in: defaults)
                precondition(defaults.string(forKey: key) == (choice == "lili" ? "xinglan" : choice))
                precondition(defaults.bool(forKey: visible) == shown)
            }
        }
        print("PASS companion selection migration and visibility")
    }

    static func main() throws {
        verifySelectionMigration()
        for character in CompanionCharacter.allCases {
            print("Checking \(character.rawValue)")
            verifyExpression(character)
            verifyGoalPortrait(character)
            verifyRecordPortrait(character)
            verifyWelcome(character)
            verifySocial(character)
            verifyMotion(character)
            verifyExercisePreviews(character)
            verifySecondaryMotion(character)
            let data = try character.sourceArtwork()
            let mesh = try CompanionMesh(character: character, artwork: data)
            verifyNeck(mesh,character:character)
            if character == .xinglan {
                try verifyAtelier(mesh, data: data)
                verifyDynamics(mesh)
            }
            if character == .feiyu { verifyFeiyu(mesh) }
            verifyCloseup(character, mesh)
            verifyMesh(character, mesh)
        }
    }

    static func verifyFeiyu(_ mesh: CompanionMesh) {
        precondition(CompanionBone.allCases.count * MemoryLayout<simd_float3x4>.stride < 4096)
        let finishes = Set(mesh.vertices.map { Int($0.normal.w) })
        precondition(finishes.isSuperset(of: [10,11,13,14,20,21,22,23,24]))
        precondition(finishes.isDisjoint(with: [12,15,18,19]), "Unexpected ponytail or cloak")
        let hair = mesh.vertices.filter { $0.normal.w == 21 }
        precondition(hair.allSatisfy { $0.position.w == Float(CompanionBone.head.rawValue) })
        precondition(hair.contains { $0.tint.w == 0 } && hair.contains { $0.tint.w > 0.9 })
        precondition(mesh.textures.count == 3)
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let finish = mesh.vertices[Int(mesh.indices[start])].normal.w
            for i in 1...2 {
                precondition(mesh.vertices[Int(mesh.indices[start+i])].normal.w == finish,
                             "Face crosses a material boundary")
            }
        }
        // Sample a full loop at 60 Hz, then vary the relative phases of
        // breathing, weight transfer and the return from waving.
        for i in Array(0...816) + Array(stride(from: 822, through: 816*50, by: 6)) {
            let time = Float(i)/60
            let phase = Float(i % 816)/60
            let pose = CompanionPose(.idle,character:.feiyu,progress:0,time:time)
            func origin(_ bone: CompanionBone) -> SIMD4<Float> { pose.joints[bone.rawValue].columns.3 }
            for (thigh,shoe) in [(CompanionBone.leftThigh,CompanionBone.leftShoe),(.rightThigh,.rightShoe)] {
                let reach = simd_distance(origin(thigh),origin(shoe))
                let slack = pose.character.thighLength + pose.character.shinLength - reach
                precondition(slack > 0.08, "Locked knee at \(time)")
                if phase < 5.2 || phase > 7.5 {
                    precondition(slack < 0.8, "Crouched idle stance at \(time)")
                }
            }
            // Approximate the thigh under the shorts with an elliptical section.
            for side: Float in [-1,1] {
                let thigh: CompanionBone = side < 0 ? .leftThigh : .rightThigh
                let local = pose.joints[thigh.rawValue].inverse
                for j in 0..<5 {
                    let digit = CompanionDigit(side,j)
                    let pad = local * pose.joints[digit.end.rawValue] * SIMD4(digit.pad,1)
                    if (-25...(-3)).contains(pad.y) {
                        let radius: Float = pad.y < -11 ? 7.45 : 8.02
                        precondition(simd_length(SIMD2(pad.x,0.85*pad.z)) > radius+digit.padRadius,
                                     "Finger \(j) intersects \(thigh) at \(time)")
                    }
                }
            }
            if i == 270 {
                precondition(origin(.leftPalm).y < origin(.hips).y-10, "Watch arm no longer hangs at rest")
            }
        }
        print("PASS relaxed stance, both hands clear of thighs and knee flexion")
        verifyFeiyuMotion(mesh)
        print("PASS Feiyu shared portrait, independent locks, jacket and shorts")
    }

    static func verifyFeiyuMotion(_ mesh: CompanionMesh) {
        for (arm, cap) in [(CompanionBone.leftArm,CompanionBone.leftSleeveHead),(.rightArm,.rightSleeveHead)] {
            let sleeve = mesh.vertices.filter { $0.normal.w == 24 && $0.position.w == Float(arm.rawValue) }
            precondition(sleeve.contains { $0.secondary.y == 1 })
            for v in sleeve {
                precondition(v.secondary.x == Float(cap.rawValue))
                if v.position.y < -9 { precondition(v.secondary.y == 0, "Loose sleeve cuff") }
            }
            for move in [CompanionPose.Move.press,.lateral,.front,.bench] {
                var last: SIMD4<Float>?
                for frame in 0...60 {
                    let pose = CompanionPose(move,character:.feiyu,progress:Float(frame)/60)
                    let offset = pose.joints[cap.rawValue].columns.3 - pose.joints[arm.rawValue].columns.3
                    precondition(simd_length(offset) < 2.5)
                    if let last { precondition(simd_distance(last,offset) < 0.15) }
                    last = offset
                }
            }
        }
        for v in mesh.vertices where v.normal.w == 22 || v.normal.w == 24 {
            let p = v.position
            let pinned = v.normal.w == 22 ? p.y >= 21 || (p.z > 0 && abs(p.x) < 0.55) : p.y >= -4
            if pinned { precondition(v.uv.y == 0, "Unanchored zip, collar or sleeve") }
            precondition(abs(simd_length(SIMD2(v.tint.x,v.tint.y))-1) < 0.001)
        }
        func offsets(_ p: CompanionPose) -> [SIMD4<Float>] {
            let d = p.dynamics
            precondition(d.fall == .zero && d.mantle == .zero && d.leftFold == .zero && d.rightFold == .zero)
            return [d.ends,d.leftLock,d.rightLock,d.leftCurl,d.rightCurl,
                    d.leftSleeve,d.rightSleeve,d.leftHem,d.rightHem]
        }
        // Isolate tension from inertia. A held lateral raise should pull both
        // sleeves and the matching side seams even at zero angular velocity.
        func hold(_ progress: Float) -> CompanionDynamics.Deformation {
            var dynamics = CompanionDynamics()
            var pose = CompanionPose(.lateral,character:.feiyu,progress:progress)
            dynamics.apply(to:&pose,at:0)
            return pose.dynamics
        }
        let lowered = hold(0), raised = hold(1)
        precondition(raised.leftSleeve.w > lowered.leftSleeve.w + 0.5 &&
                     raised.rightSleeve.w > lowered.rightSleeve.w + 0.5)
        precondition(raised.leftHem.w > lowered.leftHem.w + 0.25 &&
                     raised.rightHem.w > lowered.rightHem.w + 0.25)
        var peaks = [Float](repeating: 0, count: 9)
        var drift: Float = 0
        for mode in [CompanionPose.Preview.wave,.workout(.lateral),.workout(.squat)] {
            var full = CompanionDynamics(), half = CompanionDynamics(), limited = CompanionDynamics()
            for i in 0...168 {
                let now = Double(i)/60
                var pose = mode.sample(character:.feiyu,time:Float(now),orbit:0)
                var other = pose
                full.apply(to:&pose,at:now)
                let values = offsets(pose)
                for j in values.indices { peaks[j] = max(peaks[j],simd_length(values[j])) }
                if i.isMultiple(of: 2) {
                    half.apply(to:&other,at:now)
                    for (a,b) in zip(values,offsets(other)) { drift = max(drift,simd_distance(a,b)) }
                }
                if i.isMultiple(of: 4) {
                    limited.apply(to:&other,at:now)
                    precondition(offsets(other).allSatisfy { simd_length($0) < 3.5 })
                }
            }
            var paused = mode.sample(character:.feiyu,time:2.8,orbit:0)
            full.apply(to:&paused,at:nil)
            precondition(offsets(paused).allSatisfy { $0 == .zero })
            var fresh = CompanionDynamics(), resumed = paused
            fresh.apply(to:&paused,at:10)
            full.apply(to:&resumed,at:10)
            precondition(offsets(paused) == offsets(resumed))
        }
        print("Feiyu peak channel lengths \(peaks), 30/60 Hz difference \(drift)")
        precondition(peaks.allSatisfy { $0 > 0.1 && $0 < 3.5 } && drift < 0.35)
    }

    static func verifySecondaryMotion(_ character: CompanionCharacter) {
        typealias Pose = CompanionPose
        func detail(_ p: Pose) -> [SIMD4<Float>] {
            let d = p.dynamics
            return [d.tips,d.hairpin,d.tab,d.leftCharm,d.rightCharm]
        }
        var peaks = [Float](repeating:0,count:5)
        var drift: Float = 0, slowDrift: Float = 0
        for mode in [Pose.Preview.wave,.workout(.squat),.workout(.twist),.workout(.lateral)] {
            var full = CompanionDynamics(), turned = CompanionDynamics()
            var half = CompanionDynamics(), low = CompanionDynamics()
            var still = mode.sample(character:character,time:0,orbit:0)
            let initial = detail(still)
            for i in 0...144 {
                let now = Double(i)/60
                var pose = mode.sample(character:character,time:Float(now),orbit:0)
                var other = mode.sample(character:character,time:Float(now),orbit:Float(now)*2)
                full.apply(to:&pose,at:now)
                turned.apply(to:&other,at:now)
                let values = detail(pose)
                precondition(values == detail(other), "Camera rotation moved a secondary attachment")
                if i == 0 { still = pose }
                let reference = detail(still)
                for j in values.indices {
                    let value = values[j]
                    precondition(simd_length(value) < 16)
                    if character == .feiyu && j >= 2 {
                        precondition(abs(simd_length(value)-1) < 0.0001, "Invalid rigid rotation")
                    }
                    peaks[j] = max(peaks[j],simd_distance(value,reference[j]))
                }
                if i.isMultiple(of:2) {
                    half.apply(to:&other,at:now)
                    for (a,b) in zip(values,detail(other)) { drift = max(drift,simd_distance(a,b)) }
                }
                if i.isMultiple(of:4) {
                    low.apply(to:&other,at:now)
                    for (a,b) in zip(values,detail(other)) { slowDrift = max(slowDrift,simd_distance(a,b)) }
                }
            }
            let reference = detail(still)
            for i in 145...360 { full.apply(to:&still,at:Double(i)/60) }
            for (a,b) in zip(detail(still),reference) { precondition(simd_distance(a,b) < 0.01) }
            full.apply(to:&still,at:nil)
            precondition(detail(still) == initial)
            full.apply(to:&still,at:8)
            var alternate = mode.sample(character:character == .xinglan ? .feiyu : .xinglan,time:1,orbit:0)
            full.apply(to:&alternate,at:8.02)
            full.apply(to:&still,at:8.04)
            precondition(detail(still) == reference, "Inherited inertia across character switch")
        }
        print("Secondary motion peaks \(peaks), 30/60 Hz difference \(drift), 15/60 Hz \(slowDrift)")
        precondition(peaks.allSatisfy { $0 > 0.015 } && drift < 0.6 && slowDrift < 2)
    }

    static func verifyExercisePreviews(_ character: CompanionCharacter) {
        let moves = CompanionPose.Preview.exercises
        precondition(moves.count >= 10 && !moves.contains(.idle) && !moves.contains(.rest))
        for move in moves {
            let preview = CompanionPose.Preview.workout(move)
            // The library should reach the same pose as a full rep, even when rotated.
            let peak = preview.sample(character: character, time: 1.4, orbit: 0.5)
            let expected = CompanionPose(move, character: character, progress: 1, time: 1.4,
                                         rep: 0.12, orbit: 0.5)
            precondition(peak.view == expected.view, "Unexpected camera for \(move)")
            for (actual, target) in zip(peak.joints, expected.joints) {
                precondition(simd_distance(actual.columns.3, target.columns.3) < 0.001,
                             "Incorrect preview for \(move)")
            }
            for time: Float in [0, 0.96, 1.4, 2.1, 2.8, 5.6] {
                verifyAttachments(preview.sample(character: character, time: time, orbit: 0))
            }
        }
        print("PASS \(moves.count) library exercise previews")
    }

    static func verifyPortraitAngles() {
        typealias F = SIMD4<Float>
        typealias M = simd_float4x4
        var sample = CompanionDynamics.Deformation()
        func weights(_ degrees: Float, _ zoom: Float = 1) -> F {
            let scaled = M(diagonal: F(zoom,zoom,zoom,1))
            sample.orient(scaled * CompanionPose.y(degrees * .pi / 180))
            let axis = sample.viewAxis
            let theta = degrees * .pi / 180
            precondition(simd_length(axis - F(-sin(theta),0,cos(theta),0)) < 0.0001,
                         "Invalid head-space camera axis")
            return sample.turn
        }
        // The yaw sign may change at the midline. All weighted displacements
        // must have converged to zero there, including after a full orbit.
        func blend(_ f: F) -> SIMD3<Float> { [f.y, f.z, f.w] }
        var previous = blend(weights(0))
        for step in 0...720 {
            let angle = Float(step) * 0.25
            let left = weights(-angle), right = weights(angle)
            let w = blend(right)
            precondition(w.min() >= 0 && w.max() <= 1)
            precondition(simd_length(w-blend(left)) < 0.0001)
            precondition(simd_length(w-blend(weights(angle,CompanionCharacter.xinglan.headScale))) < 0.0001)
            precondition(simd_length(w-previous) < 0.044, "Discontinuous portrait blend")
            if w.max() > 0.0001 {
                precondition(left.x == -1 && right.x == 1)
            }
            if angle == 0 || angle >= 120 {
                precondition(w == .zero, "Unexpected deformation facing front or away")
            }
            previous = w
        }
        precondition(weights(26).y > 0.97 && weights(26).z == 0)
        precondition(weights(46).w > 0.99 && weights(90).z > 0.99 && weights(90).y == 0)
        print("PASS bilateral portrait weights, scale and continuity over a full orbit")
    }

    static func verifyDynamics(_ mesh: CompanionMesh) {
        typealias Pose = CompanionPose
        let curls = mesh.vertices.filter { $0.normal.w == 12 && abs($0.tint.w*255-48) < 0.01 }
        precondition(!curls.isEmpty && curls.allSatisfy {
            $0.position.w == Float(CompanionBone.head.rawValue) && $0.uv.x == ($0.position.x < 0 ? 0 : 1)
        }, "Temple curls must use their own side of the head")
        precondition(MemoryLayout<CompanionDynamics.Deformation>.stride == 21*16)
        verifyPortraitAngles()
        let wave = Pose.Preview.closeup
        let wink = wave.sample(character:.xinglan,time:0.55,orbit:0)
        let laugh = wave.sample(character:.xinglan,time:1.96,orbit:0)
        let lift = Pose.Preview.workout(.squat)
        let effort = lift.sample(character:.xinglan,time:1.24,orbit:0)
        let counted = lift.sample(character:.xinglan,time:1.54,orbit:0)
        precondition(wink.blink.x > 0.98 && wink.blink.y < 0.12 && wink.dynamics.expression.z > 0.6)
        precondition(laugh.blink.min() > 0.98 && laugh.dynamics.expression.x > 0.9)
        precondition(effort.dynamics.expression.w > 0.9 && counted.dynamics.expression.w < 0.1)
        precondition(effort.dynamics.expression.y > 0.8 && counted.smile > effort.smile)
        var held = CompanionDynamics()
        var lateral = Pose(.lateral,character:.xinglan,progress:1)
        held.apply(to:&lateral,at:0)
        precondition(min(lateral.dynamics.leftSleeve.w,lateral.dynamics.rightSleeve.w) > 0.5)
        precondition(lateral.dynamics.mantle.w > 0.5)
        let panels = mesh.vertices.filter { $0.normal.w == 19 }
        precondition(!panels.isEmpty && panels.allSatisfy { $0.tint.z * $0.position.x > 0 })
        var peakHair: Float = 0, peakHem: Float = 0, maxDifference: Float = 0
        for mode in [wave,.workout(.rest)] + Pose.Preview.exercises.map(Pose.Preview.workout) {
            var simulation = CompanionDynamics(), slow = CompanionDynamics(), rotated = CompanionDynamics()
            var powerSaving = CompanionDynamics()
            for i in 0...204 {
                let time = Double(i)/60
                var pose = mode.sample(character:.xinglan,time:Float(time),orbit:0)
                var other = mode.sample(character:.xinglan,time:Float(time),orbit:Float(time)*2.6)
                var halfRate = pose
                simulation.apply(to:&pose,at:time)
                rotated.apply(to:&other,at:time)
                let d = pose.dynamics
                precondition(d.ends == other.dynamics.ends && d.leftHem == other.dynamics.leftHem)
                precondition(pose.joints == halfRate.joints, "Simulation moved a primary joint")
                for offset in [d.ends,d.fall,d.leftLock,d.rightLock,d.leftCurl,d.rightCurl,
                               d.leftFold,d.rightFold,d.leftHem,d.rightHem,d.mantle,d.leftSleeve,d.rightSleeve] {
                    precondition(simd_length(offset) < 18, "Unbounded \(mode) deformation")
                }
                if i.isMultiple(of: 4) {
                    var low = pose
                    powerSaving.apply(to:&low,at:time)
                    precondition(simd_length(low.dynamics.leftSleeve) < 3 && simd_length(low.dynamics.rightSleeve) < 3)
                    precondition(simd_length(low.dynamics.ends) < 18 && simd_length(low.dynamics.rightHem) < 18)
                }
                peakHair = max(peakHair,abs(d.ends.x),abs(d.ends.z))
                peakHem = max(peakHem,abs(d.leftHem.x),abs(d.leftHem.z))
                if i.isMultiple(of: 2) {
                    slow.apply(to:&halfRate,at:time)
                    maxDifference = max(maxDifference,simd_distance(d.ends,halfRate.dynamics.ends),
                                        simd_distance(d.rightHem,halfRate.dynamics.rightHem),
                                        simd_distance(d.leftSleeve,halfRate.dynamics.leftSleeve))
                }
            }
        }
        print("Peak hair \(peakHair), hem \(peakHem), 30/60 Hz difference \(maxDifference)")
        precondition(peakHair > 3 && peakHem > 3 && maxDifference < 0.6)
        // Move the anchors, then freeze the pose. Ends should keep moving,
        // settle and forget the previous shot after any interruption.
        var sim = CompanionDynamics()
        var still = lift.sample(character:.xinglan,time:0,orbit:0)
        sim.apply(to:&still,at:0)
        var stopped = effort
        sim.apply(to:&stopped,at:1.0/60)
        let initial = stopped.dynamics
        sim.apply(to:&stopped,at:0.1)
        precondition(simd_distance(stopped.dynamics.ends,initial.ends) > 0.25)
        precondition(simd_distance(stopped.dynamics.rightHem,initial.rightHem) > 0.25)
        for i in 7...186 { sim.apply(to:&stopped,at:Double(i)/60) }
        let settled = stopped.dynamics
        sim.apply(to:&stopped,at:8)
        precondition(simd_distance(stopped.dynamics.ends,settled.ends) < 0.02)
        precondition(simd_distance(stopped.dynamics.rightHem,settled.rightHem) < 0.02)
        sim.apply(to:&stopped,at:nil)
        precondition(stopped.dynamics.ends == .zero && stopped.dynamics.rightHem == .zero)
        precondition(stopped.dynamics.expression == effort.dynamics.expression)
        print("PASS expression beats, inertia, settle, camera isolation and paused motion")
    }

    static func verifyCloseup(_ character: CompanionCharacter, _ mesh: CompanionMesh) {
        let head = mesh.vertices.filter {
            [CompanionBone.head, .bun, .bob].contains(CompanionBone(rawValue: Int($0.position.w))!)
        }
        precondition(!head.isEmpty)
        var extent: Float = 0
        for step in 0..<24 {
            for time: Float in [0,0.95,1.72,4.1] {
                let pose = CompanionPose.Preview.closeup.sample(
                    character: character, time: time, orbit: Float(step) * .pi/12
                )
                let camera = pose.joints.map { pose.view * $0 }
                for v in head {
                    var p = v.position
                    p.w = 1
                    var world = camera[Int(v.position.w)] * p
                    if v.secondary.y > 0 {
                        let other = camera[Int(v.secondary.x)] * p
                        world += (other-world) * v.secondary.y
                    }
                    extent = max(extent,2 * max(abs(world.x),abs(world.y))/pose.span)
                }
            }
        }
        print("Close-up maximum extent \(extent)")
        precondition(extent < 0.99, "Clipped hair in close-up")
    }

    static func verifyNeck(_ mesh: CompanionMesh, character: CompanionCharacter) {
        let neck = mesh.vertices.filter { $0.normal.w == 11 && $0.tint.w == 0 }
        let sides = 48
        precondition(neck.count == 18*sides)
        precondition(neck.allSatisfy { v in
            v.position.w == Float(CompanionBone.jacket.rawValue) &&
            v.secondary.x == Float(CompanionBone.neck.rawValue) &&
            (v.position.y > 46.8 || v.secondary.y == 0) &&
            (v.position.y < 53.8 || v.secondary.y == 1)
        }, "Neck base and skull must follow their respective bones")
        let collar = mesh.vertices.filter { v in
            guard v.position.y > 44 else { return false }
            return character == .feiyu ? v.normal.w == 22 : v.normal.w == 11 && v.tint.w == 1
        }
        precondition(!collar.isEmpty && collar.allSatisfy { $0.secondary.y == 0 }, "Moving collar")
        // Check the exposed ring just above the collar, in jacket-space cm.
        let throat = neck.filter { abs($0.position.y - 49.2) < 0.02 }
        precondition(throat.count == sides, "Missing upper neck ring")
        let width = throat.map { $0.position.x }.max()! - throat.map { $0.position.x }.min()!
        let rim = collar.map { $0.position.y }.max()!
        let height: ClosedRange<Float> = character == .feiyu ? 48.6...48.85 : 48.9...49.1
        precondition((6.03...6.23).contains(width) && height.contains(rim),
                     "Unexpected neck width or collar height")
        // The upper ring must stay inside the head even when the chin tips down.
        let pose = CompanionPose(.idle,character:character,progress:0)
        let toHead = pose.joints[CompanionBone.head.rawValue].inverse * pose.joints[CompanionBone.neck.rawValue]
        let cap = neck.suffix(sides).map { toHead * SIMD4($0.position.x,$0.position.y,$0.position.z,1) }
        let skull = mesh.vertices.filter { $0.normal.w == 10 && abs($0.position.y - cap[0].y) < 0.3 }
        let clearance = skull.map { simd_length(SIMD2($0.position.x,$0.position.z)) }.min()!
        precondition(cap.allSatisfy { simd_length(SIMD2($0.x,$0.z)) < clearance-0.2 }, "Visible neck rim")
        // Each longitudinal edge should advance towards the head after skinning.
        let poses = CompanionPose.Move.allCases
        for move in poses {
            for i in 0...96 {
                let t = Float(i) / 96
                let p = CompanionPose(move,character:character,progress:t,time:t*13.6,tap:t*13.6-0.2)
                let upper = p.joints[CompanionBone.jacket.rawValue].inverse * p.joints[CompanionBone.neck.rawValue]
                if move == .twist {
                    precondition(abs(upper.columns.0.y) < 0.15, "Head rolls away from the spine")
                }
                var previous = [SIMD4<Float>](repeating: .zero,count:sides)
                for (i, v) in neck.enumerated() {
                    var local = v.position
                    local.w = 1
                    let point = local + (upper*local-local)*v.secondary.y
                    let axis = SIMD4<Float>(0,1,0,0) + upper.columns.1
                    if i >= sides {
                        precondition(simd_dot(point-previous[i%sides],axis) > 0.02, "Folded neck during \(move)")
                    }
                    previous[i%sides] = point
                }
            }
        }
        print("PASS neck attachment, fixed collar and skinning through \(poses.count*97) poses")
    }

    static func verifyAtelier(_ mesh: CompanionMesh, data: Data) throws {
        precondition(mesh.textures.count == 3 && mesh.textures.allSatisfy { $0.starts(with: [137,80,78,71]) })
        // Measure chin to crown in the actual standing pose, excluding stray
        // accessories and the swinging ponytail. The feet are planted at y=0.
        let standing = CompanionPose.Preview.workout(.curl).sample(character: .xinglan, time: 0, orbit: 0)
        let head = standing.joints[CompanionBone.head.rawValue]
        let crown = mesh.vertices.lazy.filter { $0.position.w == Float(CompanionBone.head.rawValue) }
            .map { $0.position.y }.max()!
        let headHeight = crown * simd_length(head.columns.1)
        let heads = (head.columns.3.y + headHeight) / headHeight
        precondition((6.25...6.4).contains(heads), "Unexpected standing proportions")
        // Include the sleeves and shorts in the silhouette, leaving out
        // the loose cape and held weights. Larger cuffs can undo the taper.
        func width(_ bones: Set<CompanionBone>) -> Float {
            var left = Float.infinity, right = -Float.infinity
            for v in mesh.vertices {
                let joint = Int(v.position.w)
                guard let bone = CompanionBone(rawValue: joint), bones.contains(bone) else { continue }
                var local = v.position
                local.w = 1
                var x = (standing.joints[joint] * local).x
                if v.secondary.y > 0 {
                    let other = (standing.joints[Int(v.secondary.x)] * local).x
                    x += (other-x)*v.secondary.y
                }
                left = min(left,x)
                right = max(right,x)
            }
            return right-left
        }
        let height = heads*headHeight
        let shoulders = width([.leftArm, .rightArm]) / height
        let shorts = width([.leftThigh, .rightThigh]) / height
        precondition((0.21...0.264).contains(shoulders) && (0.16...0.20).contains(shorts),
                     "Unexpected shoulder or shorts silhouette")
        print("PASS standing proportions: \(heads) heads, shoulder/height \(shoulders), shorts/height \(shorts)")
        let model = mesh.vertices.filter { $0.normal.w >= 10 }
        precondition(model.count > 10000 && model.allSatisfy { $0.uv.min() >= 0 && $0.uv.max() <= 1 })
        let face = model.filter { $0.normal.w == 10 }
        func depth(_ x: Float, _ y: Float, halfHeight: Float = 0.25) -> Float {
            // The underside of the chin can cross the same horizontal slice.
            // Only the front surface contributes to the nose-to-chin profile.
            let samples = face.filter {
                abs($0.position.x-x) < 0.22 && abs($0.position.y-y) < halfHeight && $0.position.z > 6.5
            }
            precondition(!samples.isEmpty, "Missing facial section")
            return samples.map { $0.position.z }.reduce(0,+) / Float(samples.count)
        }
        // Sample the final exported elevations, after the chin and orbital
        // adjustments. The control points in profile() precede that remap.
        let bridge = depth(0,11.75) // narrowest point below the brow
        for side: Float in [-1,1] {
            let socket = depth(side*4.84,12.17)
            let cheek = depth(side*4.84,8.5)
            let lowerCheek = depth(side*4.84,5.88)
            precondition(bridge - socket > 1.62 && cheek - socket > 1.24,
                         "Eye socket flattened into brow or cheek")
            precondition(cheek - lowerCheek > 1.04 && cheek < bridge,
                         "Missing turn below cheekbone")
            let cornea = model.filter { $0.normal.w == 13 && $0.position.x*side > 0 }
            let clearance = bridge - cornea.map { $0.position.z }.max()!
            precondition((0.55...1.05).contains(clearance), "Inner eye crowds the bridge or sits too far back")
        }
        // A single sloping plane can pass a tip-to-chin check. Sample each
        // turn of the visible profile independently, in head-local cm.
        let noseY: Float = 8.49, seamY: Float = 5.64
        let tip = depth(0,noseY), philtrum = depth(0,6.69,halfHeight: 0.125)
        let upperLip = depth(0,6.13,halfHeight: 0.125), lowerLip = depth(0,5.28,halfHeight: 0.125)
        let seamDepth = depth(0,seamY,halfHeight: 0.10)
        let fold = depth(0,3.11,halfHeight: 0.125), chin = depth(0,2.50,halfHeight: 0.125)
        // Head-local targets from the side view, independently of cheek depth.
        precondition(abs(tip-11.93) < 0.12 && abs(upperLip-10.61) < 0.12 &&
                     abs(lowerLip-10.35) < 0.12 && abs(chin-9.00) < 0.12,
                     "Nose, lips or chin drifted from the turnaround")
        precondition((2.03...2.32).contains(tip-bridge) && (1.22...1.50).contains(tip-philtrum),
                     "Nose lost its profile relative to the bridge")
        for side: Float in [-1,1] {
            // Check transverse sections too. A ridge on a flat face can
            // pass a profile check down the centre alone.
            let wing = depth(side*2.4,noseY)
            let besideLip = depth(side*2.4,6.13,halfHeight: 0.125)
            precondition((2.13...2.39).contains(tip-wing) && (1.81...2.10).contains(upperLip-besideLip),
                         "Nasal or lip surface flattened into the cheek")
        }
        print("PASS bilateral cheek, eye socket and midface depth")
        precondition((0.07...0.17).contains(upperLip-philtrum) && (0.12...0.27).contains(upperLip-lowerLip) &&
                     lowerLip > seamDepth + 0.08, "Lost lip rolls")
        precondition((1.22...1.46).contains(lowerLip-chin) && (0.025...0.08).contains(chin-fold),
                     "Chin projects past the lip or lost its fold")
        // A single row reaching the right depth still leaves a clipped tip.
        let center = face.map(\.position).filter { abs($0.x) < 0.03 }
        let apex = center.filter { abs($0.y-noseY) < 0.15 && $0.z > tip - 0.08 }
        precondition(Set(apex.map(\.y)).count >= 3, "Missing nose tip curvature")
        // Both the tip and the far cheek can be visible at oblique angles.
        // Project the whole cheek band so a peak above the tip also counts.
        let midface = face.map(\.position).filter { (7.4...10.45).contains($0.y) && $0.z > 0 }
        let nose = midface.filter { abs($0.x) < 1.6 && abs($0.y-noseY) < 0.45 }
        let cheeks = midface.filter { abs($0.x) > 3.3 }
        for tenths in 600...720 {
            let degrees = Float(tenths) / 10
            let yaw = degrees * .pi / 180
            for side: Float in [-1, 1] {
                let dx = side*cos(yaw), dz = sin(yaw)
                func projection(_ point: SIMD4<Float>) -> Float { dx*point.x + dz*point.z }
                let gap = nose.map(projection).max()! - cheeks.map(projection).max()!
                precondition(gap > 0.65, "Far cheek crowds nasal silhouette at \(side*degrees)°")
            }
        }
        print("PASS bilateral nose and far cheek silhouettes from 60° to 72°")
        // The underside must rise gradually towards the neck. A steep step
        // here produces a second point on the silhouette below the chin.
        // Stop at the lowest point of the new chin arc, before the ring
        // turns upwards onto the face. A fixed Z cut also samples the lip side.
        let bottom = center.filter { $0.z > 5 }.min { $0.y < $1.y }!
        precondition((1.42...1.62).contains(bottom.y) && (7.9...8.3).contains(bottom.z))
        // Check the outline in both dimensions. A long nose and low round
        // chin can have the right depths while crowding the mouth.
        // In Xinglan-face the lips lie about 60% of the way from the
        // gaze line to the chin. The old low mouth measured about 68%.
        let midSeam = face.filter { $0.tint.y == 1 && abs($0.position.x) < 0.03 }
        precondition(midSeam.count == 2 && midSeam.allSatisfy { abs($0.position.y-seamY) < 0.08 },
                     "Mouth outline no longer follows the lip seam")
        let mouthY = (midSeam[0].position.y + midSeam[1].position.y)*0.5
        let mouthRatio = (12.17-mouthY)/(12.17-bottom.y)
        precondition((0.58...0.63).contains(mouthRatio))
        print("PASS reference mouth height", mouthRatio)
        // Project the lower contour in front view. A broad, flat chin
        // can match the centreline while missing the portrait on both sides.
        let jaw: [(Float, Float)] = [(2,2.52), (4.2,4.12), (5.45,5.45)]
        for side: Float in [-1,1] {
            for (x,y) in jaw {
                let slice = face.filter { abs($0.position.x-side*x) < 0.13 }
                let height = slice.map { $0.position.y }.min()!
                precondition(abs(height-y) < 0.23, "Jaw no longer follows the front portrait")
            }
        }
        print("PASS front jaw from chin to both cheeks")
        let tipPoint = center.filter { $0.y < 11 }.max { $0.z < $1.z }!
        precondition(abs(tipPoint.y-noseY) < 0.10 &&
                     (0.63...0.68).contains((tipPoint.y-bottom.y)/(12.17-bottom.y)))
        precondition((1.23...1.44).contains(tipPoint.z-upperLip) &&
                     (0.64...0.87).contains(depth(0,4.46,halfHeight: 0.125)-fold),
                     "Nose or lower lip no longer flows into the profile")
        let underside = center.filter { $0.z > 5 && $0.z <= bottom.z && $0.y < bottom.y+1.0 }
            .sorted { $0.z < $1.z }
        precondition(underside.count >= 8)
        for (a,b) in zip(underside,underside.dropFirst()) {
            let rise = a.y-b.y
            precondition(rise >= -0.005 && rise <= 0.5*(b.z-a.z)+0.005, "Step under jaw")
        }
        print("PASS inner eye clearance, nose tip and base, lip rolls and chin contour")
        // Geometry and skinning parameters must agree exactly along both
        // boundaries. Otherwise a smile opens a crack between lip and lining.
        let lining = model.filter { $0.normal.w == 20 }
        let seam = face.filter { $0.tint.y == 1 }
        let rims = lining.filter { $0.uv.y == 0 || $0.uv.y == 1 }
        precondition(lining.count == 17*9 && seam.count == 34 && rims.count == seam.count)
        for end: Float in [0,1] {
            let corner = rims.filter { $0.uv.x == end }
            precondition(corner.count == 2 && corner[0].position == corner[1].position &&
                         seamDepth - corner[0].position.z > 0.9, "Open or flattened lip corner")
        }
        for edge in rims {
            precondition(seam.contains { $0.position == edge.position && $0.tint == edge.tint &&
                $0.secondary == edge.secondary }, "Unmatched lip vertex")
        }
        print("PASS profile depth and 34 mouth seam vertices")
        // The portrait shader expects separate strand coordinates for the
        // fringe, ponytail and crown. All three retain the painted UVs.
        let hair = model.filter { $0.normal.w == 12 }
        let fringe = hair.filter { (35.5...37.5).contains($0.tint.w*255) }
        let guides = Dictionary(grouping: fringe, by: { Int(($0.tint.z*255).rounded()) })
        precondition(Set(guides.keys) == Set(0..<24), "Missing portrait bangs or temple locks")
        for (number, lock) in guides {
            let tip = lock.first { $0.tint.y == 1 }!
            let driver = tip.position.x < 0 ? 36 : 37
            precondition(lock.allSatisfy { Int(($0.tint.w*255).rounded()) == driver },
                         "Fringe is bound to the wrong spring")
            precondition(Set(lock.map { $0.tint.y }).count == 37 && lock.contains { $0.tint.y == 0 },
                         "Missing fringe rows")
            precondition(Set(lock.map { $0.uv.y }).count > 30, "Missing portrait UVs")
            precondition(lock.allSatisfy { abs(simd_length(SIMD3($0.normal.x, $0.normal.y, $0.normal.z)) - 1) < 0.02 },
                         "Collapsed fringe normal")
            if number < 18 {
                precondition(lock.allSatisfy { $0.position.y > 10.65 }, "Bangs obscure the nose in profile")
            } else if number % 3 != 2 {
                precondition((6.4...8.1).contains(tip.position.y) && tip.position.z > 7,
                             "Temple lock buried in cheek or extends over lips")
            } else {
                precondition(abs(tip.position.x) > 9 && tip.position.y > 2.7, "Loose curl crosses the jaw")
            }
        }
        print("PASS \(guides.count) portrait locks, UVs and independent spring drivers")
        let swept = hair.filter { abs($0.tint.w*255-224) < 0.01 }
        let locksByID = Dictionary(grouping: swept, by: { $0.tint.z })
        precondition(locksByID.count == 16, "Missing nape locks")
        for lock in locksByID.values {
            let spine = lock.filter { abs($0.tint.x-0.5) < 0.005 }.sorted { $0.tint.y < $1.tint.y }
            precondition(spine.count == 35 && spine.first!.tint.y == 0 && spine.last!.tint.y == 1)
            precondition(spine.first!.position.y > 28 && spine.last!.position.y < 8, "Short crown lock")
            for (a,b) in zip(spine,spine.dropFirst()) {
                precondition(simd_distance(a.position,b.position) < 2.5, "Broken crown lock")
            }
        }
        for tag: Float in [64,128,191] {
            let locks = hair.filter { abs($0.tint.w*255-tag) < 0.01 }
            precondition(locks.contains { $0.tint.y == 0 } && locks.contains { $0.tint.y == 1 },
                         "Missing root or tip in hair flow group \(tag)")
            if tag > 64 {
                for vertex in locks {
                    let flow = SIMD2(vertex.tint.x,vertex.tint.z)*2 - SIMD2<Float>(repeating: 1)
                    precondition(abs(simd_length(flow)-1) < 0.01, "Invalid wrapped strand angle")
                }
            }
        }
        // The generated temple panels have no atlas coordinates. Check both
        // sides including the narrow roots and the tips that meet the nape.
        let panels = hair.filter { abs($0.tint.w*255-64) < 0.01 && $0.uv == .zero }
        precondition(panels.count == 6*29*11, "Missing temple panel")
        let guidesByLayer = Dictionary(grouping: hair.filter { abs($0.tint.w*255-64) < 0.01 },
                                       by: { Int(($0.tint.z*255).rounded()) })
        for layer in [105, 130, 132, 210, 255] {
            let panel = guidesByLayer[layer] ?? []
            let pointsPerSide = layer > 200 ? 25*13 : 29*11
            precondition(panel.count == 2*pointsPerSide && panel.allSatisfy { ($0.uv == .zero) == (layer < 200) },
                         "Missing profile sweep or incorrect UV channel")
        }
        let points = Set(panels.map(\.position))
        for vertex in panels {
            var mirror = vertex.position
            mirror.x = -mirror.x
            let n = vertex.normal
            precondition(points.contains(mirror) && abs(simd_length(SIMD3(n.x,n.y,n.z))-1) < 0.02,
                         "Asymmetric or collapsed temple panel")
        }
        print("PASS paired temple panels and nape")
        let root = hair.filter { abs($0.tint.w*255-44) < 0.01 }
        precondition(root.count == 49*9 && root.allSatisfy { $0.position.y > 20 && $0.position.y < 25 },
                     "Missing hairline between the parted locks")
        let curls = hair.filter { abs($0.tint.w*255-48) < 0.01 }
        // A far-side curl can otherwise graze the silhouette and look like
        // a second lip. Include the thin ends as well as the driven curls.
        let temple = (fringe + curls).map(\.position)
        for height: Float in [4.65, 5.15, 5.65, 6.15] {
            let mouth = face.map(\.position).filter { abs($0.y-height) < 0.30 && $0.z > 4 }
            let strands = temple.filter { abs($0.y-height) < 0.36 }
            for degrees in stride(from: 64, through: 78, by: 2) {
                let yaw = Float(degrees) * .pi / 180
                for side: Float in [-1, 1] {
                    let axis = SIMD4<Float>(side*cos(yaw), 0, sin(yaw), 0)
                    let front = mouth.map { simd_dot($0, axis) }.max()!
                    let curl = strands.map { simd_dot($0, axis) }.max()!
                    precondition(front-curl > 0.30, "Loose curl grazes the lip at \(side*Float(degrees))°")
                }
            }
        }
        print("PASS bilateral hair clearance at the lip from 64° to 78°")
        let curlGuides = Dictionary(grouping: curls, by: { $0.tint.z })
        precondition(curlGuides.count == 8)
        for side: Float in [0,1] {
            for inner: Float in [0,1] {
                let driven = curlGuides.values.filter { lock in
                    lock.allSatisfy { $0.uv.x == side && $0.uv.y == inner }
                }
                precondition(driven.count == 2, "Detached temple detail or asymmetric spring assignment")
            }
        }
        for guide in curlGuides.values {
            let start = guide.filter { $0.tint.y == 0 }
            let tip = guide.filter { $0.tint.y == 1 }
            precondition(!start.isEmpty && !tip.isEmpty)
            precondition(start.allSatisfy { $0.position.y > 13 && $0.position.z < 4 })
            precondition(tip.allSatisfy { $0.position.y < 3.1 && $0.position.z > 4 })
            if guide.count > 300 {
                let endY: Float = guide[0].uv.y == 1 ? -1.98 : -5.64
                precondition(tip.allSatisfy { abs($0.position.y-endY) < 0.03 })
            }
        }
        print("PASS parting, fringe, 8 temple curls, ponytail and 16 nape locks")
        let stones = mesh.vertices.filter { $0.normal.w == 8 }
        precondition(!stones.isEmpty && stones.allSatisfy {
            abs(simd_length(SIMD3($0.normal.x,$0.normal.y,$0.normal.z))-1) < 0.001
        }, "Invalid brooch normals")
        for side: Float in [-1,1] {
            let lobe = CompanionBone.earLobe * SIMD3<Float>(side,1,1)
            precondition(model.contains { vertex in
                let p = vertex.position
                return vertex.normal.w == 11 && abs(vertex.tint.w*255-64) < 0.01 &&
                    simd_length(SIMD3(p.x,p.y,p.z) - lobe) < 0.45
            }, "Missing ear surface at portrait shading origin")
            let rim = model.filter {
                $0.normal.w == 11 && abs($0.tint.w*255-64) < 0.01 && $0.position.x*side > 0
            }
            // The helix used to flare out above the ear and the lower ring
            // was wide enough to poke through the temple curl.
            let upper = rim.filter { $0.position.y > 11.75 }
            let base = rim.filter { $0.position.y < 7.94 }
            precondition(!upper.isEmpty && upper.allSatisfy { $0.position.z > -2.71 })
            precondition(!base.isEmpty && base.allSatisfy { abs($0.position.z+1.25) < 0.48 })
            let eye = model.filter { $0.normal.w == 13 && $0.position.x*side > 0 }
            let lashes = model.filter { $0.normal.w == 14 && $0.position.x*side > 0 }
            // The outer fan converges to one point even when the lid closes.
            // A depth offset here splits the tip into two points in profile.
            let wingX = lashes.map { $0.position.x*side }.max()!
            let tip = lashes.filter { $0.position.x*side == wingX }
            precondition(tip.count == 5 && Set(tip.map(\.position)).count == 1 &&
                         Set(tip.map(\.tint)).count == 1, "Split wing during blink")
            // The brush coordinates diverge at the tip. The blink and lift
            // weights must not, including at intermediate smile frames.
            func lidHeight(_ v: CompanionMesh.Vertex, blink: Float, lift: Float) -> Float {
                let x = abs(v.position.x + blink*v.tint.x)
                let u = min(1, max(0, (x-2.031)/4.61))
                let arch = 4*u*(1-u)
                let bend = blink*(1.45*lift-0.3) + (0.251*v.tint.w+0.074)*lift*(1-blink)
                return v.position.y + blink*v.tint.y + arch*bend
            }
            for blink: Float in [0, 0.25, 0.5, 0.75, 1] {
                for lift: Float in [0, 0.5, 1] {
                    let heights = tip.map { lidHeight($0, blink: blink, lift: lift) }
                    precondition(heights.max()! - heights.min()! < 0.001, "Split wing on smile")
                }
            }
            let columns = Dictionary(grouping: eye, by: { $0.uv.x })
            precondition(columns.count == 41)
            for (u, samples) in columns {
                let rows = samples.sorted { $0.uv.y < $1.uv.y }
                precondition(rows.count == 11)
                let upper = rows[0], lower = rows[10]
                precondition(abs(upper.position.x*side - (2.031+4.61*u)) < 0.01,
                             "Eye spacing drifted from the portrait")
                if abs(u-0.5) < 0.01 {
                    precondition(abs(upper.position.y-12.86) < 0.05 && abs(lower.position.y-10.99) < 0.05,
                                 "Eye opening lost its height")
                }
                precondition(lashes.contains { $0.position == upper.position && $0.tint == upper.tint },
                             "Detached lash root")
                if u > 0.4 && u < 0.6 {
                    precondition(upper.position.y - lower.position.y > 1.7)
                    precondition(rows[5].position.z > (upper.position.z + lower.position.z)/2,
                                 "Cornea lost its curvature")
                }
                // tint.xyz encodes displacement. The fourth channel carries
                // the upper-lid weight and fades out on a full blink.
                for row in rows {
                    let gap = row.position + row.tint - (upper.position + upper.tint)
                    precondition(simd_length(SIMD3(gap.x,gap.y,gap.z)) < 0.004, "Gap on closed eye")
                    precondition(abs(row.tint.w - (1-row.uv.y)) < 0.0021, "Wrong lid lift weight")
                }
                for blink: Float in [0, 0.25, 0.5, 0.75, 0.95, 1] {
                    for lift: Float in [0, 0.5, 1] {
                        let ys = rows.map { lidHeight($0, blink: blink, lift: lift) }
                        precondition(zip(ys,ys.dropFirst()).allSatisfy { $0 + 0.003 >= $1 },
                                     "Inverted eye surface during blink")
                    }
                }
            }
        }
        print("PASS bilateral cornea, lash contact and blink closure including smile lift")
        let obsolete = ["XLS1", "XLS2", "XLS3"].map { Data($0.utf8) + data.dropFirst(4) }
        for bad in obsolete + [Data(), Data(data.dropLast()), Data(repeating: 255, count: 24)] {
            do {
                _ = try CompanionMesh(character: .xinglan, artwork: bad)
                preconditionFailure("Accepted invalid model")
            } catch CompanionMesh.ArtworkError.malformed { }
        }
        print("PASS mobile mesh, textures, bilateral lid and lash shapes, corrupt asset fallback")
    }

    static func verifyMesh(_ character: CompanionCharacter, _ mesh: CompanionMesh) {
        var parts = [[CompanionMesh.Vertex]](repeating: [], count: CompanionBone.allCases.count)
        precondition(!mesh.indices.isEmpty && mesh.indices.count.isMultiple(of: 3))
        precondition(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
        let display = mesh.vertices.filter { $0.normal.w == 25 }
        precondition(!display.isEmpty)
        for v in display {
            let dial = CompanionBone.dial
            precondition(v.position.w == Float(CompanionBone.leftForearm.rawValue))
            let expected = SIMD2<Float>(0.5-(v.position.y-dial.y)/5,0.5-(v.position.z-dial.z)/6.1)
            precondition(simd_distance(v.uv,expected) < 0.001, "Rotated watch face")
        }
        precondition(display.contains { simd_distance($0.position,SIMD4(CompanionBone.dial,Float(CompanionBone.leftForearm.rawValue))) < 0.001 },
                     "Uncovered watch centre")
        let floor = CompanionMesh.floorIndices
        precondition(mesh.indices.starts(with: floor) && floor.count == 6)
        precondition(floor.allSatisfy { mesh.vertices[Int($0)].normal.w == 5 })
        precondition(mesh.indices.dropFirst(floor.count).allSatisfy { mesh.vertices[Int($0)].normal.w != 5 },
                     "Contact shadow must stay in the blended draw")
        for vertex in mesh.vertices {
            let point = vertex.position
            precondition(simd_length_squared(point).isFinite && simd_length_squared(vertex.normal).isFinite)
            precondition((0..<parts.count).contains(Int(vertex.secondary.x)))
            precondition((0...1).contains(vertex.secondary.y))
            parts[Int(point.w)].append(vertex)
        }
        print("\(mesh.vertices.count) vertices, \(mesh.indices.count / 3) triangles including shadow plane")
        for hinge in [CompanionBone.leftKnee,.rightKnee,.leftElbow,.rightElbow] {
            for side in [-1,1] {
                let band = parts[hinge.rawValue+side].filter {
                    $0.secondary.x == Float(hinge.rawValue) && $0.secondary.y > 0 && $0.secondary.y < 1
                }
                precondition(Set(band.map { $0.position.y }).count >= 2, "Missing blend rings at \(hinge)")
            }
        }
        var cases = 0
        for move in CompanionPose.Move.allCases {
            var largest: Float = 0
            // Additional breaks cover the moving camera and the far end of the bench.
            let transitions: [Float] = move == .rest ? [0,0.32,0.65,1.04,30.5,31,31.5,33] : []
            for step in 0...(8+transitions.count) {
                let progress = Float(min(step,8)) / 8
                let time = step <= 8 ? Float(step)*0.91 : transitions[step-9]
                let rest = step > 8 ? CompanionRestMotion(time: time, character: character, group: 1,
                                                         preparation: 30, invites: false) : nil
                let swing: Float = move == .squat || move == .split ? 0.34 : 0.125
                for direction in 0..<16 {
                    for tilt: Float in [-0.21, 0, 0.32] {
                        let pose = CompanionPose(
                            move, character: character, progress: progress, time: time,
                            tap: step == 3 ? 0.72 : 12, rep: step == 4 ? 0.43 : 12,
                            sway: swing * sin(2 * .pi * progress), orbit: Float(direction) * .pi / 8, tilt: tilt, rest: rest
                        )
                        verifyAttachments(pose)
                        // Match poseVertex's orthographic projection, ignoring the faded shadow plane.
                        precondition(pose.span > 0 && pose.span.isFinite)
                        let camera = pose.joints.map { pose.view * $0 }
                        for bone in CompanionBone.allCases where bone != .floor {
                            let transform = camera[bone.rawValue]
                            if transform.columns.1 == .zero { continue } // Inactive equipment or hand.
                            var extent = SIMD4<Float>.zero
                            for vertex in parts[bone.rawValue] {
                                var local = vertex.position
                                local.w = 1
                                var point = transform * local
                                if vertex.secondary.y > 0 {
                                    let second = camera[Int(vertex.secondary.x)] * local
                                    point += (second-point)*vertex.secondary.y
                                }
                                precondition(simd_length_squared(point).isFinite, "\(move) \(bone) has invalid vertices")
                                extent = simd_max(extent, abs(point))
                            }
                            let bound = 2 * max(extent.x, extent.y) / pose.span
                            precondition(bound < 0.995 && extent.z < 250,
                                         "\(move) \(bone) clipped at \(progress), direction \(direction), tilt \(tilt)")
                            largest = max(largest, bound)
                        }
                        cases += 1
                    }
                }
            }
            print("\(move.rawValue) max projected extent \(largest)")
        }
        print("PASS \(cases) poses checked")
    }
}
