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
}

struct HistoryPresentation {
    let filter: RecordFilter
    let records: [PhoneTrainingSession]
    let days: [HistoryDay]
    let hasHistory: Bool
    let currentStreak: Int
    let week: RecordWeek
    let filteredReps: Int

    static func build(_ history: [PhoneTrainingSession], request: HistoryRequest) -> Self? {
        let calendar = Calendar.current, filter = request.filter
        let filtered = history.filter(filter.predicate(calendar: calendar))
        let groups = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.startTime) }
        let days = groups.map { HistoryDay(id: $0.key, records: $0.value) }.sorted { $0.id > $1.id }
        guard !Task.isCancelled else { return nil }
        let dates = history.compactMap { $0.totalReps > 0 ? $0.startTime : nil }
        let week = RecordWeek(history: history, now: Date(), calendar: calendar)
        return HistoryPresentation(filter: filter, records: filtered, days: days, hasHistory: !dates.isEmpty,
                                   currentStreak: TrainingStreak(dates: dates, calendar: calendar).current, week: week,
                                   filteredReps: filtered.reduce(0) { $0 + filter.reps($1) })
    }
}
