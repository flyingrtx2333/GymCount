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
    @State private var channel = WorkoutSensorChannel.acceleration

    private let traceColors = [Studio.accent, Studio.adaptive(0x207B70, 0x67C7B1), Studio.adaptive(0x4F64A1, 0x9BAEFF)]

    private var available: [WorkoutSensorChannel] {
        WorkoutSensorChannel.allCases.filter { channel in motion.frames.contains { channel.values(in: $0) != nil } }
    }

    private var selectedChannel: WorkoutSensorChannel {
        available.contains(channel) ? channel : .acceleration
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            if let latest = motion.frames.last {
                let selected = selectedChannel
                let values = points(for: selected)
                HStack(spacing: 12) {
                    ForEach(Array(zip(selected.axes, traceColors)), id: \.0) { name, color in
                        Label(name, systemImage: "circle.fill").font(Studio.Fonts.axis)
                            .foregroundStyle(color)
                    }
                    Spacer(minLength: 0)
                    Text(selected.unit).font(Studio.Fonts.axis).foregroundStyle(Studio.muted)
                }
                plot(values, latest: latest.time, minimumRange: selected.minimumPlotRange, colors: traceColors, primary: true)
                    .containerRelativeFrame(.vertical) { height, _ in min(185, max(116, height * 0.24)) }
                    .accessibilityLabel(selected.title)
                    .accessibilityIdentifier("live-waveform-plot")
                Divider().overlay(Studio.line)
                let summaries = [WorkoutSensorChannel.userAcceleration, .rotation].filter(available.contains)
                if !summaries.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            ForEach(summaries) { channel in signalSummary(channel, latest: latest.time) }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(summaries) { channel in signalSummary(channel, latest: latest.time) }
                        }
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path").font(.title2.weight(.light))
                    Text(String(localized: "等待手表采样")).font(Studio.Fonts.caption)
                }
                .foregroundStyle(Studio.muted)
                .frame(maxWidth: .infinity, minHeight: 140)
                .accessibilityIdentifier("live-waveform-empty")
            }
        }
        .padding(14)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(String(localized: "运动波形")).font(Studio.Fonts.section)
            if let latest = motion.frames.last {
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    let recent = streaming && abs(clock.date.timeIntervalSince1970 - latest.time) < 2.5
                    Label(recent ? String(localized: "实时 · 近 20 秒") : String(localized: "最近采样"),
                          systemImage: recent ? "dot.radiowaves.left.and.right" : "clock")
                        .font(Studio.Fonts.axis).foregroundStyle(recent ? Studio.accent : Studio.muted)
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
            RecordFilterLabel(title: selectedChannel.title)
        }
        .accessibilityIdentifier("live-waveform-channel")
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
        return VStack(alignment: .leading, spacing: 4) {
            Text(channel.title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            if let value = values.last?.values.first {
                Text(value.formatted(.number.precision(.fractionLength(2))) + " " + channel.unit)
                    .font(Studio.Fonts.section.monospacedDigit())
            }
            plot(values, latest: latest, minimumRange: channel.minimumPlotRange, colors: [Studio.accent], primary: false)
                .frame(height: 38)
                .accessibilityHidden(true)
        }
        .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
    }

    private func plot(_ points: [Point], latest: Double, minimumRange: Double, colors: [Color], primary: Bool) -> some View {
        let markers = primary ? motion.markers : []
        let maximum = points.lazy.flatMap(\.values).map(abs).max() ?? 0
        let scale = max(minimumRange, maximum)
        let start = latest - PhoneLiveMotion.window
        return Canvas { context, size in
            let left: CGFloat = primary ? 35 : 0
            let right = size.width - (primary ? 3 : 0)
            let top: CGFloat = primary ? 12 : 1
            let bottom = max(top + 1, size.height - (primary ? 19 : 1))
            let grid = Path { path in
                for fraction in [0.0, 0.5, 1.0] {
                    let y = top + (bottom - top) * fraction
                    path.move(to: CGPoint(x: left, y: y))
                    path.addLine(to: CGPoint(x: right, y: y))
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
                context.stroke(trace, with: .color(colors[axis]), lineWidth: primary ? 1.25 : 1)
            }
            guard primary else { return }
            for (tick, y) in [(scale, top), (0, (top + bottom) / 2), (-scale, bottom)] {
                context.draw(Text(tick.formatted(.number.precision(.fractionLength(0...1))))
                    .font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                    at: CGPoint(x: left - 5, y: y), anchor: .trailing)
            }
            for marker in markers where (start...latest).contains(marker.time) {
                let x = x(marker.time)
                let rule = Path { path in
                    path.move(to: CGPoint(x: x, y: top))
                    path.addLine(to: CGPoint(x: x, y: bottom))
                }
                context.stroke(rule, with: .color(Studio.accent.opacity(0.52)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                context.fill(Path(ellipseIn: CGRect(x: x - 2, y: top - 3, width: 4, height: 4)), with: .color(Studio.accent))
            }
            for (label, offset, anchor) in [("−20 s", 0.0, UnitPoint.leading), ("−10 s", 0.5, .center), ("0 s", 1.0, .trailing)] {
                context.draw(Text(label).font(Studio.Fonts.axis).foregroundStyle(Studio.muted),
                             at: CGPoint(x: left + (right - left) * offset, y: size.height - 6), anchor: anchor)
            }
        }
        .clipped()
    }
}
#endif
