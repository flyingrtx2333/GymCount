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
        var last: Int { current.counts.last ?? 0 }
    }

    struct Entry: Identifiable {
        let id: UUID
        let start: Date
        let day: Int
        let reps: Int
        let exercise: ExerciseType?
        let progress: Progress?
        let milestone: Int?
        let returnAfter: Int?
        let met: Bool
    }

    static let milestones: Set<Int> = [1, 3, 7, 15, 30, 60, 100, 365]
    private(set) var journal: [Entry] = []
    private(set) var fulfilled = Set<Int>()
    private(set) var days = 0
    private(set) var lastDate: Date?
    private(set) var recentDays = 0
    private(set) var favorite: ExerciseType?
    private(set) var usualHour: Int?
    private(set) var latest: [ExerciseType: SetSummary] = [:]

    init() {}

    init(records: [PhoneTrainingSession], memory: CompanionMemory, now: Date,
         calendar: Calendar = TrainingPlanCalendar.local) {
        let appointments = memory.appointments.days
        let cutoff = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) ?? now
        var recent = Set<Int>()
        var frequency = [ExerciseType: Int]()
        var hours = [Int: Int]()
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
            if date >= cutoff {
                recent.insert(day)
                hours[calendar.component(.hour, from: date), default: 0] += 1
                if record.canAttributeTotalsToExercises {
                    for exercise in exercises { frequency[exercise, default: 0] += 1 }
                }
            }
            // Do not silently drop a mixed-load set, a corrected summary or an
            // intervening session when comparing two last sets.
            let summaries = Self.summaries(record)
            var progress: Progress?
            for exercise in exercises {
                let prior = latest[exercise]
                let next = summaries[exercise]
                latest[exercise] = next
                if progress == nil, let prior, let next, prior.weight == next.weight,
                   prior.counts.count == next.counts.count,
                   let before = prior.counts.last, let after = next.counts.last, after > before {
                    progress = Progress(current: next, previous: before)
                }
            }
            let gap = Self.distance(from: lastDate, to: date, calendar: calendar)
            lastDate = date
            guard memory.includes(date) else { continue }
            let first = day != previousDay
            if first { days += 1; previousDay = day }
            let met = first && appointments.contains(day)
            if met { fulfilled.insert(day) }
            journal.append(Entry(id: record.id, start: date, day: day, reps: record.totalReps,
                                 exercise: exercises.count == 1 ? exercises.first : nil, progress: progress,
                                 milestone: first && Self.milestones.contains(days) ? days : nil,
                                 returnAfter: gap.flatMap { $0 >= 3 ? $0 : nil }, met: met))
        }
        journal.reverse()
        recentDays = recent.count
        favorite = ExerciseType.allCases.filter { frequency[$0] != nil }
            .max { frequency[$0, default: 0] < frequency[$1, default: 0] }
        usualHour = hours.keys.sorted().max { hours[$0, default: 0] < hours[$1, default: 0] }
    }

    private static func summaries(_ record: PhoneTrainingSession) -> [ExerciseType: SetSummary] {
        let sets: [PhoneTrainingSet]
        if record.isSummary {
            guard let report = record.workoutReport, record.reportMatchesCorrection, report.hasKnownWeights,
                  report.totalReps == record.totalReps else { return [:] }
            sets = report.sets.compactMap(PhoneTrainingSet.init(uniformSet:))
            guard sets.count == report.sets.count else { return [:] }
        } else {
            guard !record.sets.contains(where: \.imported) else { return [:] }
            sets = record.sets
        }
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
