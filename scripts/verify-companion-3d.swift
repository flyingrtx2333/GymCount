// From the repo root:
// xcrun swiftc -O -D GYMCOUNT_SYNC -parse-as-library "GymCount iOS/Companion3D/"{CompanionMesh,CompanionPose}.swift scripts/verify-companion-3d.swift -o /tmp/gymcount-pose-check && /tmp/gymcount-pose-check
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
        check(.leftKnee, .leftCalf, .leftShin, .leftShoe, 36)
        check(.rightKnee, .rightCalf, .rightShin, .rightShoe, 36)
    }

    // Replay at 60 Hz. In addition to full reps, include the automatic wave,
    // the watch glance and a tap interrupting that glance.
    static func verifyMotion() {
        var total = 0
        for move in CompanionPose.Move.allCases {
            let casual = move == .idle || move == .rest
            let anchor = CompanionPose(move,progress:0)
            let taps: [Float] = casual ? [0.32,move == .idle ? 9.69 : 3.59] : [0.27]
            for tap in taps {
                var previous = anchor
                for i in 1...(casual ? 840 : 240) {
                    let t = Float(i)/60
                    let p = 0.5-0.5*cos(.pi*t)
                    let swing: Float = move == .squat || move == .split ? 0.34 : 0.11
                    let pose = CompanionPose(move,progress:p,time:t,tap:t-tap,rep:casual ? 12 : t-1,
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

    static func verifyWelcome() {
        for resting in [false, true] {
            var clock = CompanionGreetingClock()
            clock.update(playing: true, request: 0)
            let initial = clock.sample(resting: resting, at: 60)
            let hand = CompanionBone.rightPalm.rawValue
            let first = initial.joints[hand].columns.3
            // A long wait between the first two frames cannot consume the whole greeting.
            _ = clock.sample(resting: resting, at: 80)
            var highest = first.y
            var smiled = false, winked = false
            for frame in 1...324 {
                if frame == 49 { clock.update(playing: true, request: 1) }
                let pose = clock.sample(resting: resting, at: 80 + Double(frame)/60)
                verifyAttachments(pose)
                let height = pose.joints[hand].columns.3.y
                if frame == 49 { precondition(height > first.y + 30, "Tap interrupted wave") }
                highest = max(highest, height)
                smiled = smiled || pose.smile > 0.9
                winked = winked || pose.blink.x - pose.blink.y > 0.9
            }
            precondition(highest > first.y + 30 && smiled && winked && clock.finished)
            clock.update(playing: true, request: 2)
            precondition(!clock.finished)
            _ = clock.sample(resting: resting, at: 99)
            _ = clock.sample(resting: resting, at: 99.05)
            clock.update(playing: false, request: 2)
            let still = clock.sample(resting: resting, at: nil)
            precondition(simd_distance(first, still.joints[hand].columns.3) < 0.001)
        }
        print("PASS standing and seated welcome, delayed draw, tap, replay and reduced motion")
    }

    static func verifyRecordPortrait() {
        var clock = CompanionGreetingClock()
        let pen = CompanionBone.pen.rawValue, board = CompanionBone.clipboard.rawValue
        let still = clock.sample(resting: false, at: nil, portrait: .writing)
        var wrote = false, lifted = false
        for frame in 0...330 {
            let pose = clock.sample(resting: false, at: Double(frame)/60, portrait: .writing)
            verifyAttachments(pose)
            let tip = pose.joints[board].inverse * pose.joints[pen].columns.3
            precondition(abs(tip.x) < 13 && abs(tip.y) < 13 && tip.z <= -0.91)
            wrote = wrote || simd_distance(still.joints[pen].columns.3,pose.joints[pen].columns.3) > 1
            lifted = lifted || tip.z < -2
            for bell in [CompanionBone.leftBell, .rightBell] {
                precondition(pose.joints[bell.rawValue].columns.1 == .zero)
            }
        }
        precondition(clock.finished && wrote && lifted)
        clock.update(playing: false, request: 0)
        let reduced = clock.sample(resting: false, at: nil, portrait: .writing)
        precondition(reduced.joints[pen].columns.3 == still.joints[pen].columns.3)
        print("PASS record portrait, clipboard contact, look up and reduced motion")
    }

    static func verifyGoalPortrait() {
        var clock = CompanionGreetingClock()
        let start = clock.sample(resting: false, at: nil, portrait: .goal)
        let watch = CompanionBone.leftForearm.rawValue, index = CompanionBone.rightIndexTip.rawValue
        var nearest: Float = .infinity, farthest: Float = 0
        for frame in 0...330 {
            let pose = clock.sample(resting: false, at: Double(frame)/60, portrait: .goal)
            verifyAttachments(pose)
            let dial = pose.joints[watch] * SIMD4(-5.38,-21.58,0.23,1)
            let finger = pose.joints[index] * SIMD4(4.41,-11.09,0.86,1)
            let gap = simd_distance(dial,finger)
            nearest = min(nearest,gap)
            farthest = max(farthest,gap)
            for part in [CompanionBone.leftBell, .rightBell, .pen, .clipboard] {
                precondition(pose.joints[part.rawValue].columns.1 == .zero)
            }
        }
        precondition(clock.finished && nearest < 1.7 && farthest > 3 && farthest < 5)
        clock.update(playing: true, request: 6)
        precondition(!clock.finished)
        let replay = clock.sample(resting: false, at: 9, portrait: .goal)
        precondition(replay.joints[index].columns.3 == start.joints[index].columns.3)
        print("PASS goal portrait, watch tap, static first frame and replay after editing")
    }

    static func main() {
        verifyGoalPortrait()
        verifyRecordPortrait()
        verifyWelcome()
        verifyMotion()
        let mesh = CompanionMesh()
        var parts = [[CompanionMesh.Vertex]](repeating: [], count: CompanionBone.allCases.count)
        precondition(!mesh.indices.isEmpty && mesh.indices.count.isMultiple(of: 3))
        precondition(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
        for vertex in mesh.vertices {
            let point = vertex.position
            precondition(simd_length_squared(point).isFinite && simd_length_squared(vertex.normal).isFinite)
            precondition((0..<parts.count).contains(Int(vertex.secondary.x)))
            precondition((0...1).contains(vertex.secondary.y))
            parts[Int(point.w)].append(vertex)
        }
        print("\(mesh.vertices.count) vertices, \(mesh.indices.count / 3) triangles including shadow plane")
        var cases = 0
        for move in CompanionPose.Move.allCases {
            var largest: Float = 0
            for step in 0...8 {
                let progress = Float(step) / 8
                let swing: Float = move == .squat || move == .split ? 0.34 : 0.125
                for direction in 0..<16 {
                    for tilt: Float in [-0.21, 0, 0.32] {
                        let pose = CompanionPose(
                            move, progress: progress, time: Float(step) * 0.91,
                            tap: step == 3 ? 0.72 : 12, rep: step == 4 ? 0.43 : 12,
                            sway: swing * sin(2 * .pi * progress), orbit: Float(direction) * .pi / 8, tilt: tilt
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
