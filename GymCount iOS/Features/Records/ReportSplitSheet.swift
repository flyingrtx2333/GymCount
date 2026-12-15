import SwiftUI

struct ReportSplitSheet: View {
    let set: WorkoutReport.SetRecord
    var save: (Int) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var position = 1
    @State private var failed = false

    var body: some View {
        RecordCompactDialog(title: reportText("Split set"), symbol: "rectangle.split.2x1",
                            identifier: "report-split-dialog") {
            ViewThatFits(in: .horizontal) {
                preview.fixedSize(horizontal: true, vertical: false)
                preview
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("report-split-preview")
            Stepper(String(localized: "拆分位置"), value: $position, in: 1...(set.totalReps - 1))
                .font(Studio.Fonts.body)
                .accessibilityValue(position.formatted())
                .accessibilityIdentifier("report-split-position")
            if failed {
                Text(reportText("Could not save grouping")).font(Studio.Fonts.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer(minLength: 0)
                Button(String(localized: "保存")) {
                    if save(position) { dismiss() } else { failed = true }
                }
                .buttonStyle(StudioPrimaryButton())
                .accessibilityIdentifier("report-split-save")
            }
        }
    }

    private var preview: some View {
        Text("\(String(localized: "\(set.totalReps) 次")) → \(position) + \(set.totalReps - position)")
            .font(Studio.Fonts.metric)
            .monospacedDigit()
            .foregroundStyle(Studio.accent)
            .fixedSize(horizontal: false, vertical: true)
    }
}
