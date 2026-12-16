import Foundation

/// The phone reuses the existing request. The Watch receives the ordinary
/// plan exclusions only. Never put workout details or nicknames on the lock screen.
struct CompanionReminder {
    private(set) var replacements: [String: String] = [:]
    private(set) var fulfilledToday = false

    init() {}

    init(memory: CompanionMemory, records: [PhoneTrainingSession], character: CompanionCharacter,
         now: Date = .now, calendar: Calendar = TrainingPlanCalendar.local) {
        guard memory.isActive, !memory.appointments.history.isEmpty else { return }
        let today = TrainingPlanCalendar.key(now, in: calendar)
        fulfilledToday = memory.appointments.days.contains(today) && records.contains {
            $0.startTime <= now && calendar.isDate($0.startTime, inSameDayAs: now)
                && $0.totalReps > 0 && memory.includes($0.startTime)
        }
        guard let key = memory.appointments.pending(today: today, fulfilled: fulfilledToday ? [today] : []),
              let day = TrainingPlanCalendar.date(for: key, in: calendar) else { return }
        let text = character == .xinglan ? String(localized: "星澜：今天是我们约好一起训练的日子。")
            : String(localized: "绯羽：搭档，今天我们有约！")
        replacements[TrainingReminderPlan.dayKey(day, calendar: calendar)] = text
    }
}
