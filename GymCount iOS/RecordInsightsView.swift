import SwiftUI
import Charts

extension ExerciseType {
    var trendColor: Color {
        switch self {
        case .benchPress: Studio.adaptive(0x806124, 0xD5BE86)
        case .squat: Studio.adaptive(0x1D7A72, 0x66C9BA)
        case .deadlift: Studio.adaptive(0x426BAE, 0x7AA8E5)
        case .overheadPress: Studio.adaptive(0xB35A36, 0xECA47F)
        case .barbellRow: Studio.adaptive(0x8058A5, 0xBB9ADA)
        case .bicepCurl: Studio.adaptive(0xB04972, 0xE994BA)
        case .dumbbellShoulderPress: Studio.adaptive(0x946021, 0xE9B66C)
        case .lateralRaise: Studio.adaptive(0x317E88, 0x7ED1DA)
        case .hammerCurl: Studio.adaptive(0x645291, 0xB8A1F0)
        }
    }
}

// One restrained overview, followed by distributions and the existing time series.
// All sections consume the same filtered snapshot.
struct RecordTrainingOverview: View {
    let insights: RecordTrainingInsights
    let metric: RecordTrendMetric

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { figures }
            VStack(alignment: .leading, spacing: 4) { figures }
        }
        .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
        .accessibilityElement(children: .contain).accessibilityIdentifier("training-overview")
    }

    @ViewBuilder private var figures: some View {
        Text("训练 \(insights.trainingDays) 天").accessibilityValue(String(localized: "\(insights.trainingDays) 天"))
            .accessibilityIdentifier("insights-days")
        Text("\(insights.sessionCount) 条记录").accessibilityValue(String(localized: "\(insights.sessionCount) 条"))
            .accessibilityIdentifier("insights-records")
        if metric != .reps {
            Text("\(insights.totalReps) 次").accessibilityValue(String(localized: "\(insights.totalReps) 次"))
                .accessibilityIdentifier("insights-reps")
        }
        if metric != .active, let seconds = insights.knownDuration {
            Label(RecordTrendMetric.clock(seconds), systemImage: "clock")
                .accessibilityLabel(String(localized: "训练时长"))
                .accessibilityValue(RecordTrendMetric.clock(seconds)).accessibilityIdentifier("insights-duration")
        }
    }
}

struct RecordExerciseDistribution: View {
    let insights: RecordTrainingInsights
    let selectExercise: (ExerciseType) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showReps = false
    private var sectors: [RecordTrainingInsights.ExerciseBreakdown] {
        insights.exerciseBreakdown.filter { count($0) > 0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())) {
                Text(String(localized: "动作占比")).font(Studio.Fonts.section)
                if !typeSize.isAccessibilitySize { Spacer() }
                Menu {
                    Button(String(localized: "按记录数")) { showReps = false }
                    Button(String(localized: "按动作次数")) { showReps = true }
                } label: {
                    HStack(spacing: 5) { Text(showReps ? String(localized: "按动作次数") : String(localized: "按记录数")); Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)) }
                        .font(Studio.Fonts.control).frame(minHeight: Studio.controlHeight)
                }.accessibilityIdentifier("insights-exercise-metric")
            }
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 16))) {
                donut
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(insights.exerciseBreakdown) { row in
                        Button { selectExercise(row.exercise) } label: {
                            HStack(spacing: 8) {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) {
                                        RecordExerciseLabel(exercise: row.exercise, size: 24, color: row.exercise.trendColor)
                                            .font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                                        Spacer(minLength: 8)
                                        frequency(row)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        RecordExerciseLabel(exercise: row.exercise, size: 24, color: row.exercise.trendColor)
                                            .font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                                        frequency(row)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(RecordPressStyle())
                            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                            .accessibilityLabel(row.exercise.recordName)
                            .accessibilityValue(String(localized: "\(row.recordCount) 条 · \(row.reps) 次"))
                            .accessibilityHint(String(localized: "筛选此动作"))
                            .accessibilityIdentifier("insights-exercise-\(row.exercise.rawValue)")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("exercise-distribution")
    }

    private var donut: some View {
        ZStack {
            Circle().stroke(Studio.line, lineWidth: 9).padding(4.5)
            if !sectors.isEmpty {
                Chart(sectors) { row in
                    SectorMark(angle: .value(showReps ? String(localized: "次数") : String(localized: "记录数"), count(row)),
                               innerRadius: .ratio(0.83), outerRadius: .ratio(1),
                               angularInset: sectors.count > 1 ? 2 : 0)
                        .foregroundStyle(row.exercise.trendColor)
                        .cornerRadius(1.5)
                }.chartLegend(.hidden)
                    // Replacing sectors must not interpolate removed slices
                    // through an invalid zero-total pie inside Swift Charts.
                    .id(sectors.map { "\($0.exercise.rawValue):\(count($0))" }.joined(separator: ","))
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
            }
        }.frame(width: 84, height: 84)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func count(_ row: RecordTrainingInsights.ExerciseBreakdown) -> Int {
        showReps ? row.reps : row.recordCount
    }

    private func frequency(_ row: RecordTrainingInsights.ExerciseBreakdown) -> some View {
        Text(showReps ? String(localized: "\(row.reps) 次") : String(localized: "\(row.recordCount) 条"))
            .font(Studio.Fonts.caption.monospacedDigit()).foregroundStyle(Studio.muted)
    }
}

struct RecordWeightDistribution: View {
    let insights: RecordTrainingInsights
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedWeight: Double?
    @State private var selectedLabel: String?
    private struct Point: Identifiable {
        let weight: Double
        let count: Int
        var id: Double { weight }
        var category: String { String(weight) }
        var label: String { weight.formatted(.number.grouping(.never).precision(.significantDigits(1...16))) }
    }
    private var bySets: Bool { !insights.weightBreakdown.isEmpty }
    private var points: [Point] {
        let input = bySets
            ? insights.weightBreakdown.map { Point(weight: $0.weight, count: $0.sets) }
            : insights.maximumWeightBreakdown.filter { $0.weight > 0 }.map { Point(weight: $0.weight, count: $0.recordCount) }
        // Show the most frequent eight loads, ordered by load on the chart.
        return Array(input.prefix(8)).sorted { $0.weight < $1.weight }
    }
    private var selected: Point? { points.first { $0.weight == selectedWeight } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if points.count == 1, let point = points.first {
                let load = String(localized: "\(point.weight.formatted()) 公斤")
                let frequency = bySets ? String(localized: "\(point.count) 组") : String(localized: "\(point.count) 条")
                Button {
                    selectedWeight = selectedWeight == point.weight ? nil : point.weight
                } label: {
                    LabeledContent {
                        HStack(spacing: 6) {
                            if selectedWeight == point.weight {
                                Text(frequency).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            }
                            Text(load).font(Studio.Fonts.body.weight(.medium)).monospacedDigit()
                        }
                    } label: { heading }
                    .foregroundStyle(Studio.ink)
                    .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                }
                .buttonStyle(RecordPressStyle())
                .accessibilityValue(frequency)
                .accessibilityAddTraits(selectedWeight == point.weight ? .isSelected : [])
                .accessibilityIdentifier("insights-weight-\(point.label)")
            } else {
                weightHeader
            }
            if points.isEmpty {
                RecordInlineState(title: String(localized: "暂无重量记录"), systemImage: "scalemass")
            } else if points.count > 1 {
                Chart(points) { point in
                    BarMark(x: .value(String(localized: "重量"), point.category), y: .value(bySets ? String(localized: "组数") : String(localized: "记录数"), point.count))
                        .cornerRadius(3).foregroundStyle(Studio.accent.opacity(selected == nil || selected?.id == point.id ? 0.9 : 0.3))
                        .accessibilityLabel(String(localized: "\(point.weight.formatted()) 公斤"))
                        .accessibilityValue(bySets ? String(localized: "\(point.count) 组") : String(localized: "\(point.count) 条"))
                }.chartXSelection(value: $selectedLabel)
                    .chartGesture { proxy in
                        SpatialTapGesture().onEnded { event in proxy.selectXValue(at: event.location.x) }
                    }
                    .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: Studio.hairline)).foregroundStyle(Studio.line.opacity(0.65))
                        AxisValueLabel { if let value = value.as(Int.self) { Text(value.formatted()) } }
                    }
                }.chartXAxis {
                    AxisMarks { value in
                        AxisValueLabel {
                            if let category = value.as(String.self), let point = points.first(where: { $0.category == category }) {
                                Text(point.weight, format: .number.precision(.fractionLength(0...2))).foregroundStyle(Studio.muted)
                            }
                        }
                    }
                }
                    .frame(height: 112).font(Studio.Fonts.axis).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityIdentifier("insights-weight-chart")
                if let selected {
                    HStack {
                        Text(String(localized: "\(selected.weight.formatted()) 公斤"))
                        Spacer(minLength: 8)
                        Text(bySets ? String(localized: "\(selected.count) 组") : String(localized: "\(selected.count) 条"))
                        Button { selectedWeight = nil; selectedLabel = nil } label: { Image(systemName: "xmark").frame(width: Studio.controlHeight, height: Studio.controlHeight) }
                            .accessibilityLabel(String(localized: "清除选择"))
                    }.font(Studio.Fonts.body.monospacedDigit()).foregroundStyle(Studio.muted)
                }
                // Native buttons provide large, precise targets for a categorical
                // distribution, including VoiceOver and a single recorded load.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { weightButtons }
                    ScrollView(.horizontal) { HStack(spacing: 12) { weightButtons } }.scrollIndicators(.hidden)
                }
            }
        }.onChange(of: points.map(\.id)) { _, _ in selectedWeight = nil; selectedLabel = nil }
            .onChange(of: selectedLabel) { _, label in
                if let label { selectedWeight = points.first { $0.category == label }?.weight }
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("weight-distribution")
    }
    private var weightHeader: some View {
        LabeledContent {
            Text(String(localized: "公斤")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
        } label: { heading }
    }
    private var heading: some View { Text(bySets ? String(localized: "常用重量") : String(localized: "最大重量")).font(Studio.Fonts.section) }
    @ViewBuilder private var weightButtons: some View {
        ForEach(points) { point in
            Button { selectedWeight = point.weight; selectedLabel = point.category } label: {
                Text(String(localized: "\(point.weight.formatted()) 公斤"))
                    .font(Studio.Fonts.caption.monospacedDigit()).padding(.horizontal, 4).frame(minHeight: Studio.controlHeight)
                    .foregroundStyle(selectedWeight == point.weight ? Studio.accent : Studio.muted)
            }.buttonStyle(RecordPressStyle()).fixedSize(horizontal: true, vertical: false)
                .accessibilityValue(bySets ? String(localized: "\(point.count) 组") : String(localized: "\(point.count) 条"))
                .accessibilityAddTraits(selectedWeight == point.weight ? .isSelected : [])
                .accessibilityIdentifier("insights-weight-\(point.label)")
        }
    }
}
