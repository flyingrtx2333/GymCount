#if GYMCOUNT_SYNC
import SwiftUI

struct TrainingWelcome: View {
    let active: Bool
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var reminder: PhoneTrainingReminder
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var daysSinceTraining: Int?
    @State private var dayIndex = 0
    @State private var today = TrainingPlanActivity.Day()

    var body: some View {
        TrainingPlanGreeting(moment: .freeTraining(message), active: active) {
            VStack(alignment: .leading, spacing: 6) {
                Text("自由训练")
                    .font(Studio.Fonts.title.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("live-training-welcome")
                duration
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: store.historyRevision, initial: true) { refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refresh() }
    }

    private var duration: some View {
        let minutes = today.duration.map { ($0 / 60).rounded(.down).formatted(.number.grouping(.never)) }
            ?? (today.hasRecords ? "—" : "0")
        let goal = Double(reminder.goalMinutes * 60)
        let seconds = today.duration ?? 0
        var value = AttributedString(localized: "\(minutes)/\(reminder.goalMinutes) 分钟")
        value.font = Studio.Fonts.section
        if let slash = value.characters.firstIndex(of: "/") {
            value[value.startIndex..<slash].font = .largeTitle.bold()
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(value).monospacedDigit()
            StudioProgressBar(value: seconds, total: goal, tint: seconds >= goal ? Studio.success : Studio.accent)
                .background(Studio.ink.opacity(0.12), in: Capsule())
                .animation(RecordMotion.press(reduced: reduced), value: seconds)
            Text("动作时长").font(Studio.Fonts.caption).foregroundStyle(Studio.ink.opacity(0.8))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("动作时长"))
        .accessibilityValue(Text(value))
        .accessibilityIdentifier("free-training-duration")
    }

    private var message: String {
        let options: [String]
        switch daysSinceTraining {
        case nil:
            options = [String(localized: "欢迎来训练，从第一组开始吧。"), String(localized: "第一次来？先挑个喜欢的动作。"), String(localized: "准备好了，就从一组开始。")]
        case 0:
            options = [String(localized: "今天已经练过了，给自己一点掌声。"), String(localized: "今天的训练，已经记下啦。"), String(localized: "今天练过了，歇一歇也很好。")]
        case 1:
            options = [String(localized: "昨天练得不错，今天也按自己的节奏来。"), String(localized: "昨天的努力还在，今天慢慢来。"), String(localized: "昨天见过，今天又见面了。")]
        case let days?:
            options = [String(localized: "上次训练是 \(days) 天前，今天轻松来一组？"), String(localized: "先做个熟悉的动作，找找感觉。"), String(localized: "欢迎回来，按今天的状态来。")]
        }
        return options[dayIndex % options.count]
    }

    private func refresh() {
        let calendar = TrainingPlanCalendar.local
        let now = Date()
        let today = calendar.startOfDay(for: now)
        dayIndex = calendar.ordinality(of: .day, in: .era, for: today) ?? 0
        let records = store.history.filter { $0.startTime >= today && $0.startTime <= now }
        self.today = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
        daysSinceTraining = store.trainingDates.lazy.filter { $0 <= now }.max().flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day
        }
    }
}
#endif
