import Foundation

struct RecordFilter: Equatable, Codable {
    enum Period: String, CaseIterable, Codable { case week, month, quarter, all, custom
        var title: String { switch self {
            case .week: String(localized: "近7天")
            case .month: String(localized: "近30天")
            case .quarter: String(localized: "近90天")
            case .all: String(localized: "全部时间")
            case .custom: String(localized: "自定义日期")
        } }
    }
    var exercise: ExerciseType?
    var period = Period.all
    var start = Calendar.current.startOfDay(for: Date())
    var end = Date()
    var tags: ExerciseTagFilter?

    var hasExerciseSelection: Bool { exercise != nil || tags?.isEmpty == false }

    func matchesExercise(_ candidate: ExerciseType) -> Bool {
        (exercise == nil || exercise == candidate) && (tags?.matches(candidate) ?? true)
    }

    func exerciseForNewRecord(lastExercise: ExerciseType) -> ExerciseType {
        let preferred = (exercise ?? lastExercise).preferredForNewWorkout
        guard let tags, !tags.matches(preferred) else { return preferred }
        return ExerciseType.trainingOptions.first(where: tags.matches) ?? preferred
    }

    mutating func updateTags(_ value: ExerciseTagFilter) {
        tags = value.isEmpty ? nil : value
        if let exercise, !matchesExercise(exercise) { self.exercise = nil }
    }

    mutating func select(_ interval: DateInterval) {
        start = interval.start; end = min(interval.end.addingTimeInterval(-1), Date()); period = .custom
    }
    func intersection(with interval: DateInterval, now: Date = Date(), calendar: Calendar = .current) -> DateInterval? {
        guard period != .all else { return interval }
        let lower: Date
        let upper: Date
        if period == .custom {
            lower = calendar.startOfDay(for: start)
            upper = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end))!
        } else {
            let days = period == .week ? 6 : period == .month ? 29 : 89
            lower = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now))!
            upper = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        }
        let a = max(lower, interval.start), b = min(upper, interval.end)
        return b > a ? DateInterval(start: a, end: b) : nil
    }
    func includes(_ item: PhoneTrainingSession) -> Bool { predicate()(item) }

    // Resolve calendar boundaries once for the entire list. Trends also exclude
    // future records when browsing all time or a custom range.
    func predicate(now: Date = Date(), calendar: Calendar = .current,
                   throughNow: Bool = false) -> (PhoneTrainingSession) -> Bool {
        let lower: Date?
        let endExclusive: Date?
        let rolling = period == .week || period == .month || period == .quarter
        switch period {
        case .all:
            lower = nil; endExclusive = nil
        case .custom:
            lower = calendar.startOfDay(for: start)
            endExclusive = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end))
        case .week, .month, .quarter:
            let days = period == .week ? 6 : period == .month ? 29 : 89
            lower = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now))
            endExclusive = nil
        }
        let matching = hasExerciseSelection ? Set(ExerciseType.allCases.filter(matchesExercise)) : nil
        return { item in
            guard item.totalReps > 0 || (!throughNow && item.correction?.reps == 0) else { return false }
            let date = item.startTime
            if let lower, date < lower { return false }
            if let endExclusive, date >= endExclusive { return false }
            if (throughNow || rolling) && !(date <= now && date.timeIntervalSinceReferenceDate.isFinite) { return false }
            guard let matching else { return true }
            return item.canAttributeTotalsToExercises && item.exercises.contains(where: matching.contains)
        }
    }
    var rangeTitle: String {
        period == .custom ? start.formatted(date: .abbreviated, time: .omitted) + " – " + end.formatted(date: .abbreviated, time: .omitted) : period.title
    }
    func reps(_ item: PhoneTrainingSession) -> Int {
        guard exercise == nil, tags?.isEmpty == false else { return item.repetitions(for: exercise) }
        return item.exercises.filter(matchesExercise).reduce(0) { $0 + item.repetitions(for: $1) }
    }
    func weight(_ item: PhoneTrainingSession) -> Double {
        guard exercise == nil, tags?.isEmpty == false else { return item.maximumWeight(for: exercise) }
        return item.exercises.filter(matchesExercise).map { item.maximumWeight(for: $0) }.max() ?? 0
    }
    func activeDuration(_ item: PhoneTrainingSession) -> TimeInterval? {
        let value: TimeInterval?
        if hasExerciseSelection {
            let all = item.exercises
            let selected = all.filter(matchesExercise)
            if item.sourceReportWithSets != nil {
                let durations = selected.compactMap { item.measuredActiveDuration(for: $0) }
                value = durations.isEmpty ? nil : durations.reduce(0, +)
            } else {
                // A manually recorded duration belongs to the whole workout.
                value = !selected.isEmpty && selected.count == all.count ? item.activeDuration : nil
            }
        } else {
            value = item.measuredActiveDuration(for: exercise)
        }
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
}
