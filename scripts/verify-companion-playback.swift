// ./scripts/check.sh companion — exercise the real phone buffer without a Watch or GPU.
import Foundation
import simd

@main enum VerifyCompanionPlayback {
    @MainActor static func main() {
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
        motion.accept(.init(workoutID: id, frames: [frame(2, 0.75)]))
        check(2.1, 0.75)

        let clock = CompanionPlayback()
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
}
