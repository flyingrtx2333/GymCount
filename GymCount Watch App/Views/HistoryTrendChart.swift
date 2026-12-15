import SwiftUI

import Charts

struct HistoryTrendChart: View {
    let points: [HistoryTrendPoint]

    var body: some View {
        if points.allSatisfy({ $0.reps == 0 }) {
            HStack(spacing: 4) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 13))
                    .foregroundStyle(GymStyle.muted.opacity(0.45))
                Text(NSLocalizedString("noData", comment: "暂无数据"))
                    .font(.system(size: 10))
                    .foregroundStyle(GymStyle.muted.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Chart(points) { point in
                BarMark(x: .value("Period", point.label), y: .value("Reps", point.reps), width: .ratio(0.65))
                    .foregroundStyle(point.isSelected ? GymStyle.accent : GymStyle.accent.opacity(0.55))
                    .cornerRadius(3)
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: points.enumerated().compactMap { index, point in
                    index == 0 || index == points.count - 1 || index == points.count / 2 ? point.label : nil
                }) { value in
                    if let label = value.as(String.self) {
                        AxisValueLabel { Text(label).font(.system(size: 9)).foregroundStyle(GymStyle.muted) }
                    }
                }
            }
            .padding(.top, 2)
        }
    }
}
