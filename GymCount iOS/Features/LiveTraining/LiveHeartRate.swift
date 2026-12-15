#if GYMCOUNT_SYNC
import Charts
import SwiftUI

struct LiveHeartRate: View {
    let samples: [WorkoutReport.HeartRatePoint]
    let connected: Bool
    let height: CGFloat
    var compact = false
    @State private var waitingSince = Date()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { timeline in
            let visible = samples.filter { (-5...120).contains(timeline.date.timeIntervalSince($0.date)) }
            let latest = visible.last
            let age = latest.map { max(0, timeline.date.timeIntervalSince($0.date)) }
            let fresh = connected && (age ?? .infinity) <= 30
            let color = fresh ? Studio.heartRate : Studio.muted
            let bpm = latest?.bpm.formatted(.number.precision(.fractionLength(0)))
            VStack(alignment: .leading, spacing: 6) {
                if compact {
                    HStack(spacing: 6) {
                        Image(systemName: "heart.fill").font(Studio.Fonts.body).foregroundStyle(color)
                        RecordNumberText(value: (bpm ?? "—") + " BPM", unitFont: Studio.Fonts.control)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityIdentifier("live-heart-rate-value")
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(String(localized: "心率"))
                    if let age, !fresh {
                        Text(String(localized: "上次心率 · \(Int(age)) 秒前"))
                            .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                } else {
                    LabeledContent {
                        Text((bpm ?? "—") + " BPM").font(Studio.Fonts.metric.monospacedDigit())
                            .accessibilityIdentifier("live-heart-rate-value")
                    } label: {
                        Label {
                            if let age, !fresh {
                                Text(String(localized: "上次心率 · \(Int(age)) 秒前"))
                                    .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                            } else {
                                Text(String(localized: "心率")).font(Studio.Fonts.body)
                            }
                        } icon: {
                            Image(systemName: "heart.fill").foregroundStyle(color)
                        }
                    }
                }
                if !connected || (latest == nil && timeline.date.timeIntervalSince(waitingSince) >= 30) {
                    Text(connected ? String(localized: "暂无心率，请检查手表佩戴和心率读取权限。") : String(localized: "等待手表连接"))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let first = visible.first, let latest {
                    let upper = max(timeline.date, latest.date)
                    let lower = max(upper.addingTimeInterval(-120), min(first.date, upper.addingTimeInterval(-30)))
                    let values = visible.map(\.bpm)
                    let minBPM = max(0, (values.min() ?? latest.bpm) - 5)
                    let maxBPM = (values.max() ?? latest.bpm) + 5
                    Chart(segmented(visible), id: \.point.date) { sample in
                        if compact {
                            AreaMark(x: .value("Time", sample.point.date),
                                     yStart: .value("Minimum", minBPM),
                                     yEnd: .value("BPM", sample.point.bpm),
                                     series: .value("Segment", sample.segment))
                                .foregroundStyle(LinearGradient(colors: [color.opacity(0.24), color.opacity(0)],
                                                                startPoint: .top, endPoint: .bottom))
                        }
                        LineMark(
                            x: .value("Time", sample.point.date),
                            y: .value("BPM", sample.point.bpm),
                            series: .value("Segment", sample.segment)
                        )
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(color)
                        PointMark(x: .value("Time", sample.point.date), y: .value("BPM", sample.point.bpm))
                            .symbolSize(sample.point.date == latest.date ? 24 : (compact ? 4 : 8))
                            .foregroundStyle(color)
                    }
                    .chartXScale(domain: lower...upper)
                    .chartYScale(domain: minBPM...maxBPM)
                    .chartXAxis(.hidden)
                    .chartYAxis {
                        if !compact { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                    }
                    .frame(height: height)
                    .accessibilityLabel(String(localized: "心率"))
                    .accessibilityIdentifier("live-heart-rate-chart")
                }
            }
        }
    }

    private func segmented(_ points: [WorkoutReport.HeartRatePoint]) -> [(point: WorkoutReport.HeartRatePoint, segment: Int)] {
        var segment = 0
        return points.enumerated().map { index, point in
            if index > 0, point.date.timeIntervalSince(points[index - 1].date) > 30 { segment += 1 }
            return (point, segment)
        }
    }
}

#endif
