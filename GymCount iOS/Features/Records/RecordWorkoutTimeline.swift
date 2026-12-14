import SwiftUI
import Charts

struct RecordWorkoutTimeline: View {
    let timeline: WorkoutTimeline
    var title = String(localized: "时间轴")
    var timeOffset: TimeInterval = 0
    var usesSegmentTime = false
    var segmentPicker: AnyView?
    var setRegions: [RecordSetRegion] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption2) private var eventAccessoryWidth: CGFloat = 18
    @ScaledMetric(relativeTo: .caption2) private var setLabelHeight: CGFloat = 24
    @State private var channel = WorkoutSensorChannel.acceleration
    @State private var eventSource = WorkoutEventSource.detected
    @State private var selectedTime: Double?
    @State private var gestureTime: Double?
    @State private var windowSeconds: Double = 0
    @State private var windowAnchor: Double = 0
    @State private var vectors: [WorkoutSensorVector] = []
    @State private var curve: [WorkoutCurvePoint] = []
    @State private var expanded = false

    private var channels: [WorkoutSensorChannel] { WorkoutSensorChannel.available(in: timeline) }
    private var sources: [WorkoutEventSource] { WorkoutEventSource.available(in: timeline) }
    private var events: [Double] { eventSource.times(in: timeline) }
    private var extent: Double { max(1, timeline.duration) }
    private var visibleSetRegions: [RecordSetRegion] { setRegions.filter { $0.intersects(visible) } }
    private var visible: ClosedRange<Double> {
        guard windowSeconds > 0, windowSeconds < extent else { return 0...extent }
        let start = min(max(0, windowAnchor - windowSeconds / 2), extent - windowSeconds)
        return start...(start + windowSeconds)
    }
    private var selectedRep: Int? {
        guard let selectedTime else { return nil }
        return events.indices.min(by: { abs(events[$0] - selectedTime) < abs(events[$1] - selectedTime) })
            .flatMap { abs(events[$0] - selectedTime) < 0.15 ? $0 : nil }
    }
    private var inspected: WorkoutSensorVector? {
        WorkoutCurve.nearest(in: vectors, to: selectedTime)
    }
    private var yDomain: ClosedRange<Double> {
        let values = curve.map(\.value)
        let low = values.min() ?? -1, high = values.max() ?? 1
        let padding = max(0.05, (high - low) * 0.12)
        return (low - padding)...(high + padding)
    }
    private let axisColors = [Studio.accent, Studio.adaptive(0x356E75, 0x8FC2C7), Studio.adaptive(0x946259, 0xD1A095)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let segmentPicker { segmentPicker }
            if !channels.isEmpty {
                inspector
                sensorChart
                chartFooter
            }
            if !events.isEmpty { repetitionList }
            if timeline.isPartial {
                Label(String(localized: "部分采样"), systemImage: "circle.lefthalf.filled")
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }
        }.padding(.vertical, 8)
            .onAppear { prepare() }
            .onChange(of: channel) { _, _ in vectors = channel.vectors(in: timeline); prepareCurve() }
            .onChange(of: windowSeconds) { _, _ in windowAnchor = selectedTime ?? windowSeconds / 2; prepareCurve() }
            .onChange(of: selectedTime) { _, value in
                if let value, !value.isFinite { selectedTime = nil }
            }
            .onChange(of: gestureTime) { _, value in
                // Charts clears its transient gesture binding on touch-up. Keep
                // the inspected point until the user explicitly clears it.
                if let value, value.isFinite { selectedTime = min(visible.upperBound, max(visible.lowerBound, value)) }
            }
            .onChange(of: timeline) { _, _ in selectedTime = nil; prepare() }
    }

    private var header: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .center))) {
            Text(title).font(Studio.Fonts.section)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            if !channels.isEmpty {
                Menu {
                    ForEach(channels) { value in
                        Button { channel = value } label: {
                            if channel == value { Label(value.title, systemImage: "checkmark") } else { Text(value.title) }
                        }.accessibilityIdentifier("timeline-channel-\(value.rawValue)")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(channel.title).font(Studio.Fonts.body.weight(.medium))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }.frame(minHeight: Studio.controlHeight)
                }.accessibilityLabel(String(localized: "传感器"))
                    .accessibilityValue(channel.title).accessibilityIdentifier("timeline-channel")
            }
        }
    }

    private var inspector: some View {
        let sample = inspected
        return (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))) {
                ForEach(0..<3, id: \.self) { axis in
                    HStack(spacing: 5) {
                        Circle().fill(axisColors[axis]).frame(width: 5, height: 5).accessibilityHidden(true)
                        Text(channel.axes[axis]).font(Studio.Fonts.control)
                        if let sample { Text(sample[axis], format: .number.precision(.fractionLength(2))).font(Studio.Fonts.caption.monospacedDigit()) }
                    }.foregroundStyle(Studio.ink)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(channel.axes[axis])
                        .accessibilityValue(sample.map { $0[axis].formatted(.number.precision(.fractionLength(2))) + " " + channel.unit } ?? channel.unit)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if usesSegmentTime {
                    Text(String(localized: "段内时间")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }
                Text(channel.unit).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
        }.accessibilityIdentifier("timeline-axis-values")
    }

    private var sensorChart: some View {
        Chart {
            ForEach(curve) { point in
                LineMark(x: .value("Time", point.time), y: .value(channel.unit, point.value), series: .value("Axis", point.series))
                    .foregroundStyle(axisColors[point.axis]).lineStyle(StrokeStyle(lineWidth: 1.2))
            }
            ForEach(Array(events.enumerated()), id: \.offset) { _, time in
                if visible.contains(time) {
                    RuleMark(x: .value("Event", time))
                        .foregroundStyle(Studio.accent.opacity(0.18))
                        .lineStyle(StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                        .accessibilityLabel(eventSource.title)
                        .accessibilityValue(timecode(time, precise: true))
                }
            }
            if let time = selectedTime, visible.contains(time) {
                RuleMark(x: .value("Selection", time)).foregroundStyle(Studio.ink.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }.chartXScale(domain: visible, range: .plotDimension(startPadding: 0, endPadding: 0))
            .chartYScale(domain: yDomain)
            .chartBackground { proxy in
                GeometryReader { geometry in
                    if let anchor = proxy.plotFrame {
                        RecordSetRegionBackdrop(regions: setRegions, visible: visible,
                                                plotFrame: geometry[anchor], labelHeight: setLabelHeight)
                    }
                }.allowsHitTesting(false)
            }
            .chartXSelection(value: $gestureTime)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Studio.line.opacity(0.6))
                    AxisValueLabel { if let seconds = value.as(Double.self) { Text(timecode(seconds)).font(Studio.Fonts.axis.monospacedDigit()).foregroundStyle(Studio.muted) } }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Studio.line.opacity(0.6))
                    AxisValueLabel { if let number = value.as(Double.self) { Text(number, format: .number.precision(.fractionLength(0...1))).font(Studio.Fonts.axis).foregroundStyle(Studio.muted) } }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if !events.isEmpty, let anchor = proxy.plotFrame {
                        eventRail(plotFrame: geometry[anchor], y: geometry.size.height + 10)
                    }
                }.allowsHitTesting(false)
            }
            .frame(height: typeSize.isAccessibilitySize ? 200 : 180)
            .padding(.top, visibleSetRegions.isEmpty ? 0 : setLabelHeight)
            .padding(.bottom, events.isEmpty ? 0 : 20)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(channel.title)
            .accessibilityValue(chartAccessibilityValue)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: select(min(extent, (selectedTime ?? 0) + 1))
                case .decrement: select(max(0, (selectedTime ?? 0) - 1))
                @unknown default: break
                }
            }
            .accessibilityIdentifier("workout-sensor-chart")
    }

    private var chartAccessibilityValue: String {
        let cursor = selectedTime.map { timecode($0, precise: true) } ?? "\(timecode(visible.lowerBound)) – \(timecode(visible.upperBound))"
        let groups = visibleSetRegions.map { region in
            "\(region.title), \(timecode(region.firstCompletion, precise: true)) – \(timecode(region.lastCompletion, precise: true))"
        }
        return ([cursor] + groups).joined(separator: "; ")
    }

    // Read geometry where the rail is drawn. Writing it into parent view state
    // restarts Chart layout during menu presentation and List transitions.
    private func eventRail(plotFrame: CGRect, y: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: plotFrame.minX, y: y))
                path.addLine(to: CGPoint(x: plotFrame.maxX, y: y))
            }.stroke(Studio.line, lineWidth: 1)
            ForEach(Array(events.enumerated()), id: \.offset) { index, time in
                if visible.contains(time) {
                    Image(systemName: eventSource.symbol).font(.system(size: selectedRep == index ? 9 : 6, weight: .semibold))
                        .foregroundStyle(selectedRep == index ? Studio.ink : Studio.accent)
                        .position(x: plotFrame.minX + (time - visible.lowerBound) / (visible.upperBound - visible.lowerBound) * plotFrame.width, y: y)
                }
            }
        }.accessibilityHidden(true)
    }

    private var chartFooter: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))) {
            if windowSeconds > 0 {
                Button { moveWindow(-1) } label: { Image(systemName: "chevron.left").frame(width: Studio.controlHeight, height: Studio.controlHeight) }
                    .disabled(visible.lowerBound == 0).accessibilityLabel(String(localized: "上一时段"))
                    .accessibilityIdentifier("timeline-previous-window")
            }
            if typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 8) {
                    cursorTime
                    Spacer(minLength: 0)
                    clearSelection
                        .opacity(selectedTime == nil ? 0 : 1)
                        .disabled(selectedTime == nil)
                        .accessibilityHidden(selectedTime == nil)
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                cursorTime
                if selectedTime != nil { clearSelection }
            }
            if windowSeconds > 0 {
                Button { moveWindow(1) } label: { Image(systemName: "chevron.right").frame(width: Studio.controlHeight, height: Studio.controlHeight) }
                    .disabled(visible.upperBound == extent).accessibilityLabel(String(localized: "下一时段"))
                    .accessibilityIdentifier("timeline-next-window")
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Menu {
                ForEach([0.0, 15.0, 30.0], id: \.self) { value in
                    if value == 0 || value < extent {
                        Button(value == 0 ? String(localized: "全程") : String(localized: "\(Int(value)) 秒")) { windowSeconds = value }
                            .accessibilityIdentifier("timeline-window-\(Int(value))")
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: windowSeconds > 0 ? "minus.magnifyingglass" : "plus.magnifyingglass")
                    Text(windowSeconds == 0 ? String(localized: "全程") : String(localized: "\(Int(windowSeconds)) 秒"))
                }.font(Studio.Fonts.control).frame(minHeight: Studio.controlHeight)
            }.accessibilityIdentifier("timeline-window")
        }
    }

    private var cursorTime: some View {
        Text(selectedTime.map { timecode($0, precise: true) } ?? "\(timecode(visible.lowerBound)) – \(timecode(visible.upperBound))")
            .font(Studio.Fonts.caption.monospacedDigit()).foregroundStyle(Studio.muted)
            .minimumScaleFactor(0.85)
            .accessibilityLabel(String(localized: "时间"))
            .accessibilityValue(selectedTime.map { timecode($0, precise: true) } ?? "\(timecode(visible.lowerBound)) – \(timecode(visible.upperBound))")
            .accessibilityIdentifier("timeline-cursor-time")
    }

    private var clearSelection: some View {
        Button { selectedTime = nil } label: {
            Image(systemName: "xmark.circle.fill").font(.body)
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
        }.foregroundStyle(Studio.muted).accessibilityLabel(String(localized: "清除选中"))
            .accessibilityIdentifier("timeline-clear-selection")
    }

    private var repetitionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())) {
                if sources.count > 1 {
                    Menu {
                        ForEach(sources) { source in
                            Button(source.title) { eventSource = source; selectedTime = nil }
                                .accessibilityIdentifier("timeline-event-source-\(source.rawValue)")
                        }
                    } label: {
                        HStack(spacing: 5) { Text(eventSource.title); Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)) }
                            .font(Studio.Fonts.body.weight(.medium)).frame(minHeight: Studio.controlHeight)
                    }.accessibilityIdentifier("timeline-event-source")
                } else { Text(eventSource.title).font(Studio.Fonts.body.weight(.medium)).frame(minHeight: Studio.controlHeight) }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Text(String(localized: "\(events.count) 次")).font(Studio.Fonts.body.monospacedDigit()).foregroundStyle(Studio.muted)
            }
            Divider().overlay(Studio.line)
            ForEach(Array(events.enumerated()).prefix(expanded ? events.count : 6), id: \.offset) { index, time in
                Button { select(time) } label: {
                    HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 14) {
                        Text((index + 1).formatted(.number.precision(.integerLength(2))))
                            .font(Studio.Fonts.caption.monospacedDigit()).foregroundStyle(selectedRep == index ? Studio.accent : Studio.muted)
                            .frame(minWidth: 24, alignment: .leading)
                        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())) {
                            Text(timecode(time, precise: true)).font(Studio.Fonts.body.monospacedDigit()).foregroundStyle(Studio.ink)
                            if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                            if index > 0 {
                                Text(String(localized: "间隔 \((time - events[index - 1]).formatted(.number.precision(.fractionLength(2)))) 秒"))
                                    .font(Studio.Fonts.caption.monospacedDigit()).foregroundStyle(Studio.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        Image(systemName: selectedRep == index ? "scope" : "chevron.right")
                            .font(Studio.Fonts.axis).foregroundStyle(selectedRep == index ? Studio.accent : Studio.muted)
                            .frame(width: typeSize.isAccessibilitySize ? eventAccessoryWidth : nil)
                    }
                    // The interval already asks for its full wrapped height.
                    // Give the entire row that same intrinsic height, otherwise
                    // List can compress its HStack while the text overflows it.
                    .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                    .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "第 \(index + 1) 次"))
                    .accessibilityValue(timecode(time, precise: true))
                    .accessibilityAddTraits(selectedRep == index ? .isSelected : [])
                    .accessibilityIdentifier("timeline-rep-\(index + 1)")
                Divider().overlay(Studio.line.opacity(0.6))
            }
            if events.count > 6 {
                Button(expanded ? String(localized: "收起") : String(localized: "全部 \(events.count) 次")) {
                    withAnimation(RecordMotion.animation(reduced: reduceMotion)) { expanded.toggle() }
                }.font(Studio.Fonts.body).frame(minHeight: Studio.controlHeight).accessibilityIdentifier("timeline-expand-reps")
            }
        }.fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
    }

    private func select(_ time: Double) {
        selectedTime = time
        if windowSeconds > 0 { windowAnchor = time; prepareCurve() }
    }
    private func moveWindow(_ direction: Double) {
        let center = (visible.lowerBound + visible.upperBound) / 2
        windowAnchor = min(extent - windowSeconds / 2, max(windowSeconds / 2, center + direction * windowSeconds * 0.75))
        selectedTime = nil; prepareCurve()
    }
    private func prepare() {
        if !channels.contains(channel), let first = channels.first { channel = first }
        if !sources.contains(eventSource), let first = sources.first { eventSource = first }
        vectors = channel.vectors(in: timeline)
        prepareCurve()
    }
    private func prepareCurve() {
        curve = WorkoutCurve.points(in: vectors, visible: visible)
    }
    private func timecode(_ seconds: Double, precise: Bool = false) -> String {
        let value = max(0, seconds + timeOffset)
        let hours = Int(value) / 3600, minutes = (Int(value) / 60) % 60
        let second = precise ? String(format: "%05.2f", value.truncatingRemainder(dividingBy: 60)) : String(format: "%02d", Int(value) % 60)
        return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(second)" : "\(Int(value) / 60):\(second)"
    }
}
