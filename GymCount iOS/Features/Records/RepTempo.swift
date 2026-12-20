import Foundation

/// One displayed set, never a mixture of lift durations and completion intervals.
struct RepTempo {
    enum Measure { case lift, movement, interval }
    enum Pace { case fast, steady, slow }

    let measure: Measure
    let seconds: [TimeInterval?]
    let reference: TimeInterval?

    init?(set: WorkoutReport.SetRecord, pauses: [WorkoutReport.TimeRange]) {
        let reps = set.repetitions
        guard !set.exercise.usesManualCounting, set.totalReps == reps.count else { return nil }
        let measured = reps.contains { $0.startedAt != nil }
        let nearby = pauses.filter { $0.endedAt > set.startedAt && $0.startedAt < set.endedAt }
        let samples: [Double?] = reps.indices.map { i in
            let end = reps[i].completedAt
            let previous = i > 0 ? reps[i - 1].completedAt : nil
            guard let start = measured ? reps[i].startedAt : previous, start < end,
                  !nearby.contains(where: { $0.startedAt < end && $0.endedAt > start }) else { return nil }
            return end.timeIntervalSince(start)
        }
        let lift = [.bicepCurl, .hammerCurl, .lateralRaise, .frontRaise].contains(set.exercise)
        self.init(measure: measured ? (lift ? .lift : .movement) : .interval, samples: samples)
    }

    // Older records have no measured starts. Keep the first row empty, never
    // infer a first rep from the recording start or compare across a long rest.
    init?(timeline: WorkoutTimeline) {
        let events = timeline.detectedEvents
        guard !timeline.isPartial, timeline.source.totalReps == events.count,
              let exercise = ExerciseType(rawValue: timeline.source.exercise),
              !exercise.usesManualCounting else { return nil }
        self.init(measure: .interval, samples: events.indices.map { i in
            i == 0 ? nil : events[i] - events[i - 1]
        })
    }

    private init?(measure: Measure, samples: [Double?]) {
        let valid = samples.map { value -> Double? in
            guard let value, value.isFinite, value > 0,
                  measure != .interval || value < 15 else { return nil }
            return value
        }
        let sorted = valid.compactMap { $0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        self.measure = measure
        seconds = valid
        let middle = sorted.count / 2
        reference = sorted.count >= 3 ? (sorted[(sorted.count - 1) / 2] + sorted[middle]) / 2 : nil
    }

    // A categorical chart: stable reps share the midline. Beyond the band,
    // height tracks relative cadence (inverse time), capped inside the plot.
    func plotPosition(at index: Int) -> Double? {
        guard let pace = pace(at: index), let value = seconds[index], let reference else { return nil }
        if pace == .steady { return 0.5 }
        let distance = min(0.41, max(0.20, abs(reference / value - 1) * 0.82))
        return pace == .fast ? 0.5 - distance : 0.5 + distance
    }

    struct Change: Equatable {
        let pace: Pace
        let indices: Range<Int>
    }

    // Do not join outliers across missing observations, rests or steady reps.
    var changes: [Change] {
        var result: [Change] = []
        var i = 0
        while i < seconds.count {
            let start = i
            i += 1
            guard let pace = pace(at: start), pace != .steady else { continue }
            while i < seconds.count, self.pace(at: i) == pace { i += 1 }
            result.append(Change(pace: pace, indices: start..<i))
        }
        return result
    }

    func pace(at index: Int) -> Pace? {
        guard let reference, let value = seconds[index] else { return nil }
        // Inclusive ±20% band, allowing for Date subtraction at the boundary.
        let delta = value - reference
        guard abs(delta) > reference * 0.2 + 0.000_001 else { return .steady }
        return delta < 0 ? .fast : .slow
    }
}
