import Foundation

enum ReportHeartRateSeries {
    static func points(_ report: WorkoutReport) -> [(index: Int, point: WorkoutReport.HeartRatePoint, segment: Int)] {
        var segment = 0
        let all = report.heartRates.sorted { $0.date < $1.date }
        let segmented = all.enumerated().map { index, point in
            if index > 0, point.date.timeIntervalSince(all[index - 1].date) > 30 { segment += 1 }
            return (index: index, point: point, segment: segment)
        }
        guard segmented.count > 360 else { return segmented }
        let size = Int(ceil(Double(segmented.count) / 120))
        var kept = Set([0, segmented.count - 1])
        for start in stride(from: 0, to: segmented.count, by: size) {
            let bucket = segmented[start..<min(start + size, segmented.count)]
            if let min = bucket.min(by: { $0.point.bpm < $1.point.bpm }) { kept.insert(min.index) }
            if let max = bucket.max(by: { $0.point.bpm < $1.point.bpm }) { kept.insert(max.index) }
        }
        return kept.sorted().map { segmented[$0] }
    }

}
