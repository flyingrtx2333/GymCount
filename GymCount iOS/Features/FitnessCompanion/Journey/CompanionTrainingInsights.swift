import Foundation

struct CompanionTrainingInsights {
    struct SetSummary {
        let exercise: ExerciseType
        let weight: Double
        let counts: [Int]
    }

    struct Progress {
        let current: SetSummary
        let previous: Int
        let firstTogether: Int?
        var last: Int { current.counts.last ?? 0 }
    }

    struct Entry: Identifiable {
        let id: UUID
        let day: Int
        let reps: Int
        let sharedDay: Int
        let exercise: ExerciseType?
        let progress: Progress?
        let milestone: Int?
    }

    static let milestones: Set<Int> = [1, 3, 7, 15, 30, 60, 100, 365]
    private(set) var journal: [Entry] = []
    private(set) var days = 0
    private(set) var lastDate: Date?
    private(set) var lastSharedEnd: Date?
    private var usualHours = Set<Int>()

    func usuallyTrains(at date: Date, calendar: Calendar) -> Bool {
        usualHours.contains(calendar.component(.hour, from: date))
    }
    var bond: CompanionBond { CompanionBond(days: days) }
    private(set) var frequent: ExerciseType?
    private(set) var interval: Int?
    private(set) var lastExercise: ExerciseType?
    private(set) var lastTotals: [ExerciseType: Int] = [:]
    private(set) var latest: [ExerciseType: SetSummary] = [:]
    private(set) var bestSets: [ExerciseType: [Double: Int]] = [:]

    init() {}

    init(records: [PhoneTrainingSession], memory: CompanionMemory, now: Date,
         calendar: Calendar = TrainingPlanCalendar.local) {
        let cutoff = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) ?? now
        var recent: [Date] = []
        var hours: [Int: Set<Int>] = [:]
        var frequency: [ExerciseType: Set<Int>] = [:]
        var firstSeen = Set<ExerciseType>()
        var origins: [ExerciseType: SetSummary] = [:]
        var previousDay: Int?
        var seen = Set<UUID>()
        let ordered = records.sorted {
            $0.startTime == $1.startTime ? $0.id.uuidString < $1.id.uuidString : $0.startTime < $1.startTime
        }
        for record in ordered where record.startTime <= now && record.totalReps > 0 && seen.insert(record.id).inserted {
            if Task.isCancelled { return }
            let date = record.startTime
            let day = TrainingPlanCalendar.key(date, in: calendar)
            let exercises = record.exercises
            let together = memory.includes(date)
            let single = exercises.count == 1 && record.canAttributeTotalsToExercises ? exercises.first : nil
            lastExercise = single
            if date >= cutoff {
                let start = calendar.startOfDay(for: date)
                if recent.last != start {
                    recent.append(start)
                    hours[calendar.component(.hour, from: date), default: []].insert(day)
                }
                if record.canAttributeTotalsToExercises {
                    for exercise in exercises where record.repetitions(for: exercise) > 0 {
                        frequency[exercise, default: []].insert(day)
                    }
                }
            }
            // Do not silently drop a mixed-load set, a corrected summary or an
            // intervening session when comparing two last sets.
            let sets = Self.measuredSets(record)
            for set in sets where set.reps > 0 && set.weight.isFinite &&
                (set.weight > 0 || set.exercise.equipment == .bodyweight) {
                bestSets[set.exercise, default: [:]][set.weight] = max(set.reps, bestSets[set.exercise]?[set.weight] ?? 0)
            }
            let summaries = Self.summaries(sets)
            var progress: Progress?
            for exercise in exercises {
                let prior = latest[exercise]
                let next = summaries[exercise]
                latest[exercise] = next
                lastTotals[exercise] = exercise == single ? record.totalReps : nil
                if progress == nil, let prior, let next, prior.weight == next.weight,
                   prior.counts.count == next.counts.count,
                   let before = prior.counts.last, let after = next.counts.last, after > before {
                    let origin = origins[exercise]
                    let comparable = origin?.weight == next.weight && origin?.counts.count == next.counts.count
                    progress = Progress(current: next, previous: before,
                                        firstTogether: comparable ? origin?.counts.last : nil)
                }
                // A missing first set must never turn a later workout into "our first".
                if together && firstSeen.insert(exercise).inserted { origins[exercise] = next }
            }
            lastDate = date
            guard together else { continue }
            let end = record.endTime ?? date.addingTimeInterval(record.isSummary ? record.duration : 0)
            lastSharedEnd = end >= date && end <= now ? end : date
            let first = day != previousDay
            if first { days += 1; previousDay = day }
            journal.append(Entry(id: record.id, day: day, reps: record.totalReps,
                                 sharedDay: days, exercise: single, progress: progress,
                                 milestone: first && Self.milestones.contains(days) ? days : nil))
        }
        journal.reverse()
        for (hour, days) in hours where days.count >= 3 && days.count*2 >= recent.count {
            usualHours.insert(hour)
        }
        frequent = ExerciseType.allCases.filter { (frequency[$0]?.count ?? 0) >= 3 }
            .max { (frequency[$0]?.count ?? 0) < (frequency[$1]?.count ?? 0) }
        // A pattern describes past sessions. It never creates a calendar event or reminder.
        let dates = recent.suffix(4)
        let gaps = zip(dates, dates.dropFirst()).compactMap { Self.distance(from: $0, to: $1, calendar: calendar) }
        if gaps.count == 3, let gap = gaps.first, (1...7).contains(gap), gaps.allSatisfy({ $0 == gap }) {
            interval = gap
        }
    }

    private static func measuredSets(_ record: PhoneTrainingSession) -> [PhoneTrainingSet] {
        if record.isSummary {
            guard let report = record.workoutReport, record.reportMatchesCorrection, report.hasKnownWeights,
                  report.totalReps == record.totalReps else { return [] }
            let sets = report.sets.compactMap(PhoneTrainingSet.init(uniformSet:))
            return sets.count == report.sets.count ? sets : []
        }
        return record.sets.contains(where: \.imported) ? [] : record.sets
    }

    private static func summaries(_ sets: [PhoneTrainingSet]) -> [ExerciseType: SetSummary] {
        return Dictionary(grouping: sets, by: \.exercise).compactMapValues { group in
            guard let first = group.first, first.weight.isFinite,
                  first.weight > 0 || first.exercise.equipment == .bodyweight,
                  group.allSatisfy({ $0.reps > 0 && $0.weight == first.weight }) else { return nil }
            return SetSummary(exercise: first.exercise, weight: first.weight, counts: group.map(\.reps))
        }
    }

    static func distance(from date: Date?, to now: Date, calendar: Calendar) -> Int? {
        date.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0),
                                             to: calendar.startOfDay(for: now)).day }
    }
}
