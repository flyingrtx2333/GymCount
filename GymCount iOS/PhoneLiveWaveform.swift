#if GYMCOUNT_SYNC
import SwiftUI

@MainActor
final class PhoneLiveMotion: ObservableObject {
    struct Marker {
        let id: UUID
        let time: Double
    }

    static let window: Double = 20
    @Published private(set) var frames: [LiveMotionPacket.Frame] = []
    @Published private(set) var markers: [Marker] = []
    private var workoutID: UUID?

    func selectWorkout(_ id: UUID?) {
        guard id != workoutID else { return }
        workoutID = id
        frames = []
        markers = []
    }

    func accept(_ packet: LiveMotionPacket) {
        guard packet.workoutID == workoutID else { return }
        let incoming = packet.frames.filter { $0.time > (frames.last?.time ?? 0) }
        guard let latest = incoming.last?.time else { return }
        frames = Array((frames + incoming).filter { $0.time >= latest - Self.window }.suffix(320))
    }

    func mark(id: UUID, at time: Double) {
        guard !markers.contains(where: { $0.id == id }) else { return }
        markers = Array((markers + [Marker(id: id, time: time)]).suffix(64))
    }
}

private extension WorkoutSensorChannel {
    func values(in frame: LiveMotionPacket.Frame) -> [Double]? {
        let vector: WorkoutTimeline.Vector?
        switch self {
        case .acceleration:
            return [frame.acceleration.x, frame.acceleration.y, frame.acceleration.z]
        case .userAcceleration: vector = frame.motion?.userAcceleration
        case .rotation: vector = frame.motion?.rotationRate
        case .attitude: return frame.motion.map { [$0.attitude.x, $0.attitude.y, $0.attitude.z].map { $0 * 180 / .pi } }
        case .gravity: vector = frame.motion?.gravity
        case .magneticField: vector = frame.motion?.magneticField
        }
        return vector.map { [$0.x, $0.y, $0.z] }
    }

    var minimumPlotRange: Double {
        switch self {
        case .acceleration, .userAcceleration, .gravity: 1
        case .rotation: 2
        case .attitude: 180
        case .magneticField: 60
        }
    }
}

struct PhoneLiveWaveform: View {
    @ObservedObject var motion: PhoneLiveMotion
    let streaming: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption2) private var axisWidth: CGFloat = 45
    @ScaledMetric(relativeTo: .caption2) private var axisHeight: CGFloat = 19
    @State private var channel = WorkoutSensorChannel.acceleration

    private let traceColors = [Studio.adaptive(0x16756A, 0x57D2B9), Studio.adaptive(0x4F64A1, 0x9BAEFF), Studio.ink]

    private var available: [WorkoutSensorChannel] {
        WorkoutSensorChannel.allCases.filter { channel in motion.frames.contains { channel.values(in: $0) != nil } }
    }

    private var selectedChannel: WorkoutSensorChannel {
        available.contains(channel) ? channel : .acceleration
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(Studio.line)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    if !motion.frames.isEmpty { channelMenu.fixedSize() }
                }
                VStack(alignment: .leading, spacing: 3) {
                    heading
                    if !motion.frames.isEmpty { channelMenu }
                }
            }
            .padding(.vertical, typeSize > .large ? 0 : -5)
            if let latest = motion.frames.last {
                let selected = selectedChannel
                let values = points(for: selected)
                Group {
                    plot(values, latest: latest.time, minimumRange: selected.minimumPlotRange,
                         colors: traceColors, axisUnit: selected.unit == "g" ? selected.unit : "")
                        .accessibilityLabel(selected.title)
                        .accessibilityIdentifier("live-waveform-plot")
                        .id(selected)
                        .transition(.opacity)
                }
                .containerRelativeFrame(.vertical) { height, _ in min(228, max(159, height * 0.31)) }
                .animation(RecordMotion.press(reduced: reduceMotion), value: selected)
                legend(selected, latest: latest.time)
                let summaries = [WorkoutSensorChannel.userAcceleration, .rotation].filter(available.contains)
                if !summaries.isEmpty {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    layout {
                        ForEach(summaries) { channel in
                            if channel == .rotation, summaries.count == 2 {
                                Divider().overlay(Studio.line).accessibilityHidden(true)
                            }
                            signalSummary(channel, latest: latest.time)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                }
            } else {
                RecordInlineState(title: String(localized: "等待手表采样"), systemImage: "waveform.path")
                    .accessibilityIdentifier("live-waveform-empty")
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(localized: "运动波形")).font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
            if let latest = motion.frames.last {
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    let recent = streaming && abs(clock.date.timeIntervalSince1970 - latest.time) < 2.5
                    HStack(spacing: 5) {
                        Circle().fill(recent ? traceColors[0] : Studio.muted)
                            .frame(width: 5, height: 5).accessibilityHidden(true)
                        Text(recent ? String(localized: "实时") : String(localized: "最近采样"))
                    }
                    .font(Studio.Fonts.axis).foregroundStyle(Studio.muted)
                    .contentTransition(.opacity)
                    .animation(RecordMotion.press(reduced: reduceMotion), value: recent)
                }
                .accessibilityIdentifier("live-waveform-status")
            }
        }
    }

    private var channelMenu: some View {
        Menu {
            Picker(String(localized: "传感器"), selection: Binding(get: { selectedChannel }, set: { channel = $0 })) {
                ForEach(available) { value in Text(value.title).tag(value) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedChannel.title)
                    .contentTransition(.opacity)
                    .animation(RecordMotion.press(reduced: reduceMotion), value: selectedChannel)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(Studio.Fonts.control)
            .foregroundStyle(Studio.accent)
            .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("live-waveform-channel")
    }

    private func legend(_ selected: WorkoutSensorChannel, latest: Double) -> some View {
        let hasMarkers = motion.markers.contains { (latest - PhoneLiveMotion.window...latest).contains($0.time) }
        let axes = HStack(spacing: 8) {
            ForEach(Array(zip(selected.axes, traceColors)), id: \.0) { name, color in
                HStack(spacing: 4) {
                    Capsule().fill(color).frame(width: 9, height: 2)
                    Text(name)
                }
            }
            if selected.unit != "g" { Text(selected.unit) }
        }.foregroundStyle(Studio.muted)
        let marker = Label(String(localized: "识别打点"), systemImage: "diamond.fill").foregroundStyle(Studio.accent)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                axes.fixedSize()
                if hasMarkers { marker.fixedSize() }
            }
            VStack(alignment: .leading, spacing: 4) {
                axes
                if hasMarkers { marker }
            }
        }
        .frame(maxWidth: .infinity)
        .font(Studio.Fonts.axis)
        .accessibilityElement(children: .combine)
    }

    private struct Point {
        let time: Double
        let values: [Double]
    }

    private func points(for channel: WorkoutSensorChannel) -> [Point] {
        motion.frames.compactMap { frame in channel.values(in: frame).map { Point(time: frame.time, values: $0) } }
    }

    private func signalSummary(_ channel: WorkoutSensorChannel, latest: Double) -> some View {
        let values = points(for: channel).map { point in
            Point(time: point.time, values: [sqrt(point.values.reduce(0) { $0 + $1 * $1 })])
        }
        let color = traceColors[channel == .rotation ? 1 : 0]
        return VStack(alignment: .leading, spacing: 5) {
            Text(channel.title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            if let value = values.last?.values.first {
                RecordNumberText(value: value.formatted(.number.precision(.fractionLength(2))) + " " + channel.unit,
                                 numberFont: Studio.Fonts.rowMetric, unitFont: Studio.Fonts.axis)
                    .foregroundStyle(Studio.accent)
            }
            plot(values, latest: latest, minimumRange: channel.minimumPlotRange, colors: [color])
                .frame(height: 28)
                .accessibilityHidden(true)
        }
        .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
    }

    private func plot(_ points: [Point], latest: Double, minimumRange: Double, colors: [Color], axisUnit: String? = nil) -> some View {
        let primary = axisUnit != nil
        let markers = primary ? motion.markers : []
        let maximum = points.lazy.flatMap(\.values).map(abs).max() ?? 0
        let range = max(minimumRange, maximum)
        let scale = primary ? ceil(range) : range
        let start = latest - PhoneLiveMotion.window
        return Canvas { context, size in
            let left: CGFloat = primary ? min(axisWidth, size.width / 4) : 0
            let right = size.width - (primary ? 3 : 0)
            let top: CGFloat = primary ? 7 : 1
            let bottom = max(top + 1, size.height - (primary ? axisHeight : 1))
            let grid = Path { path in
                for fraction in primary ? [0.0, 0.25, 0.5, 0.75, 1.0] : [] {
                    let y = top + (bottom - top) * fraction
                    path.move(to: CGPoint(x: left, y: y))
                    path.addLine(to: CGPoint(x: right, y: y))
                    if fraction == 0 || fraction == 0.5 || fraction == 1 {
                        let x = left + (right - left) * fraction
                        path.move(to: CGPoint(x: x, y: top))
                        path.addLine(to: CGPoint(x: x, y: bottom))
                    }
                }
            }
            context.stroke(grid, with: .color(Studio.line), lineWidth: Studio.hairline)

            func x(_ time: Double) -> CGFloat { left + (right - left) * (time - start) / PhoneLiveMotion.window }
            for axis in colors.indices {
                var previous: Double?
                let trace = Path { path in
                    for point in points where point.time >= start {
                        guard point.values.indices.contains(axis) else { continue }
                        let value = point.values[axis]
                        let fraction = primary ? (1 - value / scale) / 2 : 1 - value / scale
                        let p = CGPoint(x: x(point.time), y: top + (bottom - top) * fraction)
                        if let previous, point.time - previous < 0.24 { path.addLine(to: p) }
                        else { path.move(to: p) }
                        previous = point.time
                    }
                }
                context.stroke(trace, with: .color(colors[axis]), style: StrokeStyle(lineWidth: primary ? 1.35 : 1.1, lineCap: .round, lineJoin: .round))
            }
            guard primary else { return }
            for index in 0...4 {
                let fraction = Double(index) / 4
                let tick = scale * (1 - 2 * fraction)
                let unit = axisUnit ?? ""
                let label = tick.formatted(.number.precision(.fractionLength(0...1))) + (tick == 0 || unit.isEmpty ? "" : " " + unit)
                context.draw(Text(label)
                    .font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                    at: CGPoint(x: left - 5, y: top + (bottom - top) * fraction), anchor: .trailing)
            }
            for marker in markers where (start...latest).contains(marker.time) {
                let x = x(marker.time)
                let rule = Path { path in
                    path.move(to: CGPoint(x: x, y: top))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                context.stroke(rule, with: .color(Studio.accent.opacity(0.52)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                let marker = Path { path in
                    path.move(to: CGPoint(x: x, y: top - 3))
                    path.addLine(to: CGPoint(x: x + 3, y: top))
                    path.addLine(to: CGPoint(x: x, y: top + 3))
                    path.addLine(to: CGPoint(x: x - 3, y: top))
                    path.closeSubpath()
                }
                context.fill(marker, with: .color(Studio.accent))
            }
            for (label, offset, anchor) in [("−20 s", 0.0, UnitPoint.leading), ("−10 s", 0.5, .center), ("0 s", 1.0, .trailing)] {
                context.draw(Text(label).font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                             at: CGPoint(x: left + (right - left) * offset, y: size.height - axisHeight * 0.31), anchor: anchor)
            }
        }
        .clipped()
    }
}
#endif
