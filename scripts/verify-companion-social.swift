import Foundation
import simd

extension VerifyCompanion3D {
    static func verifyRestMotion(_ character: CompanionCharacter) {
        verifyLiveReactions(character)
        verifyRecordCelebration(character)
        for group in 1...3 {
            var last: CompanionPose?
            for i in 0...2070 {
                let t = Float(i)/60
                let sample = CompanionRestMotion(time: t, character: character, group: group, preparation: 30,
                                                 invites: group != 1, contact: group == 2 ? 8 : nil)
                let pose = CompanionPose(.rest,character: character,progress: 0,time: t,rest: sample)
                verifyAttachments(pose)
                func joint(_ bone: CompanionBone) -> simd_float4x4 { pose.joints[bone.rawValue] }
                for bone in [CompanionBone.leftRadius,.rightRadius,.leftArm,.rightArm,.leftCalf,.rightCalf] {
                    precondition(abs(simd_length(joint(bone).columns.1)-1) < 0.001, "Stretched \(bone) at \(t)")
                }
                let hip = joint(.hips).columns.3
                if t == 0 || t >= 32 { precondition(hip.y > 93) }
                if (1.4...30).contains(t) { precondition(hip.y < 46) }
                if let last {
                    precondition(simd_distance(hip,last.joints[CompanionBone.hips.rawValue].columns.3) < 1.7)
                    for toe in [CompanionBone.leftToe,.rightToe] {
                        let point = SIMD4<Float>(0,-7,12,1)
                        let sole = joint(toe)*point
                        precondition(abs(sole.y) < 0.5 && simd_distance(sole,last.joints[toe.rawValue]*point) < 0.001)
                    }
                }
                if sample.lift == 1 {
                    let spout = joint(.bottle) * SIMD4(0,12.5,0,1)
                    let lips = joint(.head) * SIMD4(0,4.3,11.65,1)
                    precondition(simd_distance(spout,lips) < 0.01)
                } else if sample.hasBottle && sample.lift == 0 {
                    precondition(abs(joint(.bottle).columns.3.y-43.4) < 0.001)
                }
                if sample.lift > 0 {
                    let grip = joint(.rightPalm) * SIMD4(0,-5.2,4.14,1)
                    precondition(simd_distance(grip,joint(.bottle).columns.3) < 0.02, "Bottle slipped at \(t)")
                }
                defer { last = pose }
                guard let last else { continue }
                for bone in CompanionBone.allCases {
                    let a = joint(bone), b = last.joints[bone.rawValue]
                    for axis in 0..<3 {
                        precondition(simd_distance(a[axis],b[axis]) < 0.36, "Rest \(character) \(bone) flipped at \(t)")
                    }
                }
            }
        }
        print("PASS \(character) bench, bottle, palm and rest transitions")
    }

    static func verifyLiveReactions(_ character: CompanionCharacter) {
        for move in [CompanionPose.Move.curl,.hammer,.press,.bench,.front,.lateral,.split,.squat,.crunch,.twist] {
            for kind in [CompanionBeat.start,.steady,.slower,.two,.more,.best] {
                for i in 0...32 {
                    let age = Float(i)/10
                    let pose = CompanionPose(move, character: character, progress: Float(i%10)/10,
                        time: age, rep: age, training: true, reaction: .init(kind: kind, age: age))
                    verifyAttachments(pose)
                    if i == 5 && kind == .slower {
                        precondition(character == .xinglan ? pose.features.z > 0 : pose.features.z < 0)
                    }
                    if i == 7 && kind == .best {
                        precondition(pose.smile > 0.9)
                        precondition(character == .xinglan ? pose.blink.x == pose.blink.y : pose.blink.x > 0.9)
                    }
                }
            }
        }
    }

    static func verifyRecordCelebration(_ character: CompanionCharacter) {
        var previous: CompanionPose?
        for i in 0...450 {
            let t = Float(i)/60
            let sample = CompanionRestMotion(time:t,character:character,group:1,preparation:30,
                                             invites:character == .feiyu,record:true)
            let pose = CompanionPose(.rest,character:character,progress:0,time:t,rest:sample)
            verifyAttachments(pose)
            for bone in [CompanionBone.leftRadius,.rightRadius,.leftCalf,.rightCalf] {
                precondition(abs(simd_length(pose.joints[bone.rawValue].columns.1)-1) < 0.001)
            }
            for toe in [CompanionBone.leftToe,.rightToe] {
                let sole = pose.joints[toe.rawValue]*SIMD4<Float>(0,-7,12,1)
                precondition(abs(sole.y-0.2-sample.flight) < 0.001)
            }
            if character == .xinglan && i == 44 {
                let palms = [CompanionBone.leftPalm,.rightPalm].map { pose.joints[$0.rawValue].columns.3 }
                precondition((4...5).contains(simd_distance(palms[0],palms[1])))
            }
            if character == .feiyu && i == 33 { precondition(sample.flight > 7) }
            if let previous {
                for bone in [CompanionBone.leftPalm,.rightPalm,.leftRadius,.rightRadius] {
                    for axis in 0...2 {
                        let a = pose.joints[bone.rawValue][axis], b = previous.joints[bone.rawValue][axis]
                        precondition(simd_distance(a,b) < 0.36, "Discontinuous celebration \(character) \(bone) \(t)")
                    }
                }
            }
            previous = pose
        }
    }

    static func verifySocial(_ character: CompanionCharacter) {
        verifyRestMotion(character)
        let bytes = Data([0,0,0, 170,180,0, 200,0,180, 0,0,0])
        let track = CompanionSpeech(bytes)!
        precondition(CompanionSpeech(Data([1,2,3,4])) == nil)
        precondition(track.frame(at: -0.01, duration: 0.08) == nil)
        precondition(track.frame(at: 0.08, duration: 0.08) == nil)
        let rounded = track.frame(at: 0.02, duration: 0.08)!
        let spread = track.frame(at: 0.04, duration: 0.08)!
        let between = track.frame(at: 0.03, duration: 0.08)!
        precondition(between.round > 0 && between.spread > 0)
        var pose = CompanionPose(.curl, character: character, progress: 0.5, rep: 0.2)
        let joints = pose.joints
        var wide = pose
        pose.speak(rounded)
        wide.speak(spread)
        precondition(pose.smile < wide.smile && pose.dynamics.expression.y > wide.dynamics.expression.y)
        pose.speak(track.frame(at: 0, duration: 0.08)!)
        precondition(pose.features.w == 0 && pose.joints == joints, "Speech moved workout joints")

        var performance = CompanionSpeech.Performance()
        performance.apply(rounded, to: &pose, at: 2)
        precondition(pose.features.w > 0.3)
        performance.apply(nil, to: &pose, at: 2.03)
        precondition(pose.features.w == 0)
        pose.features.w = 0.5
        performance.apply(nil, to: &pose, at: 2.6)
        precondition(pose.features.w == 0.5)

        var scene = CompanionScene(character: character, bond: .close, feeling: .init(emotion: .expectant))
        scene.touch = .head
        precondition(scene.reaction == (character == .xinglan ? .tilt : .wink))
        precondition(scene.response == (character == .xinglan ? .shy : .happy))
        let trusted = CompanionScene(character: character, bond: .trusted, feeling: scene.feeling, request: 1, touch: .head)
        precondition(trusted.response == .shy)
        var heads: [SIMD4<Float>] = []
        for mood in CompanionEmotion.allCases {
            let sample = CompanionPose.Social(action: nil, age: 4, feeling: .init(emotion: mood), time: 4)
            let pose = CompanionSocialClock.pose(scene, effect: sample, time: 4)
            let up = pose.joints[CompanionBone.head.rawValue].columns.1
            precondition(heads.allSatisfy { simd_distance($0, up) > 0.01 }, "Indistinct pose for \(mood)")
            heads.append(up)
        }
        scene.touch = nil
        var clock = CompanionSocialClock(interval: { 12 })
        clock.update(scene, playing: true)
        for i in 0...738 {
            if i.isMultiple(of: 14) { clock.update(scene, playing: true) }
            _ = clock.sample(at: Double(i)/60)
            if (180...710).contains(i) { precondition(clock.cadence == .settled) }
        }
        precondition(clock.cadence == .moving && clock.active == .watch)
        scene.request = 1
        scene.touch = .palm
        clock.update(scene, playing: true)
        scene.request = 2
        scene.touch = .head
        clock.update(scene, playing: true)
        for i in 739...860 { _ = clock.sample(at: Double(i)/60) }
        precondition(clock.active == scene.reaction)
        scene.request = 0
        scene.touch = nil
        clock.update(scene, playing: false)
        precondition(clock.cadence == .settled)
        for seated in [false, true] {
            scene.seated = seated
            var actions = scene.choices
            for touch in CompanionTouch.allCases {
                scene.touch = touch
                if !actions.contains(scene.reaction) { actions.append(scene.reaction) }
            }
            for action in actions {
                var last: CompanionPose?
                for frame in 0...172 {
                    let age = Float(frame)/60
                    let effect = CompanionPose.Social(action: action, age: age, feeling: scene.feeling, time: 4+age)
                    let pose = CompanionSocialClock.pose(scene, effect: effect, time: 4+age)
                    verifyAttachments(pose)
                    defer { last = pose }
                    guard let last else { continue }
                    for bone in CompanionBone.allCases {
                        let a = pose.joints[bone.rawValue], b = last.joints[bone.rawValue]
                        for axis in 0..<3 {
                            precondition(simd_distance(a[axis], b[axis]) < 0.45,
                                         "\(character) \(action) \(bone) flipped at \(frame)")
                        }
                    }
                    for toe in [CompanionBone.leftToe, .rightToe] {
                        let point = SIMD4<Float>(0,-7,12,1)
                        let a = pose.joints[toe.rawValue], b = last.joints[toe.rawValue]
                        precondition(simd_distance(a*point, b*point) < 0.001, "\(action) lost foot contact")
                    }
                }
            }
        }
        let hit = CompanionTouchMap()
        precondition(hit.target(at: .zero) == nil)
        for angle: Float in [0, 0.7, -0.8, .pi] {
            var pose = CompanionPose(.idle, character: character, progress: 0, time: 3, orbit: angle)
            hit.project(pose)
            func projected(_ bone: CompanionBone, _ offset: SIMD3<Float>) -> SIMD2<Float> {
                let p = pose.view * (pose.joints[bone.rawValue] * SIMD4(offset,1))
                return SIMD2(0.5,0.5) + SIMD2(p.x,-p.y)/pose.span
            }
            precondition(hit.target(at: projected(.head,[0,8,2])) == .head)
            precondition(hit.target(at: projected(.leftForearm,CompanionBone.dial)) == .watch)
            precondition(hit.target(at: projected(.rightPalm,[0,-6,0])) == .palm)
            precondition(hit.target(at: projected(.jacket,[0,24,1])) == .outfit)
            precondition(hit.target(at: projected(.rightArm,[0,-8,0])) == .outfit)
            pose.frameCloseup()
            hit.project(pose)
            precondition(hit.target(at: [0.5,0.5]) == .head)
        }
        let point = CGPoint(x: 200,y: 110), offset = CGPoint(x: 100,y: 10)
        for (i, action) in [CompanionTouch.head, .head, .playful].enumerated() {
            precondition(hit.touch(at: point, side: 200, origin: offset, time: Double(i)/4) == action)
        }
        precondition(hit.touch(at: point, side: 200, origin: offset, time: 2) == .head)
        print("PASS social gestures at 60 Hz, idle cadence, rotated targets and multiple taps")
    }
}
