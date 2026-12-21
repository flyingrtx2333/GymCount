import SwiftUI

struct HistoryRequest: Equatable {
    let revision: Int
    let filter: RecordFilter
    let refresh: Int
    let locale: Locale
}
struct HistoryDay: Identifiable {
    let id: Date
    let records: [PhoneTrainingSession]
    let reps: Int
}

struct HistoryPresentation {
    let filter: RecordFilter
    let records: [PhoneTrainingSession]
    let days: [HistoryDay]
    let hasHistory: Bool
    let currentStreak: Int
    let week: RecordWeek
    let filteredReps: Int
    let bests: [UUID: [ExerciseType: RecordBest]]

    var todayBest: (ExerciseType, RecordBest)? {
        guard let date = week.days.last?.id, let day = days.first(where: { $0.id == date }) else { return nil }
        for item in day.records {
            guard let awards = bests[item.id] else { continue }
            for exercise in item.exercises {
                if let award = awards[exercise] { return (exercise, award) }
            }
        }
        return nil
    }

    static func build(_ history: [PhoneTrainingSession], request: HistoryRequest) -> Self? {
        let calendar = Calendar.current, filter = request.filter
        let now = Date()
        let filtered = history.filter(filter.predicate(now: now, calendar: calendar))
        let groups = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.startTime) }
        let days = groups.map { date, records in
            HistoryDay(id: date, records: records, reps: records.reduce(0) { $0 + filter.reps($1) })
        }.sorted { $0.id > $1.id }
        guard !Task.isCancelled else { return nil }
        let dates = history.compactMap { $0.totalReps > 0 ? $0.startTime : nil }
        let week = RecordWeek(history: history, now: now, calendar: calendar)
        return HistoryPresentation(filter: filter, records: filtered, days: days, hasHistory: !dates.isEmpty,
                                   currentStreak: TrainingStreak(dates: dates, calendar: calendar).current, week: week,
                                   filteredReps: days.reduce(0) { $0 + $1.reps },
                                   bests: RecordBest.milestones(in: history, now: now))
    }
}
