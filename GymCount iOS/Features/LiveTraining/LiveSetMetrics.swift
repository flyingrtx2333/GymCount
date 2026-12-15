#if GYMCOUNT_SYNC
import SwiftUI

struct LiveSetMetrics: View {
    let workout: LiveWorkoutState
    let connected: Bool
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 94
    @ScaledMetric(relativeTo: .title2) private var totalSize: CGFloat = 38

    private var dataMotion: Animation? { RecordMotion.press(reduced: reduceMotion) }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "第 \(workout.group) 组"))
                    .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                    .contentTransition(.opacity)
                    .animation(dataMotion, value: workout.group)
                let reps = workout.repetitions
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(reps, format: .number.grouping(.never))
                        .font(.system(size: min(countSize, 140), weight: .semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.4)
                        .contentTransition(.numericText(value: Double(reps)))
                        .animation(dataMotion, value: reps)
                        .accessibilityLabel(Text(String(localized: "\(reps) 次")))
                        .accessibilityIdentifier("live-training-count")
                    Text(String(localized: "次")).font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                        .accessibilityHidden(true)
                }
                .padding(.bottom, typeSize > .large ? 0 : -18)
            }
            .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
            if connected && (workout.phase == .resting || workout.phase == .idle) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "组间休息")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    timer(since: workout.activityAt)
                }
            } else if workout.group > 1 {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "累计次数")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    Text(workout.total, format: .number.grouping(.never))
                        .font(.system(size: min(totalSize, 68), weight: .semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .foregroundStyle(Studio.accent)
                        .contentTransition(.numericText(value: Double(workout.total)))
                        .animation(dataMotion, value: workout.total)
                        .accessibilityIdentifier("live-training-total")
                }
            }
        }
        .frame(minHeight: compact ? 106 : nil)
    }

    private func timer(since date: Date) -> some View {
        TimelineView(.periodic(from: date, by: 1)) { context in
            let elapsed = Duration.seconds(max(0, context.date.timeIntervalSince(date))).formatted(.time(pattern: .minuteSecond))
            HStack(spacing: 4) {
                if !compact {
                    Image(systemName: "timer").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .accessibilityHidden(true)
                }
                Text(elapsed).font(compact ? Studio.Fonts.metric : .system(size: min(totalSize, 68), weight: .semibold))
                    .monospacedDigit().foregroundStyle(Studio.accent)
                    .lineLimit(1).minimumScaleFactor(0.55)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "组间休息"))
            .accessibilityValue(elapsed)
        }
        .accessibilityIdentifier("live-training-timer")
    }
}
#endif
