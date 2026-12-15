import Foundation

extension ExerciseType {
    var recordName: String { switch self {
        case .benchPress: String(localized: "卧推")
        case .squat: String(localized: "深蹲")
        case .deadlift: String(localized: "硬拉")
        case .overheadPress: String(localized: "杠铃推举")
        case .frontRaise: String(localized: "哑铃前平举")
        case .bulgarianSplitSquat: String(localized: "哑铃保加利亚深蹲")
        case .barbellRow: String(localized: "杠铃划船")
        case .bicepCurl: String(localized: "哑铃弯举")
        case .dumbbellShoulderPress: String(localized: "哑铃推举")
        case .lateralRaise: String(localized: "哑铃侧平举")
        case .hammerCurl: String(localized: "哑铃锤式弯举")
        case .crunch, .russianTwist: displayName
    } }
}

struct PhoneTrainingSet: Codable, Identifiable, Equatable {
    var id = UUID()
    let exercise: ExerciseType
    let weight: Double
    let reps: Int
    var imported = false
}

extension PhoneTrainingSet {
    init?(uniformSet set: WorkoutReport.SetRecord) {
        guard let weight = set.repetitions.first?.weight,
              set.repetitions.allSatisfy({ $0.weight == weight }) else { return nil }
        self.init(id: set.id, exercise: set.exercise, weight: weight, reps: set.totalReps)
    }
}

struct PhoneTrainingSession: Codable, Identifiable, Equatable {
    struct Correction: Codable, Equatable {
        var reps: Int
        var weight: Double
    }
    var id = UUID()
    var startTime = Date()
    var endTime: Date?
    var sets: [PhoneTrainingSet] = []
    var exercise: ExerciseType
    var weight: Double
    var reps = 0
    var restEndsAt: Date?
    // Old history contains only summaries; keep it verbatim instead of inventing sets.
    var legacySummary: WorkoutHistory?
    var watchSummary: WorkoutHistory?
    var correction: Correction?
    var manualEntry: Bool?
    var note: String?
    var recordedDuration: TimeInterval?
    var reportGrouping: [[UUID]]?
    var setCorrections: [UUID: Correction]?
    private var summary: WorkoutHistory? { watchSummary ?? legacySummary }

    var sourceWorkoutReport: WorkoutReport? { summary?.workoutReport }
    var sourceReportWithSets: WorkoutReport? {
        guard let report = setCorrections == nil ? sourceWorkoutReport : workoutReport, !report.sets.isEmpty else { return nil }
        return report
    }
    var workoutReport: WorkoutReport? { try? groupedWorkoutReport() }
    func groupedWorkoutReport() throws -> WorkoutReport? {
        let source = try originalGroupedReport()
        guard let edits = setCorrections else { return source }
        guard var report = source, correction == nil, !edits.isEmpty,
              Set(edits.keys).isSubset(of: Set(report.sets.map(\.id))),
              report.hasKnownWeights || edits.count == report.sets.count else { throw RecordFileError.invalid }
        for index in report.sets.indices {
            var set = report.sets[index]
            guard let edit = edits[set.id] else { continue }
            guard (1...10_000).contains(edit.reps), WorkoutWeight.range.contains(edit.weight),
                  set.exercise.equipment != .bodyweight || edit.weight == 0 else { throw RecordFileError.invalid }
            if edit.reps != set.repetitions.count { set.correctedCount = edit.reps }
            for i in set.repetitions.indices { set.repetitions[i].weight = edit.weight }
            report.sets[index] = set
        }
        report.weightsRecorded = true
        guard report.totalReps <= 10_000 else { throw RecordFileError.invalid }
        return report
    }

    var reportDrafts: [RecordSetDraft]? {
        guard let report = workoutReport, !report.sets.isEmpty else { return nil }
        return report.sets.map { set in
            var row = RecordSetDraft(PhoneTrainingSet(id: set.id, exercise: set.exercise, weight: set.maxWeight, reps: set.totalReps))
            if set.exercise.equipment != .bodyweight && (!report.hasKnownWeights || PhoneTrainingSet(uniformSet: set) == nil) {
                row.weight = ""
            }
            return row
        }
    }

    mutating func correctSets(_ changes: [PhoneTrainingSet]) throws {
        guard let report = try originalGroupedReport(), !changes.isEmpty,
              changes.count == report.sets.count else { throw RecordFileError.invalid }
        var edits: [UUID: Correction] = [:]
        for (set, change) in zip(report.sets, changes) {
            guard set.id == change.id, change.exercise == set.exercise else { throw RecordFileError.invalid }
            if !report.hasKnownWeights || PhoneTrainingSet(uniformSet: set) != change {
                edits[set.id] = Correction(reps: change.reps, weight: change.weight)
            }
        }
        correction = nil
        setCorrections = edits.isEmpty ? nil : edits
        _ = try groupedWorkoutReport()
    }

    private func originalGroupedReport() throws -> WorkoutReport? {
        guard var report = sourceWorkoutReport else {
            guard reportGrouping == nil else { throw RecordFileError.invalid }
            return nil
        }
        guard let grouping = reportGrouping else { return report }
        let original = report.sets.flatMap(\.repetitions)
        guard grouping.count <= 1_000, grouping.allSatisfy({ !$0.isEmpty }),
              grouping.flatMap({ $0 }) == original.map(\.id) else { throw RecordFileError.invalid }
        let reps = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let exercises = Dictionary(uniqueKeysWithValues: report.sets.flatMap { set in set.repetitions.map { ($0.id, set.exercise) } })
        report.sets = try grouping.map { ids in
            guard let first = ids.first, let exercise = exercises[first], ids.allSatisfy({ exercises[$0] == exercise }) else { throw RecordFileError.invalid }
            return WorkoutReport.SetRecord(id: first, exercise: exercise, repetitions: ids.compactMap { reps[$0] })
        }
        try report.validate()
        return report
    }
    var isBodyweightOnly: Bool { exercise.equipment == .bodyweight && exercises.allSatisfy { $0.equipment == .bodyweight } }
    var hasKnownWeight: Bool { setCorrections != nil || correction != nil || (sourceWorkoutReport?.hasKnownWeights ?? true) }
    var reportMatchesCorrection: Bool {
        guard let correction, let summary else { return true }
        return correction.reps == summary.totalReps && correction.weight == summary.maxWeight
    }
    var canAttributeTotalsToExercises: Bool { sourceReportWithSets == nil || reportMatchesCorrection || exercises.count == 1 }
    // Only source-aligned sets can contribute to filters and statistics.
    var measuredSets: [PhoneTrainingSet] {
        if let report = workoutReport, reportMatchesCorrection, report.hasKnownWeights {
            return report.sets.compactMap(PhoneTrainingSet.init(uniformSet:))
        }
        return isSummary ? [] : sets
    }

    func lastRecordedWeight(for exercise: ExerciseType) -> Double? {
        guard totalReps > 0 else { return nil }
        if let report = sourceReportWithSets {
            if reportMatchesCorrection, report.hasKnownWeights {
                return report.sets.last { $0.exercise == exercise }?.repetitions.last?.weight
            }
            // A corrected maximum can only be attributed to an unambiguous exercise.
            guard report.sets.first?.exercise == exercise,
                  report.sets.allSatisfy({ $0.exercise == exercise }) else { return nil }
            return correction?.weight
        }
        if let summary { return summary.exerciseType == exercise ? maxWeight : nil }
        return sets.last { $0.exercise == exercise && $0.reps > 0 }?.weight
    }
    func repetitions(for exercise: ExerciseType?) -> Int {
        guard let exercise else { return totalReps }
        if let report = sourceReportWithSets {
            guard reportMatchesCorrection else { return exercises == [exercise] ? totalReps : 0 }
            return report.sets.filter { $0.exercise == exercise }.reduce(0) { $0 + $1.totalReps }
        }
        if let summary { return summary.exerciseType == exercise ? totalReps : 0 }
        return sets.filter { $0.exercise == exercise }.reduce(0) { $0 + $1.reps }
    }
    func maximumWeight(for exercise: ExerciseType?) -> Double {
        guard let exercise else { return maxWeight }
        if let report = sourceReportWithSets {
            guard reportMatchesCorrection else { return exercises == [exercise] ? maxWeight : 0 }
            return report.sets.filter { $0.exercise == exercise }.map(\.maxWeight).max() ?? 0
        }
        if let summary { return summary.exerciseType == exercise ? maxWeight : 0 }
        return sets.filter { $0.exercise == exercise }.map(\.weight).max() ?? 0
    }
    func measuredActiveDuration(for exercise: ExerciseType?) -> TimeInterval? {
        guard let exercise, let report = sourceWorkoutReport else { return activeDuration }
        guard reportMatchesCorrection else { return nil }
        let sets = report.sets.filter { $0.exercise == exercise }
        return WorkoutReport.measuredDuration(sets.flatMap(\.repetitions))
    }
    var totalReps: Int {
        if setCorrections != nil, let report = workoutReport { return report.totalReps }
        return correction?.reps ?? summary?.totalReps ?? sets.reduce(0) { $0 + $1.reps }
    }
    var maxWeight: Double {
        if setCorrections != nil, let report = workoutReport { return report.maxWeight }
        return correction?.weight ?? summary?.maxWeight ?? sets.map(\.weight).max() ?? weight
    }
    var isSummary: Bool { summary != nil }
    var displayDuration: TimeInterval? { activeDuration }
    var duration: TimeInterval { summary?.duration ?? max(0, (endTime ?? Date()).timeIntervalSince(startTime)) }
    var activeDuration: TimeInterval? {
        if manualEntry == true { return recordedDuration }
        guard let summary, correction.map({ $0.reps == summary.totalReps }) ?? true else { return nil }
        return summary.activeDuration ?? sourceWorkoutReport?.measuredDuration
    }
    var exercises: [ExerciseType] {
        if let report = sourceReportWithSets {
            return ExerciseType.allCases.filter { exercise in report.sets.contains { $0.exercise == exercise } }
        }
        if let summary { return [summary.exerciseType] }
        if sets.isEmpty { return [exercise] }
        return ExerciseType.allCases.filter { exercise in sets.contains { $0.exercise == exercise && $0.reps > 0 } }
    }
    var volume: Double? {
        if setCorrections != nil { return workoutReport?.totalWeight }
        if let report = sourceWorkoutReport, !report.hasKnownWeights { return nil }
        if let summary {
            guard totalReps == summary.totalReps, maxWeight == summary.maxWeight else { return nil }
            return summary.totalWeight
        }
        return sets.reduce(0) { $0 + $1.weight * Double($1.reps) }
    }
}
