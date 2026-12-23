// ./scripts/check.sh companion — exercise the real phone buffer without a Watch or GPU.
import Foundation
import simd

@main enum VerifyCompanionPlayback {
    @MainActor static func main() {
        for exercise in ExerciseType.liveOptions {
            precondition(CompanionPose.Move(rawValue: exercise.preferredForNewWorkout.rawValue) != nil,
                         "Missing live companion pose for \(exercise)")
        }
        verifyRest()
        verifyTraining()
        for character in CompanionCharacter.allCases { verifyTransition(character) }
        let motion = PhoneLiveMotion()
        let id = UUID()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func frame(_ seconds: Double, _ p: Double) -> LiveMotionPacket.Frame {
            .init(acceleration: .init(t: start.timeIntervalSince1970 + seconds, x: 0, y: 0, z: 1),
                  motion: nil, companionProgress: p, companionExercise: .crunch)
        }
        func check(_ seconds: Double, _ expected: Double, exercise: ExerciseType = .crunch) {
            let p = motion.companionProgress(for: exercise, at: start.addingTimeInterval(seconds))
            precondition(abs(p - expected) < 0.00001, "Unexpected progress at \(seconds): \(p)")
        }
        motion.selectWorkout(id)
        let packet = LiveMotionPacket(workoutID: id, frames: [frame(0, 0), frame(0.2, 1)])
        motion.accept(packet)
        motion.accept(packet)
        precondition(motion.frames.count == 2)
        check(-0.2, 0)
        check(0.48, 0.5)
        check(0.7, 1)
        check(0.7, 0, exercise: .squat)
        check(1.3, 0.5)
        check(1.7, 0)

        var clock = CompanionPlayback()
        func input(_ move: CompanionPose.Move, _ exercise: ExerciseType, playing: Bool = true) -> CompanionWorkoutFrame {
            .init(move: move, exercise: exercise, motion: motion, repetition: nil, request: 0,
                  playing: playing, orbit: 0, tilt: 0)
        }
        func verify(_ frame: CompanionWorkoutFrame, at offset: Double, time: Float, progress: Float) {
            for character in CompanionCharacter.allCases {
                let pose = clock.sample(frame, character: character, at: start.addingTimeInterval(offset))
                let expected = CompanionPose(frame.move, character: character, progress: progress, time: time, training: frame.playing)
                for (actual, target) in zip(pose.joints, expected.joints) {
                    for column in 0..<4 {
                        precondition(simd_length(actual[column] - target[column]) < 0.001)
                    }
                }
            }
        }
        let crunch = input(.crunch, .crunch)
        clock.accept(input(.rest, .crunch), at: start.addingTimeInterval(-1))
        clock.accept(crunch, at: start.addingTimeInterval(0.48))
        verify(crunch, at: 0.48, time: 0, progress: 0.5)
        clock.accept(input(.rest, .crunch), at: start.addingTimeInterval(1))
        clock.accept(crunch, at: start.addingTimeInterval(1.7))
        verify(crunch, at: 1.7, time: 0, progress: 0)
        motion.accept(.init(workoutID: id, frames: [frame(2, 0.75)]))
        check(2.1, 0.75)
        clock = CompanionPlayback()
        clock.accept(crunch, at: start)
        verify(crunch, at: 2.1, time: 2.1, progress: 0.75)
        verify(input(.crunch, .crunch, playing: false), at: 2.3, time: 0, progress: 0)
        let twist = input(.twist, .russianTwist)
        clock.accept(twist, at: start.addingTimeInterval(3))
        verify(twist, at: 4.8, time: 1.8, progress: 1)
        motion.selectWorkout(UUID())
        motion.accept(packet)
        precondition(motion.frames.isEmpty)
        check(0.7, 0)
        print("Companion playback passed: interpolation, gaps, pause, motion, manual mode and workout isolation")
    }

    static func verifyTraining() {
        precondition(CompanionTraining.rhythm([1.8,2,2.1]) == .steady)
        precondition(CompanionTraining.rhythm([1.8,2,3.1]) == .slower)
        precondition(CompanionTraining.rhythm([1,3,5]) == nil)
        precondition(CompanionTraining.rhythm([2,2]) == nil)
        let id = UUID(), start = Date()
        var live = CompanionTraining(), previous: LiveWorkoutState?
        @discardableResult func send(_ n: Int, group: Int = 1, weight: Double = 12, fresh: Bool = true,
                                     marker: UUID? = UUID(), phase: LiveWorkoutState.Phase = .training,
                                     rhythm: CompanionBeat? = nil) -> CompanionBeat? {
            let now = start.addingTimeInterval(Double(n)*3)
            let state = LiveWorkoutState(id: id, startedAt: start, exercise: .bicepCurl, weight: weight, group: group,
                                         repetitions: n, total: n + (group-1)*4, activityAt: now, phase: phase,
                                         liveRepetition: marker, previousSetReps: group > 1 ? 4 : nil)
            defer { previous = state }
            return live.update(from: previous, to: state, fresh: fresh, rhythm: rhythm,
                               context: { .init(target: 8, best: 8) }, now: now)?.kind
        }
        send(0,marker:nil)
        precondition(live.beat?.kind == .start)
        for n in 1...3 { send(n) }
        let marker = UUID()
        precondition(send(4,marker:marker,rhythm:.steady) == .steady)
        precondition(send(4,marker:marker,rhythm:.slower) == nil)
        precondition(send(5,rhythm:.steady) == nil)
        precondition(send(6,rhythm:.steady) == .two)
        precondition(send(7,rhythm:.slower) == .slower)
        send(8)
        precondition(send(9) == .best && live.celebrate)
        send(10)
        send(10,phase:.resting)
        precondition(live.celebrate && live.beat == nil)
        for n in 1...4 { send(n,group:2) }
        precondition(!live.celebrate && send(5,group:2) == .more)
        precondition(send(6,group:2,fresh:false) == nil)
        send(7,group:2,weight:14)
        send(8,group:2)
        precondition(send(9,group:2) == nil && !live.celebrate)
        send(8,group:3)
        precondition(send(9,group:3) == nil)
        for n in 1...8 { send(n,group:4) }
        precondition(send(9,group:4,fresh:false) == nil && !live.celebrate)
        for n in 1...7 { send(n,group:5) }
        live = CompanionTraining()
        send(8,group:5,fresh:false)
        precondition(send(9,group:5) == nil && !live.celebrate)
        print("PASS live timing, goals, duplicate markers, weight changes and conservative record comparison")
    }

    @MainActor static func verifyTransition(_ character: CompanionCharacter) {
        let now = Date()
        func frame(_ move: CompanionPose.Move, _ rep: UUID? = nil) -> CompanionWorkoutFrame {
            .init(move: move, exercise: .bicepCurl, motion: nil, repetition: rep, request: 0,
                  playing: true, orbit: 0, tilt: 0)
        }
        let clock = CompanionPlayback()
        let previous = UUID()
        for rep in [previous, UUID()] {
            clock.accept(frame(.rest, previous), at: now.addingTimeInterval(-1))
            let lift = frame(.curl, rep)
            clock.accept(lift, at: now)
            clock.accept(lift, at: now.addingTimeInterval(0.4))
            let pose = clock.sample(lift, character: character, at: now.addingTimeInterval(0.875))
            let height = pose.joints[CompanionBone.leftBell.rawValue].columns.3.y
            precondition(rep == previous ? height < 100 : height > 110, "Missing or repeated first rep")
        }
        let pause = frame(.idle)
        clock.accept(pause, at: now)
        let still = clock.sample(pause, character: character, at: now.addingTimeInterval(1))
        precondition(still.joints[CompanionBone.rightPalm.rawValue].columns.3.y < 105, "Wave on pause")
    }

    @MainActor static func verifyRest() {
        let id = UUID()
        let now = Date()
        func plan(_ phase: LiveWorkoutState.Phase = .resting, _ actor: CompanionCharacter = .xinglan,
                  group: Int = 2, count: Int = 12, previous: Int? = 10, connected: Bool = true,
                  reduced: Bool = false, clock: Bool = true) -> CompanionRest? {
            let state = LiveWorkoutState(id: id, startedAt: now.addingTimeInterval(-80), exercise: .crunch,
                                         weight: 0, group: group, repetitions: count, total: 22,
                                         activityAt: now, phase: phase, previousSetReps: previous, hasRestClock: clock)
            return CompanionRest(state, character: actor, connected: connected, reduceMotion: reduced)
        }
        for phase in [LiveWorkoutState.Phase.training,.paused,.idle,.review,.saving,.finished] {
            precondition(plan(phase) == nil)
        }
        precondition(plan(count: 0) == nil && plan(connected: false) == nil && plan(clock: false) == nil)
        precondition(!CompanionRestMotion.allowsVoice(group: 1, elapsed: 18))
        precondition(CompanionRestMotion.allowsVoice(group: 2, elapsed: 18))
        precondition(CompanionRestMotion.allowsVoice(group: 1, elapsed: 21))
        precondition(plan(group: 1)!.comparison == nil && plan(count: 7)!.comparison == nil)
        precondition(plan(previous: nil)!.comparison == nil && plan(count: 10)!.comparison == .same)
        precondition(plan(count: 10,previous: 15)!.comparison == nil)
        precondition(plan(reduced: true)?.invites == false && plan(group: 1)?.invites == false)
        precondition(plan(.resting,.feiyu,group: 4)!.invites && !plan(group: 4)!.invites)
        let rest = plan()!
        precondition(rest == plan() && rest.invites && rest.comparison == .more)
        precondition(rest.start == now.addingTimeInterval(15) && rest.prepare == now.addingTimeInterval(45))
        precondition(rest.canSpeak(at: rest.cue) && !rest.canSpeak(at: rest.cue.addingTimeInterval(1)))
        precondition(!rest.canTap(at: rest.start) && rest.canTap(at: rest.cue) && !rest.canTap(at: rest.end))
        precondition(rest.motion(at: rest.prepare.addingTimeInterval(-2.5), contact: nil).social.glance > 0.95)
        let clock = CompanionPlayback()
        var frame = CompanionWorkoutFrame(move: .rest, exercise: .crunch, motion: nil, repetition: nil,
                                          request: 0, playing: true, orbit: 0, tilt: 0, rest: rest)
        precondition(frame.cadence.fps(lowPower: false, thermal: .nominal) == 60)
        precondition(frame.cadence.fps(lowPower: true, thermal: .nominal) == 30)
        precondition(frame.cadence.fps(lowPower: false, thermal: .serious) == 30)
        precondition(frame.cadence.fps(lowPower: false, thermal: .critical) == 15)
        clock.accept(frame, at: rest.cue)
        let raised = clock.sample(frame, character: .xinglan, at: rest.cue)
        clock.dragOrbit = 0.8
        let dragged = clock.sample(frame, character: .xinglan, at: rest.cue)
        precondition(dragged.view.columns.0 != raised.view.columns.0)
        clock.dragOrbit = nil
        let restored = clock.sample(frame, character: .xinglan, at: rest.cue)
        precondition(restored.view.columns.0 == raised.view.columns.0)
        let palm = raised.joints[CompanionBone.rightPalm.rawValue]
        let target = raised.view * palm * SIMD4(0,-6,0,1)
        let map = CompanionTouchMap()
        map.project(raised)
        let point = CGPoint(x: CGFloat(0.5 + target.x/raised.span)*120, y: CGFloat(0.5 - target.y/raised.span)*120)
        precondition(map.hitsRaisedPalm(at: point, side: 120) && !map.hitsRaisedPalm(at: .zero, side: 120))
        frame.contact = rest.cue
        let hit = clock.sample(frame, character: .xinglan, at: rest.cue.addingTimeInterval(0.13))
        precondition(hit.blink.y > 0.9 && hit.joints[CompanionBone.rightPalm.rawValue].columns.3.z < palm.columns.3.z-3)
        for character in CompanionCharacter.allCases {
            let plan = plan(.resting, character)!
            frame.rest = plan
            frame.contact = nil
            func pose(_ time: TimeInterval) -> CompanionPose {
                clock.sample(frame, character: character, at: plan.cue.addingTimeInterval(time))
            }
            let wide = pose(-1.2)
            precondition(wide.palmCue == nil && pose(6.5).palmCue == nil)
            for t in stride(from: 0.0, to: 6.5, by: 0.1) {
                let raised = pose(t)
                guard case .offer = raised.palmCue else { preconditionFailure("Missing invitation") }
                precondition(raised.span < wide.span/2)
                let hand = CompanionTouchMap.raisedPalm(in: raised)
                precondition((0.65...0.75).contains(hand.x) && (0.35...0.49).contains(hand.y))
                let head = raised.view * raised.joints[CompanionBone.head.rawValue] * SIMD4<Float>(0,9,0,1)
                map.project(raised)
                for side in [CGFloat(224), 320, 510] {
                    let target = CGPoint(x: CGFloat(hand.x)*side, y: CGFloat(hand.y)*side)
                    let face = CGPoint(x: CGFloat(0.5+head.x/raised.span)*side, y: CGFloat(0.5-head.y/raised.span)*side)
                    precondition(map.hitsRaisedPalm(at: target, side: side))
                    precondition(map.hitsRaisedPalm(at: CGPoint(x: target.x, y: target.y-22), side: side))
                    precondition(!map.hitsRaisedPalm(at: face, side: side))
                }
            }
            for orbit: Float in [-0.8, 0.8] {
                let rotated = CompanionWorkoutFrame(move: .rest, exercise: .crunch, motion: nil, repetition: nil,
                                                    request: 0, playing: true, orbit: orbit, tilt: 0, rest: plan)
                let raised = clock.sample(rotated, character: character, at: plan.cue.addingTimeInterval(1))
                guard case .offer = raised.palmCue else { preconditionFailure("Missing rotated invitation") }
                let hand = CompanionTouchMap.raisedPalm(in: raised)
                map.project(raised)
                let target = CGPoint(x: CGFloat(hand.x)*320, y: CGFloat(hand.y)*320)
                precondition(map.hitsRaisedPalm(at: target, side: 320))
            }
            for time in [0.0, 6.49] {
                frame.contact = plan.cue.addingTimeInterval(time)
                let beat = pose(time+0.13)
                guard case .impact = beat.palmCue else { preconditionFailure("Missing high five") }
                precondition(beat.blink.x > 0.9)
                precondition(pose(time+0.65).palmCue == nil)
                precondition(pose(time+1.95).span == wide.span)
            }
        }
        for actor in CompanionCharacter.allCases {
            let breakPlan = plan(.resting, actor)!
            let date = breakPlan.start.addingTimeInterval(4)
            let waiting = CompanionWorkoutFrame(move: .rest, exercise: .crunch, motion: nil, repetition: nil,
                                                request: 0, playing: true, orbit: 0, tilt: 0, rest: breakPlan)
            let lifting = CompanionWorkoutFrame(move: .crunch, exercise: .crunch, motion: nil, repetition: nil,
                                                request: 0, playing: true, orbit: 0, tilt: 0)
            let playback = CompanionPlayback()
            playback.accept(waiting, at: date)
            let initial = playback.sample(waiting, character: actor, at: date)
            playback.accept(lifting, at: date)
            let hip = CompanionBone.hips.rawValue
            var last = initial.joints[hip].columns.3.y
            for step in 0...36 {
                let rising = playback.sample(lifting, character: actor, at: date+Double(step)/60)
                let height = rising.joints[hip].columns.3.y
                precondition(rising.move == .rest && rising.palmCue == nil && height >= last-0.01 && height-last < 2.2)
                last = height
            }
            precondition(last > 80)
            precondition(playback.sample(lifting, character: actor, at: date+1).move == .crunch)
            playback.accept(waiting, at: date+2)
            _ = playback.sample(waiting, character: actor, at: date+2)
            let rep = CompanionWorkoutFrame(move: .crunch, exercise: .crunch, motion: nil, repetition: UUID(),
                                            request: 0, playing: true, orbit: 0, tilt: 0)
            playback.accept(rep, at: date+2)
            precondition(playback.sample(rep, character: actor, at: date+2).move == .crunch)
            var turned = CompanionPose(.rest, character: actor, progress: 0, time: 4, orbit: 0.5)
            turned.followViewer(orbit: 0.5)
            precondition(turned.features.x < 0)
            for target in CompanionTouch.allCases {
                var reaction = initial
                reaction.acknowledge(target, age: 0.25)
                precondition(reaction.joints == initial.joints && reaction.features != initial.features)
                if target == .watch { precondition(reaction.features.y < -0.6) }
                if target == .head { precondition(reaction.blink.x > 0.9) }
            }
        }
        print("PASS early rise, first rep priority, gaze and touch reactions")
        frame = .init(move: .rest, exercise: .crunch, motion: nil, repetition: nil, request: 0,
                      playing: false, orbit: 0, tilt: 0, rest: rest)
        let still = clock.sample(frame, character: .xinglan, at: rest.cue)
        precondition(still.joints == CompanionPose(.rest, character: .xinglan, progress: 0).joints)
        frame = .init(move: .crunch, exercise: .crunch, motion: nil, repetition: nil, request: 0,
                      playing: true, orbit: 0, tilt: 0)
        clock.accept(frame, at: rest.end)
        let resumed = clock.sample(frame, character: .xinglan, at: rest.end)
        precondition(resumed.joints == CompanionPose(.crunch, character: .xinglan, progress: 0, training: true).joints)
        print("PASS rest eligibility, voice window, palm hit, clock, reduced motion and return to lifting")
    }
}
