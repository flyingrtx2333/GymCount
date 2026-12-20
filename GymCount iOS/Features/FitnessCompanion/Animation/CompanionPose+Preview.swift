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
                var pose = CompanionPose(.idle, character: character, progress: 0, time: time, tap: time - 0.18, orbit: orbit)
                pose.frameCloseup()
                return pose
            }
        }
    }

    mutating func frameCloseup() {
        // Orbit around the head instead of the hips. Keep the hair and
        // collar in frame even during the turn and shoulder lift.
        let pivot = SIMD4<Float>(-1.7,6,0,1)
        let center = (view * joints[CompanionBone.head.rawValue]) * pivot
        span = 66 * character.headScale
        view.columns.3.x -= center.x
        view.columns.3.y -= center.y
    }
}
