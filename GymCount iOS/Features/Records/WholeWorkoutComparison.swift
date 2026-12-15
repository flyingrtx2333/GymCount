import Foundation

struct WholeWorkoutComparison {
    let exercise: ExerciseType
    let previousDate: Date
    let previousReps: Int
    let currentReps: Int
    let sameLoadsAndSets: Bool
    let previousWeight: Double?
    let currentWeight: Double?
    let intervalChange: TimeInterval?

    init?(exercise: ExerciseType, current: WorkoutReport, history: [PhoneTrainingSession]) {
        guard let prior = history.filter({ $0.startTime < current.startedAt && $0.reportMatchesCorrection && $0.exercises.contains(exercise) })
            .sorted(by: { $0.startTime > $1.startTime }).first(where: { $0.workoutReport != nil }),
              let previous = prior.workoutReport else { return nil }
        let currentSets = current.sets.filter { $0.exercise == exercise }
        let previousSets = previous.sets.filter { $0.exercise == exercise }
        guard !currentSets.isEmpty, !previousSets.isEmpty else { return nil }
        self.exercise = exercise; previousDate = prior.startTime
        currentReps = currentSets.reduce(0) { $0 + $1.totalReps }
        previousReps = previousSets.reduce(0) { $0 + $1.totalReps }
        previousWeight = previous.hasKnownWeights ? previousSets.map(\.maxWeight).max() : nil
        currentWeight = current.hasKnownWeights ? currentSets.map(\.maxWeight).max() : nil
        sameLoadsAndSets = current.hasKnownWeights && previous.hasKnownWeights && currentSets.count == previousSets.count && zip(currentSets, previousSets).allSatisfy { a, b in
            Set(a.repetitions.map(\.weight)) == Set(b.repetitions.map(\.weight))
        }
        func averageGap(_ report: WorkoutReport, _ sets: [WorkoutReport.SetRecord]) -> TimeInterval? {
            guard sets.count > 1 else { return nil }
            var values: [TimeInterval] = []
            for index in 1..<sets.count {
                let a = sets[index - 1], b = sets[index]
                guard b.repetitions.first?.startedAt != nil,
                      let fullIndex = report.sets.firstIndex(where: { $0.id == b.id }), fullIndex > 0,
                      report.sets[fullIndex - 1].id == a.id else { return nil }
                let paused = report.pauses.reduce(0.0) { $0 + max(0, min(b.startedAt, $1.endedAt).timeIntervalSince(max(a.endedAt, $1.startedAt))) }
                values.append(max(0, b.startedAt.timeIntervalSince(a.endedAt) - paused))
            }
            return values.reduce(0, +) / Double(values.count)
        }
        if let a = averageGap(current, currentSets), let b = averageGap(previous, previousSets) { intervalChange = a - b }
        else { intervalChange = nil }
    }
}
