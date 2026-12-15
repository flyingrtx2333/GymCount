import SwiftUI

// MARK: - 重量调节行（合并式）

struct WeightRow: View {
    let label: String
    let value: Double?
    let step: Double
    var minValue: Double = 0
    var maxValue: Double = WorkoutWeight.range.upperBound
    let onSave: (Double) -> Void

    @State private var editing = false

    var body: some View {
        Button { editing = true } label: {
            HStack(spacing: 4) {
                Text(label).font(GymStyle.body)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                Text(value.map { formatValue($0) + String(localized: " 公斤") } ?? String(localized: "未设置"))
                    .font(GymStyle.caption).foregroundStyle(GymStyle.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .monospacedDigit().fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.right")
                    .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $editing) {
            WeightInputView(title: label, value: value, minimum: minValue, maximum: maxValue, step: step, onSave: onSave)
        }
    }

    private func formatValue(_ v: Double) -> String {
        v.formatted(.number.grouping(.never).precision(.significantDigits(1...15)))
    }
}
