#if GYMCOUNT_SYNC
import SwiftUI

struct TrainingWelcome: View {
    let active: Bool
    let exercise: ExerciseType
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var reminder: PhoneTrainingReminder
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var today = TrainingPlanActivity.Day()

    var body: some View {
        TrainingPlanGreeting(moment: .freeTraining, active: active, exercise: exercise) {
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

    private func refresh() {
        let calendar = TrainingPlanCalendar.local
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let records = store.history.filter { $0.startTime >= today && $0.startTime <= now }
        self.today = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
    }
}
#endif
