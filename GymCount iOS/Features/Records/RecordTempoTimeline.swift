import SwiftUI

struct RecordTempoTimeline: View {
    let tempo: RepTempo?
    @State private var compact = false
    var sets: [WorkoutReport.SetRecord] = []
    var selection: Binding<UUID?> = .constant(nil)
    @Environment(\.dynamicTypeSize) private var typeSize
    private var selectedIndex: Int { sets.firstIndex { $0.id == selection.wrappedValue } ?? 0 }
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            header
            if let tempo {
                if let reference = tempo.reference {
                    let changes = tempo.changes
                    metric(tempo.measure, reference)
                    RepTempoPlot(tempo: tempo, initialIndex: changes.last?.indices.lowerBound,
                                 height: compact ? 118 : 152)
                        .id(sets.isEmpty ? nil : sets[selectedIndex].id)
                        .padding(.vertical, compact ? 3 : 5)
                    Text(tempo.summary(changes))
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("tempo-summary")
                } else {
                    // One or two known durations cannot establish a pace.
                    Text(tempo.measure.title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    ForEach(tempo.seconds.indices.filter { tempo.seconds[$0] != nil }, id: \.self) { i in
                        LabeledContent(String(localized: "第 \(i + 1) 次"), value: tempo.seconds[i].map(tempoSeconds) ?? "—")
                            .font(Studio.Fonts.body).monospacedDigit()
                    }
                }
            } else {
                Text(String(localized: "暂无逐次计时")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }
            if sets.count > 1 { setPicker }
        }
        .foregroundStyle(Studio.ink)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Studio.line, lineWidth: Studio.hairline))
        .onGeometryChange(for: Bool.self) { $0.size.width < 360 } action: { compact = $0 }
    }

    private var header: some View {
        let stacked = typeSize >= .xxLarge
        return (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())) {
            Text(String(localized: "动作节奏")).font(.title2.bold())
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("rep-tempo")
            if !stacked { Spacer(minLength: 4) }
            if !sets.isEmpty {
                let mixed = sets.contains { $0.exercise != sets[selectedIndex].exercise }
                Text(setTitle(selectedIndex, mixed: mixed))
                    .font(.subheadline.weight(.medium)).foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tempo-current-set")
            }
        }
    }

    private var setPicker: some View {
        let current = selectedIndex
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(sets.indices, id: \.self) { i in
                        let set = sets[i]
                        let selected = i == current
                        Button {
                            selection.wrappedValue = set.id
                        } label: {
                            Text(setTitle(i, mixed: false))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? Studio.onAccent : Studio.ink)
                                .padding(.horizontal, 15)
                                .frame(minHeight: 36)
                                .background(selected ? Studio.accent : Studio.ink.opacity(0.055), in: Capsule())
                                .frame(minHeight: Studio.controlHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RecordPressStyle())
                        .accessibilityLabel(setTitle(i, mixed: true))
                        .accessibilityValue(String(localized: "\(set.totalReps) 次"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("tempo-set-\(i + 1)")
                        .id(set.id)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("tempo-set-picker")
            .onChange(of: sets[current].id, initial: true) { old, new in
                withAnimation(old == new ? nil : RecordMotion.animation(reduced: reducedMotion)) {
                    proxy.scrollTo(new, anchor: .center)
                }
            }
        }
    }

    private func setTitle(_ index: Int, mixed: Bool) -> String {
        let exercise = sets[index].exercise
        return !mixed
            ? String(localized: "第 \(index + 1) 组")
            : String(localized: "\(exercise.recordName) · 第 \(index + 1) 组")
    }

    private func metric(_ measure: RepTempo.Measure, _ time: TimeInterval) -> some View {
        let label = Text(measure.medianTitle).font(.subheadline).foregroundStyle(Studio.muted)
        let value = RecordNumberText(value: tempoSeconds(time), numberFont: .title3.bold(), unitFont: .subheadline.weight(.semibold))
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { label; value }.fixedSize()
            VStack(alignment: .leading, spacing: 3) { label; value }
        }.accessibilityElement(children: .combine)
    }

}

private func tempoSeconds(_ value: Double) -> String {
    let number = value.formatted(.number.precision(.fractionLength(1...2)))
    return String(localized: "\(number) 秒")
}

private extension RepTempo {
    func summary(_ changes: [Change]) -> AttributedString {
        guard !changes.isEmpty else { return AttributedString(String(localized: "本组节奏稳定")) }
        let parts: [String]
        let paces: [Pace]
        if changes.count <= 2 {
            paces = changes.map(\.pace)
            parts = changes.map { change in
                let fast = change.pace == .fast
                let first = change.indices.lowerBound + 1
                let last = change.indices.upperBound
                if first == last {
                    return fast ? String(localized: "第 \(first) 次偏快") : String(localized: "第 \(first) 次偏慢")
                }
                if last == seconds.count && first > 1 {
                    return fast ? String(localized: "第 \(first) 次起加快") : String(localized: "第 \(first) 次起放慢")
                }
                if first + 1 == last {
                    return fast ? String(localized: "第 \(first)、\(last) 次加快") : String(localized: "第 \(first)、\(last) 次放慢")
                }
                return fast ? String(localized: "第 \(first)–\(last) 次偏快") : String(localized: "第 \(first)–\(last) 次偏慢")
            }
        } else {
            let fast = changes.filter { $0.pace == .fast }.reduce(0) { $0 + $1.indices.count }
            let slow = changes.filter { $0.pace == .slow }.reduce(0) { $0 + $1.indices.count }
            paces = [fast > 0 ? Pace.fast : nil, slow > 0 ? Pace.slow : nil].compactMap { $0 }
            parts = [fast > 0 ? String(localized: "\(fast) 次偏快") : nil,
                     slow > 0 ? String(localized: "\(slow) 次偏慢") : nil].compactMap { $0 }
        }
        let sentence = parts.count == 2 ? String(localized: "\(parts[0])，\(parts[1])") : parts[0]
        var result = AttributedString(sentence)
        for (part, pace) in zip(parts, paces) {
            if let range = result.range(of: part) {
                result[range].foregroundColor = pace == .fast
                    ? Studio.adaptive(0xAE510C, 0xFFAB63) : Studio.adaptive(0x2264AF, 0x91BCFF)
            }
        }
        return result
    }
}

private extension RepTempo.Measure {
    var medianTitle: String {
        switch self {
        case .lift: String(localized: "本组上举中位用时")
        case .movement: String(localized: "本组动作中位用时")
        case .interval: String(localized: "完成间隔中位数")
        }
    }

    var title: String {
        switch self {
        case .lift: String(localized: "上举用时")
        case .movement: String(localized: "动作时长")
        case .interval: String(localized: "完成间隔")
        }
    }
}

private extension RepTempo.Pace {
    var title: String {
        switch self {
        case .fast: String(localized: "偏快")
        case .steady: String(localized: "稳定")
        case .slow: String(localized: "偏慢")
        }
    }
    var color: Color {
        switch self {
        case .fast: Studio.adaptive(0xDA741D, 0xFFAB63)
        case .steady: Studio.adaptive(0x269957, 0x65CEAD)
        case .slow: Studio.adaptive(0x427FC5, 0x91BCFF)
        }
    }
}

private struct RepTempoPlot: View {
    let tempo: RepTempo
    let initialIndex: Int?
    let height: CGFloat
    @State private var inspected: Int?
    @State private var page = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var calloutWidth: CGFloat = 108
    @ScaledMetric(relativeTo: .caption) private var calloutHeight: CGFloat = 30

    // Keep individual dots inspectable even on very long sets.
    private var pageCount: Int { (tempo.seconds.count + 17) / 18 }
    private var visible: Range<Int> {
        let n = tempo.seconds.count, current = min(page, pageCount - 1)
        return (current * n / pageCount)..<((current + 1) * n / pageCount)
    }
    private var focus: Int? {
        guard let i = inspected ?? initialIndex, visible.contains(i), tempo.seconds[i] != nil else { return nil }
        return i
    }

    var body: some View {
        VStack(spacing: 4) {
            if pageCount > 1 {
                HStack {
                    pageButton(-1)
                    Text("\(visible.lowerBound + 1)–\(visible.upperBound) / \(tempo.seconds.count)")
                        .font(Studio.Fonts.control.monospacedDigit())
                    pageButton(1)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 0) {
                    axisLabel(.fast)
                    Spacer()
                    axisLabel(.steady)
                    Spacer()
                    axisLabel(.slow)
                }.frame(height: height).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                GeometryReader { proxy in
                    let layout = PlotLayout(width: proxy.size.width, range: visible, height: height)
                    Canvas { context, _ in draw(&context, layout) }
                        .overlay(alignment: .topLeading) {
                            if let focus, let point = layout.point(focus, tempo) {
                                callout(focus, at: point, layout: layout)
                            }
                        }
                        .overlay {
                            TempoInspection { x in inspected = layout.index(at: x) }
                        }
                }
            }
            .frame(height: height + 24)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tempo.measure.title)
            .accessibilityValue(focus.map(description) ?? String(localized: "动作节奏"))
            .accessibilityIdentifier("tempo-plot")
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 1 : -1
                let origin = focus ?? (step == 1 ? visible.lowerBound - 1 : visible.upperBound)
                var next = origin + step
                while visible.contains(next) {
                    if tempo.seconds[next] != nil { inspected = next; break }
                    next += step
                }
            }
            if typeSize.isAccessibilitySize, let focus {
                Text(description(focus)).font(Studio.Fonts.body)
            }
        }
        .onChange(of: tempo.seconds) { _, _ in inspected = nil; page = 0 }
    }

    private func description(_ index: Int) -> String {
        let label = String(localized: "第 \(index + 1) 次")
        return [label, tempo.seconds[index].map(tempoSeconds), tempo.pace(at: index)?.title]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func pageButton(_ step: Int) -> some View {
        Button {
            page += step
            inspected = nil
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
        }.buttonStyle(.plain)
            .accessibilityLabel(step < 0 ? String(localized: "上一页") : String(localized: "下一页"))
            .disabled(!(0..<pageCount).contains(page + step))
    }

    private func axisLabel(_ pace: RepTempo.Pace) -> some View {
        Text(pace.title).font(.subheadline.weight(.semibold))
            .foregroundStyle(pace.color).frame(height: 34)
    }

    private func callout(_ i: Int, at point: CGPoint, layout: PlotLayout) -> some View {
        let w = min(layout.width, min(168, calloutWidth))
        let h = min(44, calloutHeight)
        let x = max(w / 2, min(layout.width - w / 2, point.x))
        // Prefer the opposite lane, shifting along the guide to clear nearby dots.
        let high = height * 0.22
        let low = height - high
        let positions = point.y >= height / 2 ? [high, low] : [low, high]
        let candidates = positions + [h / 2 + 2, height - h / 2 - 2, 0.32 * height, 0.68 * height]
        let y = candidates.first { center in
            guard abs(center - point.y) > h / 2 + 15 else { return false }
            let box = CGRect(x: x - w / 2, y: center - h / 2, width: w, height: h).insetBy(dx: -7, dy: -7)
            return !layout.range.contains { index in
                guard let p = layout.point(index, tempo) else { return false }
                return box.contains(p)
            }
        } ?? positions[0]
        let above = y < point.y
        let label = String(localized: "第 \(i + 1) 次")
        let time = tempo.seconds[i].map(tempoSeconds) ?? "—"
        return ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: point.x, y: y))
                path.addLine(to: CGPoint(x: point.x, y: point.y + (above ? -7 : 7)))
            }.stroke(Studio.ink.opacity(0.4), lineWidth: 0.8)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Studio.surface)
                Rectangle().fill(Studio.surface).frame(width: 9, height: 9)
                    .rotationEffect(.degrees(45))
                    .offset(x: point.x - x, y: above ? h / 2 - 1 : 1 - h / 2)
                Text("\(label) · \(time)").font(.footnote.weight(.medium).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 6)
            }.frame(width: w, height: h)
                .compositingGroup().shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                .position(x: x, y: y)
        }.allowsHitTesting(false)
    }

    private struct PlotLayout {
        let width: CGFloat
        let range: Range<Int>
        let height: CGFloat
        var spacing: CGFloat { max(1, width - 30) / CGFloat(max(1, range.count - 1)) }
        func x(_ i: Int) -> CGFloat { 15 + CGFloat(i - range.lowerBound) * spacing }
        func index(at x: CGFloat) -> Int {
            min(range.upperBound - 1, max(range.lowerBound, range.lowerBound + Int(((x - 15) / spacing).rounded())))
        }
        func point(_ i: Int, _ tempo: RepTempo) -> CGPoint? {
            tempo.plotPosition(at: i).map { CGPoint(x: x(i), y: $0 * height) }
        }
    }

    private func draw(_ context: inout GraphicsContext, _ layout: PlotLayout) {
        let h = height, w = layout.width
        let band = CGRect(x: 0, y: h * 0.38, width: w, height: h * 0.24)
        context.fill(Path(band), with: .color(RepTempo.Pace.steady.color.opacity(0.09)))
        var midline = Path()
        midline.move(to: CGPoint(x: 0, y: h / 2))
        midline.addLine(to: CGPoint(x: w, y: h / 2))
        context.stroke(midline, with: .color(Studio.muted.opacity(0.55)), style: StrokeStyle(lineWidth: 0.8, dash: [6, 5]))
        var axes = Path()
        axes.move(to: .zero)
        axes.addLine(to: CGPoint(x: 0, y: h))
        axes.addLine(to: CGPoint(x: w, y: h))
        let labelWidth = CGFloat(String(layout.range.upperBound).count * 7 + 10)
        let step = max(1, Int(ceil(labelWidth / layout.spacing)))
        for i in layout.range {
            let x = layout.x(i)
            if (i - layout.range.lowerBound).isMultiple(of: step) {
                axes.move(to: CGPoint(x: x, y: h))
                axes.addLine(to: CGPoint(x: x, y: h + 5))
                context.draw(Text(verbatim: String(i + 1)).font(.system(size: 13)).foregroundColor(Studio.muted),
                             at: CGPoint(x: x, y: h + 15))
            }
            guard i > layout.range.lowerBound, let a = layout.point(i - 1, tempo), let b = layout.point(i, tempo),
                  let from = tempo.pace(at: i - 1), let to = tempo.pace(at: i) else { continue }
            var curve = Path()
            curve.move(to: a)
            let dx = layout.spacing * 0.4
            curve.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y), control2: CGPoint(x: b.x - dx, y: b.y))
            let shading = GraphicsContext.Shading.linearGradient(Gradient(colors: [from.color, to.color]),
                                                                  startPoint: a, endPoint: b)
            context.stroke(curve, with: shading, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
        context.stroke(axes, with: .color(Studio.muted.opacity(0.4)), lineWidth: 0.7)
        for i in layout.range {
            guard let p = layout.point(i, tempo), let pace = tempo.pace(at: i) else { continue }
            let radius = min(layout.spacing * 0.4, focus == i ? 6.5 : 5)
            let dot = Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
            context.fill(dot, with: .color(pace.color))
            context.stroke(dot, with: .color(Studio.surface), lineWidth: 1.25)
            if i == focus {
                context.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(Studio.surface))
            }
        }
    }
}

// Let the surrounding list take vertical drags before a scrub is recognized.
private struct TempoInspection: UIViewRepresentable {
    let inspect: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let action = #selector(Coordinator.selectPoint(_:))
        let pan = UIPanGestureRecognizer(target: coordinator, action: action)
        pan.maximumNumberOfTouches = 1
        pan.delegate = coordinator
        let tap = UITapGestureRecognizer(target: coordinator, action: action)
        tap.require(toFail: pan)
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.inspect = inspect }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var inspect: ((CGFloat) -> Void)?

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        @objc func selectPoint(_ gesture: UIGestureRecognizer) {
            guard gesture.state != .cancelled else { return }
            inspect?(gesture.location(in: gesture.view).x)
        }
    }
}
