import simd
import Foundation

extension CompanionPose {
    enum Preview: Hashable {
        case wave, closeup, workout(Move)

        static let exercises = Move.allCases.filter { $0 != .idle && $0 != .rest }

        func sample(character: CompanionCharacter, time: Float, orbit: Float) -> CompanionPose {
            switch self {
            case .wave:
                return CompanionPose(.idle, character: character, progress: 0, time: time, tap: time - 0.18, orbit: orbit)
            case .workout(let move):
                let cycle = time.truncatingRemainder(dividingBy: 2.8)
                let progress = 0.5 - 0.5*cos(cycle * 2 * .pi / 2.8)
                return CompanionPose(move, character: character, progress: progress, time: time, rep: cycle - 1.28, orbit: orbit)
            case .closeup:
                // Orbit around the head instead of the hips. Keep the hair and
                // collar in frame even during the turn and shoulder lift.
                var pose = CompanionPose(.idle, character: character, progress: 0, time: time, tap: time - 0.18, orbit: orbit)
                let star = character == .xinglan
                let pivot = SIMD4<Float>(star ? -1.7 : 0, star ? 6 : 15.5, 0, 1)
                let center = (pose.view * pose.joints[CompanionBone.head.rawValue]) * pivot
                pose.span = star ? 66 * character.headScale : 81
                pose.view.columns.3.x -= center.x
                pose.view.columns.3.y -= center.y
                return pose
            }
        }
    }
}
