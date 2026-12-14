import SwiftUI

// These are view coordinates only. Set membership and timestamps always come
// from the displayed report, including the phone's split/merge corrections.
struct RecordSetRegion: Identifiable {
    let id: UUID
    let number: Int
    let firstCompletion: Double
    let lastCompletion: Double

    var title: String {
        String(format: NSLocalizedString("Set %ld", tableName: "WholeWorkout", comment: ""), number)
    }

    func intersects(_ range: ClosedRange<Double>) -> Bool {
        lastCompletion >= range.lowerBound && firstCompletion <= range.upperBound
    }

    static func make(sets: [WorkoutReport.SetRecord], origin: Date,
                     exercise: ExerciseType? = nil) -> [Self] {
        sets.enumerated().compactMap { index, set in
            guard exercise == nil || set.exercise == exercise,
                  let first = set.repetitions.first?.completedAt,
                  let last = set.repetitions.last?.completedAt else { return nil }
            return Self(id: set.id, number: index + 1,
                        firstCompletion: first.timeIntervalSince(origin),
                        lastCompletion: last.timeIntervalSince(origin))
        }
    }
}

// Pure drawing: the plot geometry is never written into view state. The label
// band has its own space above the data, but shares the same shaded interval.
struct RecordSetRegionBackdrop: View {
    let regions: [RecordSetRegion]
    let visible: ClosedRange<Double>
    let plotFrame: CGRect
    let labelHeight: CGFloat

    private var displayed: [RecordSetRegion] { regions.filter { $0.intersects(visible) } }
    private func position(_ time: Double) -> CGFloat {
        plotFrame.minX + (time - visible.lowerBound) / (visible.upperBound - visible.lowerBound) * plotFrame.width
    }

    var body: some View {
        let displayed = self.displayed
        ZStack(alignment: .topLeading) {
            ForEach(displayed) { region in
                let left = position(max(visible.lowerBound, region.firstCompletion))
                let right = position(min(visible.upperBound, region.lastCompletion))
                let width = max(0, right - left)
                Rectangle().fill(Studio.accent.opacity(region.number.isMultiple(of: 2) ? 0.10 : 0.065))
                    .frame(width: width, height: plotFrame.height + labelHeight)
                    .position(x: (left + right) / 2, y: plotFrame.midY - labelHeight / 2)
                // Never enlarge a one-rep set into an invented time interval.
                // Narrow labels disappear in the overview and return on zoom.
                // A one-point set has no band width: its label sits immediately
                // beside that boundary only when no other labels can collide.
                if region.firstCompletion == region.lastCompletion, displayed.count == 1 {
                    let toRight = left <= plotFrame.midX
                    let labelWidth = max(0, (toRight ? plotFrame.maxX - left : left - plotFrame.minX) - 8)
                    ViewThatFits(in: .horizontal) {
                        Text(region.title).font(Studio.Fonts.axis).foregroundStyle(Studio.accent).fixedSize()
                        Color.clear
                    }
                    .frame(width: labelWidth, height: labelHeight, alignment: toRight ? .leading : .trailing)
                    .position(x: left + (toRight ? 1 : -1) * (labelWidth / 2 + 4),
                              y: plotFrame.minY - labelHeight / 2)
                } else {
                    ViewThatFits(in: .horizontal) {
                        Text(region.title).font(Studio.Fonts.axis).foregroundStyle(Studio.accent).fixedSize()
                        Color.clear
                    }
                    .frame(width: max(0, width - 8), height: labelHeight)
                    .position(x: (left + right) / 2, y: plotFrame.minY - labelHeight / 2)
                }
            }
            // Equal first/last points, including adjacent sets sharing a
            // completion timestamp, contribute one crisp boundary, not a stack.
            Path { path in
                let boundaries = Set(displayed.flatMap { [$0.firstCompletion, $0.lastCompletion] })
                for time in boundaries where visible.contains(time) {
                    let x = position(time)
                    path.move(to: CGPoint(x: x, y: plotFrame.minY - labelHeight))
                    path.addLine(to: CGPoint(x: x, y: plotFrame.maxY))
                }
            }.stroke(Studio.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
