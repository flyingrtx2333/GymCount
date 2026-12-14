import Foundation

enum WorkoutCurve {
    static func nearest(in vectors: [WorkoutSensorVector], to selectedTime: Double?) -> WorkoutSensorVector? {
        guard let selectedTime else { return nil }
        // Never interpolate across missing samples or between independent streams.
        var low = 0, high = vectors.count
        while low < high {
            let mid = (low + high) / 2
            if vectors[mid].t < selectedTime { low = mid + 1 } else { high = mid }
        }
        let candidates = [low - 1, low].filter { vectors.indices.contains($0) }
        guard let index = candidates.min(by: { abs(vectors[$0].t - selectedTime) < abs(vectors[$1].t - selectedTime) }),
              abs(vectors[index].t - selectedTime) <= 0.15 else { return nil }
        return vectors[index]
    }

    static func points(in vectors: [WorkoutSensorVector], visible: ClosedRange<Double>) -> [WorkoutCurvePoint] {
        let input = vectors.enumerated().filter { visible.contains($0.element.t) }
        // Preserve each axis's extrema in every bucket. This bounds drawing work
        // without smoothing away brief movement peaks. Raw files remain unchanged.
        let stride = max(1, Int(ceil(Double(input.count) / 400)))
        var runs: [[(offset: Int, element: WorkoutSensorVector)]] = []
        for sample in input {
            if let previous = runs.last?.last, sample.element.t - previous.element.t <= 0.25 {
                runs[runs.count - 1].append(sample)
            } else { runs.append([sample]) }
        }
        var points: [WorkoutCurvePoint] = []
        for axis in 0..<3 {
            for (segment, run) in runs.enumerated() {
                for start in Swift.stride(from: 0, to: run.count, by: stride) {
                    let bucket = Array(run[start..<min(start + stride, run.count)])
                    let extrema = [bucket.first!, bucket.min(by: { $0.element[axis] < $1.element[axis] })!,
                                   bucket.max(by: { $0.element[axis] < $1.element[axis] })!, bucket.last!]
                    var included = Set<Int>()
                    for sample in extrema.sorted(by: { $0.offset < $1.offset }) where included.insert(sample.offset).inserted {
                        points.append(.init(index: sample.offset, axis: axis, time: sample.element.t, value: sample.element[axis], segment: segment))
                    }
                }
            }
        }
        return points
    }
}
