import SwiftUI

func recordChartRangeTitle(_ range: DateInterval, granularity: RecordChartGranularity) -> String {
    if granularity == .day { return recordDate(range.start) }
    if granularity == .month { return range.start.formatted(.dateTime.year().month()) }
    let end = range.end.addingTimeInterval(-1)
    let calendar = Calendar.current
    let showYear = calendar.component(.year, from: range.start) != calendar.component(.year, from: end)
        || calendar.component(.year, from: range.start) != calendar.component(.year, from: Date())
    let format: Date.FormatStyle = showYear ? .dateTime.year().month().day() : .dateTime.month().day()
    return range.start.formatted(format) + " – " + end.formatted(format)
}

func recordChartAxisFormat(_ granularity: RecordChartGranularity, first: Date?, last: Date?) -> Date.FormatStyle {
    guard granularity == .month else { return recordChartDateFormat(first: first, last: last) }
    let year = first.map { Calendar.current.component(.year, from: $0) }
    let showYear = year != last.map { Calendar.current.component(.year, from: $0) } || year != Calendar.current.component(.year, from: Date())
    return showYear ? .dateTime.year(.twoDigits).month(.twoDigits) : .dateTime.month(.twoDigits)
}

// One metric model for the trends screen; workout storage remains unchanged.
enum RecordTrendMetric: String, CaseIterable {
    case active, reps, records, weight

    var title: String {
        switch self {
        case .records: String(localized: "记录数")
        case .reps: String(localized: "次数")
        case .weight: String(localized: "最高重量")
        case .active: RecordTimeMetric.active.title
        }
    }
    var timeMetric: RecordTimeMetric? {
        switch self {
        case .active: .active
        default: nil
        }
    }
    func formatted(_ value: Double?) -> String {
        guard let value else { return "—" }
        if timeMetric != nil {
            return Duration.seconds(value).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
        }
        if self == .records { return value == 1 ? String(localized: "1 条") : String(localized: "\(Int(value)) 条") }
        if self == .reps, value == 1 { return String(localized: "1 次") }
        return self == .reps ? String(localized: "\(Int(value)) 次") : String(localized: "\(value.formatted()) 公斤")
    }
    func compactFormatted(_ value: Double?) -> String {
        guard self == .active, let value else { return formatted(value) }
        let seconds = Int(value.rounded())
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 3600 ? [.hours, .minutes, .seconds]
            : seconds >= 60 ? [.minutes, .seconds] : [.seconds]
        return Duration.seconds(seconds).formatted(.units(allowed: units, width: .narrow,
                                                         zeroValueUnits: .show(length: 1)))
    }

    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

struct RecordTrendPoint: Identifiable, Equatable {
    let id: Date
    let range: DateInterval
    let value: Double?
    let measuredRecords: Int
    let recordCount: Int

    struct Segment: Equatable, Identifiable {
        let exercise: ExerciseType?
        let value: Double
        var id: ExerciseType? { exercise }
    }
    var segments: [Segment] = []

    static func summarize(_ records: [PhoneTrainingSession], metric: RecordTrendMetric,
                          granularity: RecordChartGranularity, filter: RecordFilter, calendar: Calendar) -> [Self] {
        let grouping = granularity.resolved(for: records.map(\.startTime), calendar: calendar)
        let buckets = Dictionary(grouping: records) {
            grouping.interval(containing: $0.startTime, calendar: calendar)
        }
        return buckets.map { range, rows in
            let value: Double?
            let measured: Int
            var segments: [Segment] = []
            switch metric {
            case .weight:
                let weights = rows.compactMap { $0.hasKnownWeight ? filter.weight($0) : nil }
                value = weights.max()
                measured = weights.count
            case .records:
                value = Double(rows.count)
                measured = rows.count
                let groups = Dictionary(grouping: rows) { row -> ExerciseType? in
                    let matched = row.exercises.filter(filter.matchesExercise)
                    return matched.count == 1 ? matched.first : nil
                }
                segments = (ExerciseType.allCases.map(Optional.some) + [nil]).compactMap { exercise in
                    groups[exercise].map { Segment(exercise: exercise, value: Double($0.count)) }
                }
            case .active, .reps:
                var totals: [ExerciseType: Double] = [:]
                var unattributed = 0.0
                var sum = 0.0
                var count = 0
                for row in rows {
                    let amount = metric == .reps ? Double(filter.reps(row)) : filter.activeDuration(row)
                    guard let amount else { continue }
                    count += 1
                    sum += amount
                    guard amount > 0 else { continue }
                    let exercises = row.exercises
                    if exercises.count == 1, let exercise = exercises.first {
                        totals[exercise, default: 0] += amount
                        continue
                    }
                    // Manual multi-exercise sessions only have a whole-session duration.
                    if metric == .active && row.sourceWorkoutReport == nil {
                        unattributed += amount
                        continue
                    }
                    let parts = exercises.filter(filter.matchesExercise).compactMap { exercise -> Segment? in
                        let part = metric == .reps ? Double(row.repetitions(for: exercise)) : row.measuredActiveDuration(for: exercise)
                        guard let part, part > 0 else { return nil }
                        return Segment(exercise: exercise, value: part)
                    }
                    let known = parts.reduce(0) { $0 + $1.value }
                    guard known <= amount + 0.000001 else {
                        unattributed += amount
                        continue
                    }
                    for part in parts {
                        if let exercise = part.exercise { totals[exercise, default: 0] += part.value }
                    }
                    unattributed += max(0, amount - known)
                }
                measured = count
                value = count > 0 ? sum : nil
                segments = ExerciseType.allCases.compactMap { exercise in
                    totals[exercise].map { Segment(exercise: exercise, value: $0) }
                }
                if unattributed > 0 { segments.append(Segment(exercise: nil, value: unattributed)) }
            }
            return Self(id: range.start, range: range, value: value, measuredRecords: measured, recordCount: rows.count, segments: segments)
        }.sorted { $0.id < $1.id }
    }
}

// Prepared with the filtered snapshot. Panning changes the viewport, not the
// samples, aggregate, or spoken descriptions of the marks.
struct RecordTrendSeries {
    let points: [RecordTrendPoint]
    let plotted: [RecordTrendPoint]
    let domain: ClosedRange<Date>
    let maximum: Double
    let total: Double?
    let labels: [Date: String]
    let values: [Date: String]
    private let pointsByDate: [Date: RecordTrendPoint]

    init(points: [RecordTrendPoint], metric: RecordTrendMetric, grouping: RecordChartGranularity,
         filter: RecordFilter, now: Date, calendar: Calendar) {
        self.points = points
        pointsByDate = Dictionary(uniqueKeysWithValues: points.map { ($0.id, $0) })
        let today = RecordChartGranularity.day.interval(containing: now, calendar: calendar)
        // The points are already filtered. A preset determines which records
        // qualify, but should not add scrollable time before the first record.
        let dates = filter.intersection(with: DateInterval(start: .distantPast, end: today.end),
                                        now: now, calendar: calendar) ?? today
        let upper = grouping.interval(containing: dates.end.addingTimeInterval(-1), calendar: calendar).end
        let lower = points.first?.range.start
            ?? grouping.interval(containing: dates.end.addingTimeInterval(-1), calendar: calendar).start
        domain = lower...upper
        plotted = points.filter { $0.value != nil }
        let numbers = plotted.compactMap(\.value)
        maximum = numbers.max() ?? 0
        total = numbers.isEmpty ? nil : metric == .weight ? maximum : numbers.reduce(0, +)
        labels = Dictionary(uniqueKeysWithValues: plotted.map { ($0.id, recordChartRangeTitle($0.range, granularity: grouping)) })
        values = Dictionary(uniqueKeysWithValues: plotted.map { ($0.id, metric.formatted($0.value)) })
    }

    func point(in range: DateInterval, metric: RecordTrendMetric) -> RecordTrendPoint {
        pointsByDate[range.start] ?? RecordTrendPoint(id: range.start, range: range,
            value: metric == .weight ? nil : 0, measuredRecords: 0, recordCount: 0)
    }

    // Keep neighboring marks so a weight line can cross a window with no
    // workouts. Axes, totals, selection, and drill-down use the full series.
    func visiblePoints(in range: ClosedRange<Date>) -> ArraySlice<RecordTrendPoint> {
        func insertionIndex(_ date: Date) -> Int {
            var low = plotted.startIndex, high = plotted.endIndex
            while low < high {
                let middle = low + (high - low) / 2
                if plotted[middle].range.start < date { low = middle + 1 } else { high = middle }
            }
            return low
        }
        let lower = max(plotted.startIndex, insertionIndex(range.lowerBound) - 2)
        let upper = min(plotted.endIndex, insertionIndex(range.upperBound) + 2)
        return plotted[lower..<upper]
    }
}

// Built on the same background request as the main chart. A multi-exercise
// record counts once, and a whole-session duration stays unassigned when its split is unknown.
struct TrendBreakdowns {
    struct Load: Identifiable {
        let weight: Double
        let value: Double
        var id: Double { weight }
        var label: String { weight.formatted(.number.grouping(.never).precision(.significantDigits(1...16))) }
    }
    let exercises: [RecordTrendPoint.Segment]
    let weights: [Load]
    let days: [Int: Double]
    let maximumDay: Double

    init(insights: RecordTrainingInsights, daily: [RecordTrendPoint], metric: RecordTrendMetric,
         filter: RecordFilter, calendar: Calendar) {
        var dayValues: [Int: Double] = [:]
        var totals: [ExerciseType?: Double] = [:]
        for point in daily {
            if let value = point.value, let offset = calendar.dateComponents([.day], from: insights.calendarOrigin, to: point.id).day {
                dayValues[offset] = value
            }
            for segment in point.segments { totals[segment.exercise, default: 0] += segment.value }
        }
        days = dayValues
        maximumDay = dayValues.values.max() ?? 0
        var loads: [Double: Double] = [:]
        for record in insights.filteredRecords where record.hasKnownWeight {
            let load = filter.weight(record)
            guard load.isFinite, load >= 0 else { continue }
            switch metric {
            case .active:
                if let duration = filter.activeDuration(record) { loads[load, default: 0] += duration }
            case .reps: loads[load, default: 0] += Double(filter.reps(record))
            case .records, .weight: loads[load, default: 0] += 1
            }
            if metric == .weight, record.canAttributeTotalsToExercises, record.sourceReportWithSets?.hasKnownWeights != false {
                for exercise in record.exercises where filter.matchesExercise(exercise) {
                    let value = record.maximumWeight(for: exercise)
                    totals[exercise] = max(totals[exercise] ?? 0, value)
                }
            }
        }
        if metric == .reps {
            for entry in insights.exerciseBreakdown where totals[entry.exercise] == nil && entry.reps == 0 {
                totals[entry.exercise] = 0
            }
        }
        exercises = (ExerciseType.allCases.map(Optional.some) + [nil]).compactMap { exercise in
            totals[exercise].map { RecordTrendPoint.Segment(exercise: exercise, value: $0) }
        }.sorted { $0.value > $1.value }
        weights = loads.map { Load(weight: $0.key, value: $0.value) }
            .sorted { $0.value == $1.value ? $0.weight < $1.weight : $0.value > $1.value }
    }
}
