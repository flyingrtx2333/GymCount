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
        case .frontRaise: Studio.adaptive(0x835C30, 0xF0A782)
        case .bulgarianSplitSquat: Studio.adaptive(0x427538, 0xA3CC89)
        case .lateralRaise: Studio.adaptive(0x317E88, 0x7ED1DA)
        case .hammerCurl: Studio.adaptive(0x645291, 0xB8A1F0)
        case .crunch: Studio.adaptive(0xA44155, 0xFF92A5)
        case .russianTwist: Studio.adaptive(0x246857, 0x73D4B8)
        }
    }
}

struct RecordExerciseDistribution: View {
    let rows: [RecordTrendPoint.Segment]
    let metric: RecordTrendMetric
    let filter: RecordFilter
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var highlighted: ExerciseType?
    private var sectors: [RecordTrendPoint.Segment] { rows.filter { $0.value > 0 } }

    private var total: Double { sectors.reduce(0) { $0 + $1.value } }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric == .weight ? String(localized: "各动作最高重量") : String(localized: "动作占比")).font(Studio.Fonts.section)
            if rows.isEmpty {
                Text("暂无数据").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            } else if metric != .weight && rows.count >= 4 {
                shareStrip.padding(.vertical, 6)
                LazyVGrid(columns: legendColumns, alignment: .leading, spacing: 4) {
                    legendRows(compact: true)
                }
            } else {
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) :
                    AnyLayout(HStackLayout(alignment: .center, spacing: 16))) {
                    if metric != .weight { donut }
                    VStack(alignment: .leading, spacing: 0) { legendRows(compact: false) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if highlighted != nil {
                Color.clear.contentShape(Rectangle()).onTapGesture { highlighted = nil }.accessibilityHidden(true)
            }
        }
        .onChange(of: filter) { highlighted = nil }
        .onChange(of: metric) { highlighted = nil }
        .onChange(of: rows) {
            if let highlighted, !rows.contains(where: { $0.exercise == highlighted }) { self.highlighted = nil }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("exercise-distribution")
    }

    private func toggle(_ exercise: ExerciseType) {
        highlighted = highlighted == exercise ? nil : exercise
    }

    @ScaledMetric(relativeTo: .subheadline) private var columnWidth: CGFloat = 150
    private var legendColumns: [GridItem] {
        [GridItem(typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: columnWidth),
                  spacing: Studio.inset, alignment: .leading)]
    }

    private var shareStrip: some View {
        let total = self.total
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(sectors) { row in
                    Rectangle()
                        .fill(row.exercise?.trendColor ?? Studio.muted)
                        .opacity(highlighted == nil || highlighted == row.exercise ? 1 : 0.38)
                        .frame(width: geometry.size.width * row.value / total)
                        .onTapGesture {
                            if let exercise = row.exercise { toggle(exercise) } else { highlighted = nil }
                        }
                }
            }
        }
        .frame(height: 8)
        .background(Studio.line)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .accessibilityHidden(true)
    }

    private func percentage(of value: Double, total: Double) -> String? {
        guard metric != .weight, total > 0 else { return nil }
        let share = value / total
        let format = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0...1))
        if share > 0 && share < 0.001 { return "<" + 0.001.formatted(format) }
        return share.formatted(format)
    }

    private func legendRows(compact: Bool) -> some View {
        let total = self.total
        return ForEach(rows) { row in
            let share = percentage(of: row.value, total: total)
            let amount = metric.compactFormatted(row.value)
            let details = [amount, share].compactMap { $0 }.joined(separator: " · ")
            if let exercise = row.exercise {
                let selected = highlighted == exercise
                Button { toggle(exercise) } label: {
                    HStack(spacing: 8) {
                        RecordExerciseIcon(exercise: exercise)
                            .overlay(alignment: .bottomTrailing) {
                                Circle()
                                    .fill(exercise.trendColor)
                                    .overlay { Circle().strokeBorder(Studio.background, lineWidth: 1) }
                                    .frame(width: 9, height: 9)
                                    .accessibilityHidden(true)
                            }
                        let name = Text(exercise.recordName)
                            .font(selected ? Studio.Fonts.body.weight(.semibold) : Studio.Fonts.body)
                            .foregroundStyle(selected ? exercise.trendColor : Studio.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        let check = Image(systemName: "checkmark").font(Studio.Fonts.caption.weight(.semibold))
                            .foregroundStyle(exercise.trendColor)
                        if compact {
                            VStack(alignment: .leading, spacing: 2) {
                                name
                                HStack(spacing: 4) {
                                    Text(verbatim: details).font(Studio.Fonts.caption.monospacedDigit())
                                        .foregroundStyle(selected ? exercise.trendColor : Studio.muted)
                                    if selected { check }
                                }
                            }
                        } else {
                            name
                            Spacer()
                            if selected { check }
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(verbatim: amount).font(Studio.Fonts.body)
                                if let share { Text(verbatim: share).font(Studio.Fonts.caption) }
                            }
                            .monospacedDigit().foregroundStyle(selected ? exercise.trendColor : Studio.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RecordPressStyle()).accessibilityLabel(exercise.recordName)
                .accessibilityValue([metric.formatted(row.value), share].compactMap { $0 }.joined(separator: " · "))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("insights-exercise-\(exercise.rawValue)")
            } else {
                (compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())) {
                    Text(String(localized: "多动作合计"))
                    if !compact { Spacer() }
                    Text(verbatim: details).monospacedDigit()
                }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }
        }
    }

    private var donut: some View {
        ZStack {
            Circle().stroke(Studio.line, lineWidth: 9).padding(4.5).accessibilityHidden(true)
            if !sectors.isEmpty {
                Chart(sectors) { row in
                    SectorMark(angle: .value(metric.title, row.value),
                               innerRadius: .ratio(0.83), outerRadius: .ratio(1),
                               angularInset: sectors.count > 1 ? 2 : 0)
                        .foregroundStyle(row.exercise?.trendColor ?? Studio.muted)
                        .opacity(highlighted == nil || row.exercise == highlighted ? 1 : 0.38)
                        .cornerRadius(1.5)
                }.chartLegend(.hidden)
                    .chartGesture { proxy in
                        SpatialTapGesture().onEnded { tap in
                            let size = proxy.plotSize
                            let radius = min(size.width, size.height) / 2
                            let distance = hypot(tap.location.x - size.width / 2, tap.location.y - size.height / 2)
                            guard distance >= radius * 0.75, distance <= radius,
                                  let value = proxy.value(atAngle: proxy.angle(at: tap.location), as: Double.self) else {
                                highlighted = nil
                                return
                            }
                            var end = 0.0
                            for sector in sectors {
                                end += sector.value
                                if value < end {
                                    if let exercise = sector.exercise { toggle(exercise) } else { highlighted = nil }
                                    return
                                }
                            }
                            highlighted = nil
                        }
                    }
                    // Replacing sectors must not interpolate removed slices
                    // through an invalid zero-total pie inside Swift Charts.
                    .id(sectors.map { "\($0.exercise?.rawValue ?? "-"):\($0.value)" })
                    .transaction { $0.animation = nil; $0.disablesAnimations = true }
                    .accessibilityHidden(true)
            }
            if highlighted != nil {
                Button { highlighted = nil } label: {
                    Image(systemName: "xmark").font(Studio.Fonts.caption.weight(.semibold)).foregroundStyle(Studio.muted)
                }
                .buttonStyle(RecordPressStyle()).accessibilityLabel(String(localized: "清除选择"))
                .accessibilityIdentifier("exercise-distribution-clear")
            }
        }.frame(width: 84, height: 84)
    }

}

struct RecordWeightDistribution: View {
    let rows: [TrendBreakdowns.Load]
    let metric: RecordTrendMetric
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedWeight: Double?
    @State private var selectedLabel: String?
    private typealias Point = TrendBreakdowns.Load
    private var valueMetric: RecordTrendMetric { metric == .weight ? .records : metric }
    private var points: [Point] { rows.prefix(8).sorted { $0.weight < $1.weight } }
    private var selected: Point? { points.first { $0.weight == selectedWeight } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if points.count == 1, let point = points.first {
                let load = String(localized: "\(point.weight.formatted()) 公斤")
                let frequency = valueMetric.formatted(point.value)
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
                RecordInlineState(title: String(localized: "暂无数据"), systemImage: "scalemass")
            } else if points.count > 1 {
                Chart(points) { point in
                    BarMark(x: .value(String(localized: "重量"), point.label), y: .value(valueMetric.title, point.value))
                        .cornerRadius(3).foregroundStyle(Studio.accent.opacity(selected == nil || selected?.id == point.id ? 0.9 : 0.3))
                        .accessibilityLabel(String(localized: "\(point.weight.formatted()) 公斤"))
                        .accessibilityValue(valueMetric.formatted(point.value))
                }.chartXSelection(value: $selectedLabel)
                    .chartGesture { proxy in
                        SpatialTapGesture().onEnded { event in proxy.selectXValue(at: event.location.x) }
                    }
                    .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: Studio.hairline)).foregroundStyle(Studio.line.opacity(0.65))
                        AxisValueLabel { if let value = value.as(Double.self) { Text(valueMetric == .active ? RecordTrendMetric.clock(value) : value.formatted()) } }
                    }
                }.chartXAxis {
                    AxisMarks { value in
                        AxisValueLabel {
                            if let category = value.as(String.self), let point = points.first(where: { $0.label == category }) {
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
                        Text(valueMetric.formatted(selected.value))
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
        }.onChange(of: metric) { _, _ in selectedWeight = nil; selectedLabel = nil }
            .onChange(of: points.map(\.id)) { _, _ in selectedWeight = nil; selectedLabel = nil }
            .onChange(of: selectedLabel) { _, label in
                if let label { selectedWeight = points.first { $0.label == label }?.weight }
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("weight-distribution")
    }
    private var weightHeader: some View {
        LabeledContent {
            Text(valueMetric.title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
        } label: { heading }
    }
    private var heading: some View { Text(String(localized: "按最高重量分布")).font(Studio.Fonts.section) }
    @ViewBuilder private var weightButtons: some View {
        ForEach(points) { point in
            Button { selectedWeight = point.weight; selectedLabel = point.label } label: {
                Text(String(localized: "\(point.weight.formatted()) 公斤"))
                    .font(Studio.Fonts.caption.monospacedDigit()).padding(.horizontal, 4).frame(minHeight: Studio.controlHeight)
                    .foregroundStyle(selectedWeight == point.weight ? Studio.accent : Studio.muted)
            }.buttonStyle(RecordPressStyle()).fixedSize(horizontal: true, vertical: false)
                .accessibilityValue(valueMetric.formatted(point.value))
                .accessibilityAddTraits(selectedWeight == point.weight ? .isSelected : [])
                .accessibilityIdentifier("insights-weight-\(point.label)")
        }
    }
}
