import SwiftUI

struct SessionHeatBins {
    enum Measure { case movement, completions }
    let measure: Measure
    let duration: Double
    let values: [Double]
    var width: Double { duration / Double(values.count) }

    init?(report: WorkoutReport) {
        let reps = report.sets.flatMap(\.repetitions)
        guard !reps.isEmpty, report.duration.isFinite, report.duration > 0 else { return nil }
        let origin = report.startedAt
        let spans = reps.compactMap { rep -> Range<Double>? in
            guard let start = rep.startedAt, start < rep.completedAt else { return nil }
            return start.timeIntervalSince(origin)..<rep.completedAt.timeIntervalSince(origin)
        }
        if spans.count < reps.count {
            guard let density = Self(duration: report.duration, completions: reps.map { $0.completedAt.timeIntervalSince(origin) }) else { return nil }
            self = density
            return
        }
        measure = .movement
        duration = report.duration
        var bins = Self.emptyBins(duration: duration)
        let width = duration / Double(bins.count)
        // Overlapping detections contribute only once to elapsed movement time.
        let pauses = report.pauses.sorted { $0.startedAt < $1.startedAt }
        var pauseIndex = 0
        func addMovement(from start: Double, to end: Double) {
            guard end > start else { return }
            let first = min(Int(start / width), bins.count - 1)
            let last = min(Int(end / width), bins.count - 1)
            for index in first...last {
                let left = max(start, Double(index) * width)
                let right = min(end, Double(index + 1) * width)
                bins[index] += max(0, right - left)
            }
        }
        var coveredUntil = 0.0
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            var start = max(coveredUntil, span.lowerBound)
            let end = min(duration, span.upperBound)
            guard end > start else { continue }
            while pauseIndex < pauses.count {
                let pause = pauses[pauseIndex]
                let pauseStart = pause.startedAt.timeIntervalSince(origin)
                guard pauseStart < end else { break }
                addMovement(from: start, to: min(end, pauseStart))
                let pauseEnd = pause.endedAt.timeIntervalSince(origin)
                start = max(start, pauseEnd)
                if pauseEnd > end { break }
                pauseIndex += 1
            }
            addMovement(from: start, to: end)
            coveredUntil = end
        }
        values = bins
    }

    init?(duration: Double, completions: [Double]) {
        guard duration.isFinite, duration > 0, !completions.isEmpty else { return nil }
        self.duration = duration
        measure = .completions
        var bins = Self.emptyBins(duration: duration)
        for time in completions where time.isFinite && (0...duration).contains(time) {
            let index = min(Int(time / duration * Double(bins.count)), bins.count - 1)
            bins[index] += 1
        }
        guard bins.contains(where: { $0 > 0 }) else { return nil }
        values = bins
    }

    private static func emptyBins(duration: Double) -> [Double] {
        Array(repeating: 0, count: Int(min(30, max(1, ceil(duration)))))
    }
}

struct RecordSessionHeatmap: View {
    let bins: SessionHeatBins
    @State private var selection: Int?

    private var selected: Int? { selection.flatMap { bins.values.indices.contains($0) ? $0 : nil } }
    private var title: String {
        bins.measure == .movement ? String(localized: "训练节奏") : String(localized: "计数密度")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack { heading; Spacer(minLength: 8); legend }.fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) { heading; legend }
            }
            GeometryReader { proxy in
                let stride = proxy.size.width / CGFloat(bins.values.count)
                let maximum = bins.measure == .movement ? bins.width : (bins.values.max() ?? 1)
                Canvas { context, size in
                    for (i, value) in bins.values.enumerated() {
                        let gap = min(2, stride * 0.15)
                        let rect = CGRect(x: CGFloat(i) * stride + gap / 2, y: 7, width: stride - gap, height: size.height - 14)
                        let path = Path(roundedRect: rect, cornerRadius: 2)
                        context.fill(path, with: .color(value == 0 ? Studio.line : Studio.accent.opacity(0.24 + 0.76 * min(1, value / maximum))))
                        if selected == i { context.stroke(path, with: .color(Studio.ink), lineWidth: 1.5) }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    let i = max(0, min(Int(location.x / max(stride, 0.001)), bins.values.count - 1))
                    selection = selected == i ? nil : i
                }
            }.frame(height: Studio.controlHeight)
            HStack {
                Text(verbatim: RecordTrendMetric.clock(0))
                Spacer()
                if let selected { Text(verbatim: detail(selected)).foregroundStyle(Studio.ink); Spacer() }
                Text(verbatim: RecordTrendMetric.clock(bins.duration))
            }.font(Studio.Fonts.axis).foregroundStyle(Studio.muted).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detail(selected ?? 0))
        .accessibilityAdjustableAction { action in
            switch action {
            case .increment: selection = min((selected ?? 0) + 1, bins.values.count - 1)
            case .decrement: selection = max((selected ?? 0) - 1, 0)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("record-session-heatmap")
    }

    private var heading: some View { Text(title).font(Studio.Fonts.section) }
    private var legend: some View {
        HStack(spacing: 4) {
            Text(bins.measure == .movement ? String(localized: "休息") : String(localized: "稀疏"))
            ForEach(0..<4) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i == 0 ? Studio.line : Studio.accent.opacity(Double(i) / 3))
                    .frame(width: 7, height: 7)
            }
            Text(bins.measure == .movement ? String(localized: "运动") : String(localized: "密集"))
        }.font(Studio.Fonts.axis).foregroundStyle(Studio.muted).fixedSize()
    }
    private func detail(_ index: Int) -> String {
        let range = RecordTrendMetric.clock(Double(index) * bins.width) + "–" + RecordTrendMetric.clock(Double(index + 1) * bins.width)
        let value = bins.values[index]
        let metric = bins.measure == .movement
            ? String(localized: "运动 \(min(1, value / bins.width).formatted(.percent.precision(.fractionLength(0))))")
            : String(localized: "\(Int(value)) 次")
        return range + " · " + metric
    }
}
