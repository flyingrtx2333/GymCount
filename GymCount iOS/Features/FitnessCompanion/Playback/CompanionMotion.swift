#if GYMCOUNT_SYNC
import Foundation

extension PhoneLiveMotion {
    func companionProgress(for exercise: ExerciseType, at date: Date) -> Double {
        let now = date.timeIntervalSince1970
        guard let latest = frames.last, latest.companionExercise == exercise,
              let progress = latest.companionProgress, latest.time <= now + 0.3 else { return 0 }
        // Short network gaps should hold the pose, longer ones should relax it.
        let age = now - latest.time
        if age > 0.8 { return progress * max(0, 1 - (age - 0.8) / 0.6) }
        // Use sensor time inside each 320 ms packet. This keeps the companion moving
        // between arrivals and holds the last measured pose instead of predicting motion.
        let presentation = now - 0.38
        var right = latest
        for left in frames.dropLast().suffix(12).reversed() {
            guard left.companionExercise == exercise, let start = left.companionProgress,
                  let end = right.companionProgress, right.time - left.time <= 0.25 else { break }
            if presentation >= right.time { return end }
            if presentation >= left.time {
                let weight = (presentation - left.time) / (right.time - left.time)
                return start + (end - start) * weight
            }
            right = left
        }
        return right.companionProgress ?? progress
    }
}
#endif
