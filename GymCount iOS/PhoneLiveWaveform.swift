#if GYMCOUNT_SYNC
import SwiftUI

@MainActor
final class PhoneLiveMotion: ObservableObject {
    struct Marker {
        let id: UUID
        let time: Double
    }

    nonisolated static let window: Double = 20
    private static let frameLimit = 320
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
        let lastTime = frames.last?.time ?? 0
        guard let latest = packet.frames.last?.time, latest > lastTime else { return }
        let cutoff = latest - Self.window
        // Packets arrive in timestamp order; a retransmission can overlap the window.
        let incoming = packet.frames.drop { $0.time <= lastTime || $0.time < cutoff }.suffix(Self.frameLimit)
        let retained = frames.drop { $0.time < cutoff }.suffix(Self.frameLimit - incoming.count)
        var next: [LiveMotionPacket.Frame] = []
        next.reserveCapacity(retained.count + incoming.count)
        next.append(contentsOf: retained)
        next.append(contentsOf: incoming)
        frames = next
    }

    func mark(id: UUID, at time: Double) {
        guard !markers.contains(where: { $0.id == id }) else { return }
        markers = Array((markers + [Marker(id: id, time: time)]).suffix(64))
    }

    func companionProgress(for exercise: ExerciseType, at date: Date) -> Double {
        let now = date.timeIntervalSince1970
        guard let latest = frames.last, latest.companionExercise == exercise,
              let progress = latest.companionProgress, latest.time <= now + 0.3 else { return 0 }
        // Short network gaps should hold the pose, longer ones should relax it.
        let age = now - latest.time
        if age > 0.8 { return progress * max(0, 1 - (age - 0.8) / 0.6) }
        // Use sensor time inside each 320 ms packet. This keeps the pet moving
        // between arrivals and holds the last measured pose instead of predicting motion.
        let presentation = now - 0.38
        var right = latest
        for left in frames.dropLast().suffix(12).reversed() {
            guard left.companionExercise == exercise, let start = left.companionProgress,
                  let end = right.companionProgress, right.time - left.time <= 0.25 else { break }
            if presentation >= right.time { return end }
            if presentation >= left.time {
                let weight = (presentation - left.time) / (right.time - left.time)
                return start + (end - start) * weight
            }
            right = left
        }
        return right.companionProgress ?? progress
    }
}

private extension WorkoutTimeline.Vector {
    var components: SIMD3<Double> { SIMD3(x, y, z) }
    var magnitude: Double { (x * x + y * y + z * z).squareRoot() }
}

private extension WorkoutSensorChannel {
    func values(in frame: LiveMotionPacket.Frame) -> SIMD3<Double>? {
        switch self {
        case .acceleration: SIMD3(frame.acceleration.x, frame.acceleration.y, frame.acceleration.z)
        case .userAcceleration: frame.motion?.userAcceleration.components
        case .rotation: frame.motion?.rotationRate.components
        case .attitude: frame.motion.map { $0.attitude.components * 180 / .pi }
        case .gravity: frame.motion?.gravity.components
        case .magneticField: frame.motion?.magneticField?.components
        }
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

private struct LiveWaveformPlot {
    struct Trace {
        var points: [(time: Double, values: SIMD3<Double>)] = []
        var peak: Double = 0

        init(capacity: Int) { points.reserveCapacity(capacity) }

        mutating func append(time: Double, values: SIMD3<Double>) {
            points.append((time, values))
            peak = max(peak, abs(values.x), abs(values.y), abs(values.z))
        }
    }

    let channels: [WorkoutSensorChannel]
    let selected: WorkoutSensorChannel
    var main: Trace
    var accelerationMagnitude: Trace
    var rotationMagnitude: Trace

    init(frames: [LiveMotionPacket.Frame], requested: WorkoutSensorChannel) {
        let hasMotion = frames.contains { $0.motion != nil }
        var channels: [WorkoutSensorChannel] = frames.isEmpty ? [] : [.acceleration]
        if hasMotion {
            channels += [.userAcceleration, .rotation, .attitude, .gravity]
            if frames.contains(where: { $0.motion?.magneticField != nil }) { channels.append(.magneticField) }
        }
        self.channels = channels
        selected = channels.contains(requested) ? requested : .acceleration
        main = Trace(capacity: frames.count)
        accelerationMagnitude = Trace(capacity: hasMotion ? frames.count : 0)
        rotationMagnitude = Trace(capacity: hasMotion ? frames.count : 0)
        for frame in frames {
            if let values = selected.values(in: frame) { main.append(time: frame.time, values: values) }
            if let motion = frame.motion {
                accelerationMagnitude.append(time: frame.time, values: SIMD3(motion.userAcceleration.magnitude, 0, 0))
                rotationMagnitude.append(time: frame.time, values: SIMD3(motion.rotationRate.magnitude, 0, 0))
            }
        }
    }
}

struct PhoneLiveWaveform: View {
    @ObservedObject var motion: PhoneLiveMotion
    let streaming: Bool
    var isRecap = false
    var waitingForConnection = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption2) private var axisWidth: CGFloat = 45
    @ScaledMetric(relativeTo: .caption2) private var axisHeight: CGFloat = 19
    @State private var channel = WorkoutSensorChannel.acceleration

    private let traceColors = [Studio.adaptive(0x16756A, 0x57D2B9), Studio.adaptive(0x4F64A1, 0x9BAEFF), Studio.ink]

    var body: some View {
        let data = LiveWaveformPlot(frames: motion.frames, requested: channel)
        let selected = data.selected
        VStack(alignment: .leading, spacing: 8) {
            Divider().overlay(Studio.line)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    if !motion.frames.isEmpty { channelMenu(data.channels, selected: selected).fixedSize() }
                }
                VStack(alignment: .leading, spacing: 3) {
                    heading
                    if !motion.frames.isEmpty { channelMenu(data.channels, selected: selected) }
                }
            }
            .padding(.vertical, typeSize > .large ? 0 : -5)
            if let latest = motion.frames.last {
                Group {
                    plot(data.main, latest: latest.time, minimumRange: selected.minimumPlotRange,
                         colors: traceColors, axisUnit: selected.unit == "g" ? selected.unit : "")
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isImage)
                        .accessibilityLabel(selected.title)
                        .accessibilityIdentifier("live-waveform-plot")
                        .id(selected)
                        .transition(.opacity)
                }
                .containerRelativeFrame(.vertical) { height, _ in
                    isRecap ? min(150, max(112, height * 0.20)) : min(228, max(159, height * 0.31))
                }
                .animation(RecordMotion.press(reduced: reduceMotion), value: selected)
                legend(selected, latest: latest.time)
                if !isRecap, !data.rotationMagnitude.points.isEmpty {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    layout {
                        signalSummary(.userAcceleration, trace: data.accelerationMagnitude, latest: latest.time)
                        Divider().overlay(Studio.line).accessibilityHidden(true)
                        signalSummary(.rotation, trace: data.rotationMagnitude, latest: latest.time)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                }
            } else {
                RecordInlineState(title: waitingForConnection ? String(localized: "等待手表连接") : String(localized: "等待手表采样"),
                                  systemImage: waitingForConnection ? "applewatch" : "waveform.path")
                    .accessibilityIdentifier("live-waveform-empty")
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(isRecap ? String(localized: "末段运动波形") : String(localized: "运动波形"))
                .font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
            if !isRecap, let latest = motion.frames.last {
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

    private func channelMenu(_ channels: [WorkoutSensorChannel], selected: WorkoutSensorChannel) -> some View {
        Menu {
            Picker(String(localized: "传感器"), selection: Binding(get: { selected }, set: { channel = $0 })) {
                ForEach(channels) { value in Text(value.title).tag(value) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selected.title)
                    .contentTransition(.opacity)
                    .animation(RecordMotion.press(reduced: reduceMotion), value: selected)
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

    private func signalSummary(_ channel: WorkoutSensorChannel, trace: LiveWaveformPlot.Trace, latest: Double) -> some View {
        let color = traceColors[channel == .rotation ? 1 : 0]
        return VStack(alignment: .leading, spacing: 5) {
            Text(channel.title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            if let value = trace.points.last?.values.x {
                RecordNumberText(value: value.formatted(.number.precision(.fractionLength(2))) + " " + channel.unit,
                                 numberFont: Studio.Fonts.rowMetric, unitFont: Studio.Fonts.axis)
                    .foregroundStyle(Studio.accent)
            }
            plot(trace, latest: latest, minimumRange: channel.minimumPlotRange, colors: [color])
                .frame(height: 28)
                .accessibilityHidden(true)
        }
        .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
    }

    private func plot(_ trace: LiveWaveformPlot.Trace, latest: Double, minimumRange: Double, colors: [Color], axisUnit: String? = nil) -> some View {
        let primary = axisUnit != nil
        let markers = primary ? motion.markers : []
        let range = max(minimumRange, trace.peak)
        let scale = primary ? ceil(range) : range
        let start = latest - PhoneLiveMotion.window
        return Canvas { context, size in
            let area = waveformBounds(in: size, primary: primary, axisWidth: axisWidth, axisHeight: axisHeight)
            func x(_ time: Double) -> CGFloat { area.minX + area.width * (time - start) / PhoneLiveMotion.window }
            for axis in colors.indices {
                var previous: Double?
                let line = Path { path in
                    for point in trace.points {
                        let value = point.values[axis]
                        let fraction = primary ? (1 - value / scale) / 2 : 1 - value / scale
                        let p = CGPoint(x: x(point.time), y: area.minY + area.height * fraction)
                        if let previous, point.time - previous < 0.24 { path.addLine(to: p) }
                        else { path.move(to: p) }
                        previous = point.time
                    }
                }
                context.stroke(line, with: .color(colors[axis]), style: StrokeStyle(lineWidth: primary ? 1.35 : 1.1, lineCap: .round, lineJoin: .round))
            }
            guard primary else { return }
            for marker in markers where (start...latest).contains(marker.time) {
                let x = x(marker.time)
                let rule = Path { path in
                    path.move(to: CGPoint(x: x, y: area.minY))
                    path.addLine(to: CGPoint(x: x, y: area.maxY))
                }
                context.stroke(rule, with: .color(Studio.accent.opacity(0.52)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                let marker = Path { path in
                    path.move(to: CGPoint(x: x, y: area.minY - 3))
                    path.addLine(to: CGPoint(x: x + 3, y: area.minY))
                    path.addLine(to: CGPoint(x: x, y: area.minY + 3))
                    path.addLine(to: CGPoint(x: x - 3, y: area.minY))
                    path.closeSubpath()
                }
                context.fill(marker, with: .color(Studio.accent))
            }
        }
        .background {
            if let axisUnit {
                WaveformAxes(scale: scale, unit: axisUnit, axisWidth: axisWidth, axisHeight: axisHeight)
                    .equatable()
                    .accessibilityHidden(true)
            }
        }
        .clipped()
    }
}

private func waveformBounds(in size: CGSize, primary: Bool, axisWidth: CGFloat, axisHeight: CGFloat) -> CGRect {
    let left = primary ? min(axisWidth, size.width / 4) : 0
    let top: CGFloat = primary ? 7 : 1
    return CGRect(x: left, y: top, width: max(0, size.width - left - (primary ? 3 : 0)),
                  height: max(1, size.height - top - (primary ? axisHeight : 1)))
}

// Keep the grid and its text independent of the incoming samples.
private struct WaveformAxes: View, Equatable {
    let scale: Double
    let unit: String
    let axisWidth: CGFloat
    let axisHeight: CGFloat

    var body: some View {
        Canvas { context, size in
            let area = waveformBounds(in: size, primary: true, axisWidth: axisWidth, axisHeight: axisHeight)
            var grid = Path()
            for index in 0...4 {
                let fraction = Double(index) / 4
                let y = area.minY + area.height * fraction
                grid.move(to: CGPoint(x: area.minX, y: y))
                grid.addLine(to: CGPoint(x: area.maxX, y: y))
                if index.isMultiple(of: 2) {
                    let x = area.minX + area.width * fraction
                    grid.move(to: CGPoint(x: x, y: area.minY))
                    grid.addLine(to: CGPoint(x: x, y: area.maxY))
                }
                let tick = scale * (1 - 2 * fraction)
                let label = tick.formatted(.number.precision(.fractionLength(0...1))) + (tick == 0 || unit.isEmpty ? "" : " " + unit)
                context.draw(Text(label).font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                             at: CGPoint(x: area.minX - 5, y: y), anchor: .trailing)
            }
            context.stroke(grid, with: .color(Studio.line), lineWidth: Studio.hairline)
            for (label, offset, anchor) in [("−20 s", 0.0, UnitPoint.leading), ("−10 s", 0.5, .center), ("0 s", 1.0, .trailing)] {
                context.draw(Text(label).font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                             at: CGPoint(x: area.minX + area.width * offset, y: size.height - axisHeight * 0.31), anchor: anchor)
            }
        }
    }
}
#endif
