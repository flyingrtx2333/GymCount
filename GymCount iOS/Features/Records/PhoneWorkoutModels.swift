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

enum RecordTimeMetric: String, CaseIterable, Hashable {
    case active

    var title: String { String(localized: "训练时长") }

    func seconds(in record: PhoneTrainingSession, exercise: ExerciseType? = nil) -> TimeInterval? {
        let value = record.measuredActiveDuration(for: exercise)
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
}

enum RecordChartGranularity: String, CaseIterable, Codable, Hashable {
    case automatic, day, week, month

    var title: String {
        switch self {
        case .automatic: String(localized: "自动汇总")
        case .day: String(localized: "按日")
        case .week: String(localized: "按周")
        case .month: String(localized: "按月")
        }
    }

    var recordsTitle: String {
        switch self {
        case .automatic, .day: String(localized: "每日记录")
        case .week: String(localized: "每周记录")
        case .month: String(localized: "每月记录")
        }
    }

    func resolved(for dates: [Date], calendar: Calendar = .current) -> Self {
        guard self == .automatic else { return self }
        guard let first = dates.min(), let last = dates.max() else { return .day }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: first), to: calendar.startOfDay(for: last)).day ?? 0
        return days <= 45 ? .day : days <= 180 ? .week : .month
    }

    var component: Calendar.Component {
        switch self {
        case .automatic, .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }

    func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86400)
    }
}

struct RecordDurationDay: Identifiable, Equatable {
    let id: Date
    let range: DateInterval
    let seconds: TimeInterval
    let measuredRecords: Int
    let recordCount: Int

    static func summarize(_ records: [PhoneTrainingSession], metric: RecordTimeMetric, granularity: RecordChartGranularity = .day, calendar: Calendar = .current, exercise: ExerciseType? = nil) -> [Self] {
        let grouping = granularity.resolved(for: records.map(\.startTime), calendar: calendar)
        return Dictionary(grouping: records, by: { grouping.interval(containing: $0.startTime, calendar: calendar).start }).compactMap { start, records in
            let values = records.compactMap { metric.seconds(in: $0, exercise: exercise) }
            guard !values.isEmpty else { return nil }
            return Self(id: start, range: grouping.interval(containing: start, calendar: calendar), seconds: values.reduce(0, +), measuredRecords: values.count, recordCount: records.count)
        }.sorted { $0.id < $1.id }
    }
}

struct RecordTrendBucket: Identifiable, Equatable {
    let id: Date
    let range: DateInterval
    let sessions: Int
    let reps: Int
    let weight: Double

    static func summarize(_ records: [PhoneTrainingSession], granularity: RecordChartGranularity,
                          calendar: Calendar = .current, reps: (PhoneTrainingSession) -> Int,
                          weight: (PhoneTrainingSession) -> Double) -> [Self] {
        let grouping = granularity.resolved(for: records.map(\.startTime), calendar: calendar)
        return Dictionary(grouping: records, by: { grouping.interval(containing: $0.startTime, calendar: calendar).start }).map { start, rows in
            Self(id: start, range: grouping.interval(containing: start, calendar: calendar), sessions: rows.count,
                 reps: rows.reduce(0) { $0 + reps($1) }, weight: rows.map(weight).max() ?? 0)
        }.sorted { $0.id < $1.id }
    }
}

// Editable text is preserved verbatim so unfinished fields survive relaunch.
struct RecordSetDraft: Codable, Identifiable, Hashable {
    var id = UUID()
    var exercise: ExerciseType
    var weight = ""
    var reps = ""
    var imported = false
    init(exercise: ExerciseType, weight: String = "") {
        self.exercise = exercise
        self.weight = exercise.equipment == .bodyweight ? "0" : weight
    }
    init(_ set: PhoneTrainingSet) {
        id = set.id; exercise = set.exercise; weight = WorkoutWeight.inputText(set.weight); reps = String(set.reps); imported = set.imported
    }
    var parsed: PhoneTrainingSet? { parsed(maxReps: 999) }
    func parsed(maxReps: Int) -> PhoneTrainingSet? {
        guard let weight = WorkoutWeight.parse(weight), WorkoutWeight.range.contains(weight),
              let reps = Int(reps), (1...maxReps).contains(reps) else { return nil }
        return PhoneTrainingSet(id: id, exercise: exercise, weight: weight, reps: reps, imported: imported)
    }
}

struct RecordEditorDraft: Codable, Identifiable, Hashable {
    var id = UUID()
    var recordID: UUID?
    var date = Date()
    var sets: [RecordSetDraft]
    var duration = ""
    var summaryReps = ""
    var summaryWeight = ""
    var note = ""

    mutating func selectExercise(_ exercise: ExerciseType, for setID: UUID,
                                 suggestedWeight: (ExerciseType) -> Double?) {
        guard let index = sets.firstIndex(where: { $0.id == setID }),
              sets[index].exercise != exercise else { return }
        if exercise.equipment == .bodyweight {
            sets[index].weight = "0"
        } else if sets[index].exercise.equipment != exercise.equipment || sets[index].weight.isEmpty {
            let last = sets[..<index].last { set in
                set.exercise.equipment == exercise.equipment && WorkoutWeight.parse(set.weight).map(WorkoutWeight.range.contains) == true
            }
            sets[index].weight = last?.weight ?? suggestedWeight(exercise).map { WorkoutWeight.inputText($0) } ?? ""
        }
        sets[index].exercise = exercise
    }
}

struct RecordSnapshot: Codable, Equatable {
    var version = 4
    var session: PhoneTrainingSession?
    var history: [PhoneTrainingSession] = []
    var deletedIDs: Set<UUID> = []
    var editorDrafts: [RecordEditorDraft] = []
    var lastExercise: ExerciseType = .benchPress
    var lastWeight: Double?
    var lastSyncAt: Date?
}

struct RecordReportSensorBackup: Codable {
    let workoutID: UUID
    let timeline: WorkoutTimeline
}

struct RecordBackup: Codable {
    var format = "com.flyingrtx.powerreps.records"
    var version = 4
    var createdAt = Date()
    var snapshot: RecordSnapshot
    var timelines: [WorkoutTimeline]? = nil
    var reportSensors: [RecordReportSensorBackup]? = nil
    var trainingPlan: Data? = nil
}

struct RecordRestorePreview: Identifiable {
    let id = UUID()
    let backup: RecordBackup
    let added: Int
    let skipped: Int
    let drafts: Int
    let recoverable: Int
    let draftsIncludingDeleted: Int
}

enum RecordFileError: LocalizedError {
    case invalid, unsupported, unavailable, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalid: return String(localized: "备份文件损坏或内容无效")
        case .unsupported: return String(localized: "不支持此备份版本")
        case .unavailable: return String(localized: "记录未能保存，请重试")
        case .tooLarge: return String(localized: "训练记录备份不能超过 256 MB")
        }
    }
}
