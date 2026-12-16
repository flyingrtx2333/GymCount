import Foundation

/// Civil days match the weekly plan. A past promise stays eligible for a
/// delayed Watch receipt, even after a newer date has been agreed.
struct CompanionAppointmentStore: Codable, Equatable {
    struct Promise: Codable, Equatable {
        let day: Int
        let made: Date
        var cancelled: Date?
    }

    private(set) var history: [Promise] = []
    var days: Set<Int> { Set(history.lazy.filter { $0.cancelled == nil }.map(\.day)) }

    var valid: Bool {
        let calendar = TrainingPlanCalendar.local
        var seen = Set<Int>()
        return history.allSatisfy { item in
            guard (10000101...99991231).contains(item.day),
                  let day = TrainingPlanCalendar.date(for: item.day, in: calendar),
                  TrainingPlanCalendar.key(day, in: calendar) == item.day,
                  item.made > .distantPast, item.made < .distantFuture else { return false }
            return item.cancelled != nil || seen.insert(item.day).inserted
        }
    }

    func pending(today: Int, fulfilled: Set<Int>) -> Int? {
        guard let last = history.last, last.cancelled == nil, last.day >= today,
              !fulfilled.contains(last.day) else { return nil }
        return last.day
    }

    mutating func arrange(_ date: Date?, now: Date, calendar: Calendar, fulfilled: Set<Int>) -> Bool {
        let today = TrainingPlanCalendar.key(now, in: calendar)
        let current = pending(today: today, fulfilled: fulfilled)
        let next = date.map { TrainingPlanCalendar.key($0, in: calendar) }
        guard next != current, next.map({ $0 > today && $0 <= 99991231 }) ?? true else { return false }
        if current != nil { history[history.count - 1].cancelled = now }
        if let next { history.append(Promise(day: next, made: now)) }
        return true
    }

    static func nextPlan(_ plan: TrainingPlanSchedule, from now: Date, calendar: Calendar) -> Date? {
        guard let start = plan.startsOn, let first = TrainingPlanCalendar.date(for: start, in: calendar),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        let base = max(first, tomorrow)
        for offset in 0..<366 {
            if let day = calendar.date(byAdding: .day, value: offset, to: base),
               plan.day(on: day, in: calendar)?.isRest == false { return day }
        }
        return nil
    }
}
