import Foundation

enum HistoryRange: String, CaseIterable {
    case week, month, halfYear, year, all

    var title: String {
        switch self {
        case .week: String(localized: "近一周")
        case .month: String(localized: "近一个月")
        case .halfYear: String(localized: "近半年")
        case .year: String(localized: "近一年")
        case .all: String(localized: "全部时间")
        }
    }

    var offset: (Calendar.Component, Int)? {
        switch self {
        case .week: (.day, -7)
        case .month: (.month, -1)
        case .halfYear: (.month, -6)
        case .year: (.year, -1)
        case .all: nil
        }
    }
}

struct HistoryTrendPoint: Identifiable {
    var id: Int { index }
    let index: Int
    let label: String
    var reps: Int
    let isSelected: Bool
}


struct WatchHistorySummary {
    var workouts: [WorkoutHistory] = []
    var trend: [HistoryTrendPoint] = []
    var volume: Double?
    var previousReps: Int?

    static func make(_ history: [WorkoutHistory], exercise: ExerciseType?, range: HistoryRange,
                     now: Date = Date(), calendar: Calendar = .current) -> Self? {
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        var start: Date
        var previousStart: Date?
        if let (unit, offset) = range.offset {
            guard let date = calendar.date(byAdding: unit, value: offset, to: end) else { return nil }
            start = date
            previousStart = calendar.date(byAdding: unit, value: offset, to: start)
        } else {
            start = today
        }

        var included: [(workout: WorkoutHistory, reps: Int)] = []
        var previous = 0
        for item in history where item.date <= now {
            if let previousStart, item.date < previousStart { continue }
            if item.workoutReport == nil, let exercise, item.exerciseType != exercise { continue }
            let reps = repetitions(in: item, selectedExercise: exercise)
            guard reps > 0 else { continue }
            if range == .all {
                start = min(start, item.date)
            } else if item.date < start {
                previous += reps
                continue
            }
            included.append((item, reps))
        }
        if range == .all { start = calendar.startOfDay(for: start) }
        // Watch normally prepends new sessions. Keep a stable fallback for imported history.
        if !zip(included, included.dropFirst()).allSatisfy({ $0.workout.date >= $1.workout.date }) {
            included.sort { $0.workout.date > $1.workout.date }
        }
        let days = max(1, calendar.dateComponents([.day], from: start, to: end).day ?? 1)
        let step = max(1, (days + 6) / 7)
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate(range == .all ? "yMd" : "Md")
        var points: [HistoryTrendPoint] = []
        var starts: [Date] = []
        for offset in stride(from: 0, to: days, by: step) {
            guard let from = calendar.date(byAdding: .day, value: offset, to: start),
                  let to = calendar.date(byAdding: .day, value: min(days, offset + step), to: start) else { return nil }
            starts.append(from)
            points.append(.init(index: offset, label: formatter.string(from: from), reps: 0, isSelected: to == end))
        }

        // Walk newest to oldest once, preserving the previous volume summation order.
        var bucket = points.count - 1
        var volume: Double? = 0
        for (item, reps) in included {
            while bucket > 0 && item.date < starts[bucket] { bucket -= 1 }
            points[bucket].reps += reps
            volume = volume.flatMap { sum in trainingWeight(in: item, selectedExercise: exercise).map { sum + $0 } }
        }
        return Self(workouts: included.map(\.workout), trend: points, volume: volume,
                    previousReps: previousStart == nil ? nil : previous)
    }

    static func repetitions(in workout: WorkoutHistory, selectedExercise: ExerciseType?) -> Int {
        guard let report = workout.workoutReport else { return workout.totalReps }
        return report.sets.filter { selectedExercise == nil || $0.exercise == selectedExercise }.reduce(0) { $0 + $1.totalReps }
    }

    private static func trainingWeight(in workout: WorkoutHistory, selectedExercise: ExerciseType?) -> Double? {
        guard let report = workout.workoutReport else { return workout.totalWeight }
        guard report.hasKnownWeights else { return nil }
        return report.sets.filter { selectedExercise == nil || $0.exercise == selectedExercise }.reduce(0) { $0 + $1.totalWeight }
    }

}
