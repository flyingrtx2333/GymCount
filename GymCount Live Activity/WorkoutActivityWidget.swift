import ActivityKit
import SwiftUI
import WidgetKit

@main
struct WorkoutActivityWidget: Widget {
    private let gold = Color(red: 0.89, green: 0.79, blue: 0.55)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            HStack(spacing: 14) {
                indicator(context).font(.title2)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: context.state.exercise)
                        .font(.headline).lineLimit(2)
                    details(context)
                }
                Spacer(minLength: 4)
                count(context)
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.09, green: 0.09, blue: 0.08))
            .activitySystemActionForegroundColor(gold)
            .widgetURL(WorkoutActivityAttributes.trainingURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        indicator(context)
                        Text(verbatim: context.state.exercise)
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .dynamicIsland(verticalPlacement: .belowIfTooWide)
                }
                DynamicIslandExpandedRegion(.trailing) { count(context) }
                DynamicIslandExpandedRegion(.bottom) {
                    details(context)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                indicator(context)
            } compactTrailing: {
                compactCount(context)
            } minimal: {
                if context.isStale || (context.state.workoutID != nil && context.state.symbol != "dumbbell.fill") {
                    indicator(context)
                } else {
                    compactCount(context)
                }
            }
            .keylineTint(gold)
            .widgetURL(WorkoutActivityAttributes.trainingURL)
        }
    }

    private typealias Context = ActivityViewContext<WorkoutActivityAttributes>

    private func indicator(_ context: Context) -> some View {
        Image(systemName: context.isStale ? "clock" : context.state.symbol)
            .foregroundStyle(gold)
            .accessibilityLabel(context.isStale ? Text("等待手表更新") : Text(verbatim: context.state.status))
    }

    @ViewBuilder private func compactCount(_ context: Context) -> some View {
        if context.state.workoutID == nil {
            Image(systemName: "ellipsis").foregroundStyle(gold).accessibilityLabel(Text("等待手表更新"))
        } else {
            Text(context.state.repetitions, format: .number.grouping(.never))
                .font(.headline.monospacedDigit()).foregroundStyle(gold)
                .lineLimit(1).minimumScaleFactor(0.65)
                .contentTransition(.numericText(value: Double(context.state.repetitions)))
                .accessibilityLabel(repetitionLabel(context))
        }
    }

    @ViewBuilder
    private func count(_ context: Context) -> some View {
        if context.state.workoutID != nil {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(context.state.repetitions, format: .number.grouping(.never))
                    .font(.title.weight(.semibold)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(context.state.repetitions)))
                Text(context.state.repetitions == 1 ? LocalizedStringKey("workout.activity.repUnit.one") : "次").font(.caption)
            }
            .foregroundStyle(gold)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(repetitionLabel(context))
        }
    }

    private func repetitionLabel(_ context: Context) -> Text {
        let count = context.state.repetitions
        return count == 1 ? Text("第 \(count) 次") : Text("\(count) 次")
    }

    private func details(_ context: Context) -> some View {
        HStack(spacing: 8) {
            if context.state.workoutID != nil { Text("第 \(context.state.group) 组").monospacedDigit() }
            if context.isStale {
                Text("等待手表更新")
            } else {
                Text(verbatim: context.state.status)
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }
}
