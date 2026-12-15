import Foundation

@main enum VerifyWatchHistory {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = calendar.date(from: DateComponents(year: 2024, month: 3, day: 12, hour: 12))!
        let today = calendar.startOfDay(for: now)
        func row(_ day: Int, _ reps: Int, weight: Double? = 5) -> WorkoutHistory {
            WorkoutHistory(id: UUID(), date: calendar.date(byAdding: .day, value: day, to: today)!,
                           exerciseType: .squat, totalReps: reps, maxWeight: 0, duration: 60, totalWeight: weight)
        }
        var mixed = row(-2, 3)
        let rep = WorkoutReport.Repetition(id: UUID(), completedAt: mixed.date, weight: 2)
        mixed.workoutReport = WorkoutReport(startedAt: mixed.date, endedAt: mixed.date, sets: [
            .init(id: UUID(), exercise: .squat, repetitions: [rep]),
            .init(id: UUID(), exercise: .benchPress, repetitions: [rep, rep])
        ])
        let history = [row(-7, 7), mixed, row(-13, 1), row(-6, 4), row(0, 2), row(-14, 9), row(1, 5), row(0, 0)]
        func summary(_ rows: [WorkoutHistory], _ exercise: ExerciseType? = nil, _ range: HistoryRange = .week) -> WatchHistorySummary {
            WatchHistorySummary.make(rows, exercise: exercise, range: range, now: now, calendar: calendar)!
        }
        let week = summary(history)
        precondition(week.trend.map(\.reps) == [4, 0, 0, 0, 3, 0, 2])
        precondition(week.workouts.map(\.totalReps) == [2, 3, 4])
        precondition(week.previousReps == 8 && week.volume == 16)
        precondition(summary(history, .benchPress).volume == 4)
        precondition(summary(history, .squat).trend[4].reps == 1)
        precondition(summary([row(0, 2, weight: nil)]).volume == nil)
        mixed.workoutReport?.weightsRecorded = false
        precondition(summary([mixed], .benchPress).volume == nil)
        for range in HistoryRange.allCases {
            let empty = summary([], nil, range)
            precondition(empty.workouts.isEmpty && empty.trend.last?.isSelected == true)
            let all = summary(history, nil, range)
            precondition(all.trend.reduce(0) { $0 + $1.reps } == (range == .week ? 9 : 26))
            precondition((all.previousReps == nil) == (range == .all))
        }
        print("Watch history: calendar boundaries, mixed exercises, missing weights and previous totals passed")
    }
}
