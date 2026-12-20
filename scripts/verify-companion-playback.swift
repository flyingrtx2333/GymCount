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
                let expected = CompanionPose(frame.move, character: character, progress: progress, time: time)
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
        clock.accept(frame, at: rest.cue)
        let raised = clock.sample(frame, character: .xinglan, at: rest.cue)
        let palm = raised.joints[CompanionBone.rightPalm.rawValue]
        let target = raised.view * palm * SIMD4(0,-6,0,1)
        let map = CompanionTouchMap()
        map.project(raised)
        let point = CGPoint(x: CGFloat(0.5 + target.x/raised.span)*120, y: CGFloat(0.5 - target.y/raised.span)*120)
        precondition(map.hitsRaisedPalm(at: point, side: 120) && !map.hitsRaisedPalm(at: .zero, side: 120))
        frame.contact = rest.cue
        let hit = clock.sample(frame, character: .xinglan, at: rest.cue.addingTimeInterval(0.13))
        precondition(hit.blink.y > 0.9 && hit.joints[CompanionBone.rightPalm.rawValue].columns.3.z < palm.columns.3.z-3)
        frame = .init(move: .rest, exercise: .crunch, motion: nil, repetition: nil, request: 0,
                      playing: false, orbit: 0, tilt: 0, rest: rest)
        let still = clock.sample(frame, character: .xinglan, at: rest.cue)
        precondition(still.joints == CompanionPose(.rest, character: .xinglan, progress: 0).joints)
        frame = .init(move: .crunch, exercise: .crunch, motion: nil, repetition: nil, request: 0,
                      playing: true, orbit: 0, tilt: 0)
        clock.accept(frame, at: rest.end)
        let resumed = clock.sample(frame, character: .xinglan, at: rest.end)
        precondition(resumed.joints == CompanionPose(.crunch, character: .xinglan, progress: 0).joints)
        print("PASS rest eligibility, voice window, palm hit, clock, reduced motion and return to lifting")
    }
}
