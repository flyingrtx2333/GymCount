import Foundation
import Combine

struct PlannedExercise: Codable, Equatable, Identifiable {
    var exercise: ExerciseType
    var sets: Int
    var reps: Int
    var id: ExerciseType { exercise }
}

enum TrainingDayTheme: String, Codable {
    case strength, upper, legsAndArms, shouldersAndArms, abs

    var title: String {
        switch self {
        case .strength: String(localized: "基础力量")
        case .abs: ExerciseMuscle.abs.title
        case .upper: String(localized: "上肢训练")
        case .legsAndArms: String(localized: "腿与手臂")
        case .shouldersAndArms: String(localized: "肩与手臂")
        }
    }
}

struct PlannedTrainingDay: Codable, Equatable {
    var name = ""
    var theme: TrainingDayTheme?
    var exercises: [PlannedExercise] = []

    var isRest: Bool { exercises.isEmpty }
    var title: String {
        if isRest { return String(localized: "休息日") }
        if !name.isEmpty { return name }
        if let theme { return theme.title }
        return String(localized: "训练日")
    }
    var target: Int { exercises.reduce(0) { $0 + $1.sets } }
    var isValid: Bool {
        Set(exercises.map(\.id)).count == exercises.count &&
        exercises.allSatisfy { (1...99).contains($0.sets) && (1...999).contains($0.reps) }
    }
}

enum TrainingPlanCalendar {
    static var local: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
    // Civil dates keep their identity when the user changes time zones.
    static func key(_ date: Date, in calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
    static func date(for key: Int, in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100))
    }
    static func week(of date: Date, in calendar: Calendar) -> [Date] {
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        let day = calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: day) }
    }
}

struct TrainingPlanSchedule: Codable, Equatable {
    struct Rule: Codable, Equatable {
        let weekday: Int
        let from: Int
        let day: PlannedTrainingDay
    }
    private(set) var startsOn: Int?
    private var rules: [Rule] = []
    private var exceptions: [Int: PlannedTrainingDay] = [:]
    var isValid: Bool {
        rules.allSatisfy { (1...7).contains($0.weekday) && $0.day.isValid } && exceptions.values.allSatisfy(\.isValid)
    }

    func day(on date: Date, in calendar: Calendar) -> PlannedTrainingDay? {
        let key = TrainingPlanCalendar.key(date, in: calendar)
        guard let startsOn, key >= startsOn else { return nil }
        let weekday = calendar.component(.weekday, from: date)
        return exceptions[key] ?? rules.last { $0.weekday == weekday && $0.from <= key }?.day ?? PlannedTrainingDay()
    }

    func reminderDays(today: TrainingPlanActivity.Day, now: Date, calendar: Calendar) -> (skip: Set<String>, planned: Set<String>) {
        var skip = Set<String>()
        var planned = Set<String>()
        guard startsOn != nil else { return (skip, planned) }
        for offset in 0..<60 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let plan = day(on: date, in: calendar) else { continue }
            let key = TrainingReminderPlan.dayKey(date, calendar: calendar)
            if plan.isRest || (offset == 0 && today.completed(plan) >= plan.target) { skip.insert(key) }
            else { planned.insert(key) }
        }
        return (skip, planned)
    }

    func nextTraining(after date: Date, in calendar: Calendar) -> (Date, PlannedTrainingDay)? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) else { return nil }
        let first = TrainingPlanCalendar.key(tomorrow, in: calendar)
        // Between changes a full week covers all possible weekdays. Check the week
        // after each exception as well, in case it suppressed a recurring session.
        var boundaries: Set<Date> = [tomorrow]
        for rule in rules where rule.from >= first {
            if let start = TrainingPlanCalendar.date(for: rule.from, in: calendar) { boundaries.insert(start) }
        }
        for key in exceptions.keys where key >= first {
            if let start = TrainingPlanCalendar.date(for: key, in: calendar),
               let after = calendar.date(byAdding: .day, value: 1, to: start) {
                boundaries.insert(start)
                boundaries.insert(after)
            }
        }
        for start in boundaries.sorted() {
            for offset in 0..<7 {
                if let candidate = calendar.date(byAdding: .day, value: offset, to: start),
                   let plan = day(on: candidate, in: calendar), !plan.isRest { return (candidate, plan) }
            }
        }
        return nil
    }

    mutating func set(_ day: PlannedTrainingDay, on date: Date, repeating: Bool, today: Date, in calendar: Calendar) {
        let key = TrainingPlanCalendar.key(date, in: calendar)
        let todayKey = TrainingPlanCalendar.key(today, in: calendar)
        guard key >= todayKey else { return }
        startsOn = min(startsOn ?? todayKey, todayKey)
        if repeating {
            let weekday = calendar.component(.weekday, from: date)
            rules.removeAll { $0.weekday == weekday && $0.from >= key }
            rules.append(Rule(weekday: weekday, from: key, day: day))
            exceptions[key] = nil
        } else {
            exceptions[key] = day
        }
    }

    mutating func adopt(_ week: [Int: PlannedTrainingDay], today: Date, in calendar: Calendar) {
        let key = TrainingPlanCalendar.key(today, in: calendar)
        startsOn = min(startsOn ?? key, key)
        rules.removeAll { $0.from >= key }
        exceptions = exceptions.filter { $0.key < key }
        for weekday in 1...7 {
            rules.append(Rule(weekday: weekday, from: key, day: week[weekday] ?? PlannedTrainingDay()))
        }
    }
}

@MainActor
final class TrainingPlanStore: ObservableObject {
    @Published private(set) var schedule = TrainingPlanSchedule()
    @Published private(set) var error: String?
    private let url: URL
    private var readable = true

    init(url: URL) {
        self.url = url
        reload()
    }
    func reload() {
        do {
            let saved = try JSONDecoder().decode(TrainingPlanSchedule.self, from: Data(contentsOf: url))
            guard saved.isValid else { throw CocoaError(.fileReadCorruptFile) }
            schedule = saved
        } catch let failure as CocoaError where failure.code == .fileReadNoSuchFile {
            schedule = TrainingPlanSchedule()
        } catch {
            readable = false
            self.error = String(localized: "训练计划读取失败，请重试")
            return
        }
        readable = true
        error = nil
    }
    func save(_ day: PlannedTrainingDay, on date: Date, repeating: Bool, now: Date = .now) -> Bool {
        let calendar = TrainingPlanCalendar.local
        guard calendar.startOfDay(for: date) >= calendar.startOfDay(for: now) else {
            error = String(localized: "日期已变更，请重新选择")
            return false
        }
        var next = schedule
        next.set(day, on: date, repeating: repeating, today: now, in: calendar)
        return commit(next)
    }
    func adopt(_ week: [Int: PlannedTrainingDay], now: Date = .now) -> Bool {
        var next = schedule
        next.adopt(week, today: now, in: TrainingPlanCalendar.local)
        return commit(next)
    }
    func backupData() throws -> Data {
        guard readable else { throw CocoaError(.fileReadCorruptFile) }
        return try JSONEncoder().encode(schedule)
    }

    func restore(_ plan: TrainingPlanSchedule) throws {
        guard plan.isValid, commit(plan) else { throw CocoaError(.fileWriteUnknown) }
    }

    private func commit(_ next: TrainingPlanSchedule) -> Bool {
        guard readable else { return false }
        do {
            guard next.isValid else { throw CocoaError(.coderInvalidValue) }
            let data = try JSONEncoder().encode(next)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            schedule = next
            error = nil
            return true
        } catch {
            self.error = String(localized: "训练计划保存失败，请重试")
            return false
        }
    }
}

struct TrainingPlanActivity {
    struct Day {
        var repsPerSet: [ExerciseType: [Int]] = [:]
        var duration: TimeInterval?
        var hasRecords = false
        var totalReps = 0

        func completed(_ item: PlannedExercise) -> Int {
            let qualifying = repsPerSet[item.exercise, default: []].lazy.filter { $0 >= item.reps }
            return qualifying.prefix(item.sets).count
        }
        #if GYMCOUNT_SYNC
        func remainingTarget(_ plan: PlannedTrainingDay, current: LiveWorkoutState) -> Int? {
            guard !plan.isRest, let closed = current.closedPlanSets,
                  let item = plan.exercises.first(where: { $0.exercise == current.exercise }) else { return nil }
            let done = (closed[item.exercise.rawValue] ?? []).filter { $0 >= item.reps }.count
            return completed(item) + done < item.sets ? item.reps : nil
        }

        func planMilestone(_ plan: PlannedTrainingDay, previous: LiveWorkoutState?, current: LiveWorkoutState) -> LiveWorkoutCue? {
            guard let closed = current.closedPlanSets, !plan.isRest else { return nil }
            var progress = self
            for item in plan.exercises {
                progress.repsPerSet[item.exercise, default: []] += closed[item.exercise.rawValue] ?? []
            }
            guard let item = plan.exercises.first(where: { $0.exercise == current.exercise }),
                  current.repetitions >= item.reps,
                  previous?.group != current.group || previous?.exercise != current.exercise || (previous?.repetitions ?? 0) < item.reps
            else { return nil }
            let completed = progress.completed(item)
            guard completed < item.sets else { return nil }
            if completed + 1 < item.sets { return .plannedSet }
            return progress.completed(plan) + 1 == plan.target ? .dailyGoal : .plannedExercise
        }
        #endif

        func completed(_ plan: PlannedTrainingDay) -> Int {
            plan.exercises.reduce(0) { $0 + completed($1) }
        }
    }
    private var days: [Int: Day] = [:]
    private(set) var recent: [ExerciseType: Int] = [:]

    init(records: [PhoneTrainingSession] = [], now: Date = .now, calendar: Calendar = TrainingPlanCalendar.local,
         countingFrom: Int? = nil) {
        let since = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) ?? now
        let firstPlanDay = countingFrom.flatMap { TrainingPlanCalendar.date(for: $0, in: calendar) } ?? .distantPast
        let earliest = min(since, firstPlanDay)
        // PhoneWorkoutStore already merges duplicate sync deliveries by workout ID.
        for record in records where record.startTime >= earliest && record.startTime <= now && record.totalReps > 0 {
            if Task.isCancelled { return }
            if record.startTime >= since, record.canAttributeTotalsToExercises {
                for exercise in record.exercises where record.repetitions(for: exercise) > 0 {
                    recent[exercise, default: 0] += 1
                }
            }
            guard record.startTime >= firstPlanDay else { continue }
            let key = TrainingPlanCalendar.key(record.startTime, in: calendar)
            days[key, default: Day()].hasRecords = true
            days[key, default: Day()].totalReps += record.totalReps
            if let seconds = record.activeDuration, seconds.isFinite, seconds >= 0 {
                days[key, default: Day()].duration = (days[key]?.duration ?? 0) + seconds
            }
            if record.isSummary {
                // Report grouping is independent of measured load. A corrected rep total
                // that disagrees with the report cannot be attributed to individual sets.
                guard let report = record.workoutReport, report.totalReps == record.totalReps else { continue }
                for set in report.sets where set.totalReps > 0 {
                    days[key, default: Day()].repsPerSet[set.exercise, default: []].append(set.totalReps)
                }
            } else {
                for set in record.sets where !set.imported && set.reps > 0 {
                    days[key, default: Day()].repsPerSet[set.exercise, default: []].append(set.reps)
                }
            }
        }
    }
    func day(on date: Date, in calendar: Calendar) -> Day {
        days[TrainingPlanCalendar.key(date, in: calendar)] ?? Day()
    }
}

enum TrainingVolume: Int, CaseIterable {
    case light = -1, standard = 0, advanced = 1

    var title: String {
        switch self {
        case .light: String(localized: "轻量")
        case .standard: String(localized: "标准")
        case .advanced: String(localized: "进阶")
        }
    }

    func sets(for exercise: ExerciseType) -> Int {
        let standard: Int = switch exercise {
        case .bicepCurl, .hammerCurl, .frontRaise, .lateralRaise: 2
        default: 3
        }
        return standard + rawValue
    }
}

enum TrainingPlanRecommendations {
    static func week(weekdays: Set<Int>, equipment: Set<ExerciseEquipment>,
                     recent: [ExerciseType: Int], volume: TrainingVolume = .standard) -> [Int: PlannedTrainingDay] {
        let supported = ExerciseType.trainingOptions.filter { $0.canStartWorkout && equipment.contains($0.equipment) }
        // Pick the most familiar eligible alternative in each movement slot. Template
        // order breaks ties, including for a first-time user without any history.
        func slot(_ choices: [ExerciseType], _ reps: Int) -> PlannedExercise? {
            let eligible = choices.filter(supported.contains)
            guard let best = eligible.sorted(by: { recent[$0, default: 0] > recent[$1, default: 0] }).first else { return nil }
            return PlannedExercise(exercise: best, sets: volume.sets(for: best), reps: reps)
        }
        let squat = slot([.squat, .bulgarianSplitSquat], 8)
        let bench = slot([.benchPress], 8)
        let press = slot([.dumbbellShoulderPress], 10)
        let raise = slot([.lateralRaise, .frontRaise], 12)
        let curl = slot([.bicepCurl, .hammerCurl], 10)
        let templates: [(TrainingDayTheme, [PlannedExercise?])]
        let core = [slot([.crunch], 12), slot([.russianTwist], 10)].compactMap { $0 }
        if !core.isEmpty && squat == nil && bench == nil && curl == nil {
            templates = [(.abs, core)]
        } else if squat != nil && curl != nil {
            templates = weekdays.count == 1 ? [(.strength, [squat, bench, curl])] :
                [(.legsAndArms, [squat, curl]), (.upper, [bench, press, raise]), (.strength, [squat, bench])]
        } else if squat != nil || bench != nil {
            templates = [(.strength, [squat, bench]), (.strength, [bench, squat])]
        } else {
            templates = [(.shouldersAndArms, [press, curl]), (.shouldersAndArms, [raise, curl, press])]
        }
        let ordered = [2, 3, 4, 5, 6, 7, 1].filter(weekdays.contains)
        var result: [Int: PlannedTrainingDay] = [:]
        for (index, weekday) in ordered.enumerated() {
            let (theme, slots) = templates[index % templates.count]
            var exercises = slots.compactMap { $0 }.sorted { recent[$0.exercise, default: 0] > recent[$1.exercise, default: 0] }
            if theme != .abs && !core.isEmpty { exercises.append(core[index % core.count]) }
            if !exercises.isEmpty { result[weekday] = PlannedTrainingDay(theme: theme, exercises: exercises) }
        }
        return result
    }
}
