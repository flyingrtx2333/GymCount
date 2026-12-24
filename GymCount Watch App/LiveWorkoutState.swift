import Foundation

extension ExerciseType {
    var recommendedRestSeconds: Int {
        switch self {
        case .crunch, .russianTwist: 60
        case .bicepCurl, .hammerCurl, .frontRaise, .lateralRaise: 90
        case .dumbbellShoulderPress, .overheadPress, .bulgarianSplitSquat, .barbellRow: 120
        case .benchPress, .squat, .deadlift: 180
        }
    }
}

// All three offsets refer to the last rep, including the 15 s spent detecting a break.
enum RestAdvice: String, Codable, CaseIterable, Sendable {
    case suggest, prepare, ready

    func deadline(after lastRep: Date, for exercise: ExerciseType) -> Date {
        let seconds = switch self {
        case .suggest: 15
        case .prepare: exercise.recommendedRestSeconds - 15
        case .ready: exercise.recommendedRestSeconds
        }
        return lastRep.addingTimeInterval(Double(seconds))
    }

    static func schedule(after lastRep: Date, for exercise: ExerciseType, at now: Date) -> (due: Self?, next: Date?) {
        var due: Self?
        for stage in allCases {
            let deadline = stage.deadline(after: lastRep, for: exercise)
            if now < deadline { return (due, deadline) }
            due = stage
        }
        return (due, nil)
    }
}

struct LiveWorkoutState: Codable, Equatable, Sendable {
    enum Phase: String, Codable, Sendable {
        case training, resting, idle, paused, review, saving, finished
    }

    let id: UUID
    let startedAt: Date
    let exercise: ExerciseType
    let weight: Double
    let group: Int
    let repetitions: Int
    let total: Int
    let activityAt: Date
    let phase: Phase
    var heartRate: Double? = nil
    var heartRateAt: Date? = nil
    var liveRepetition: UUID? = nil
    var completedExercises: [ExerciseTotal]? = nil
    var completedActiveDuration: TimeInterval? = nil
    var previousSetReps: Int? = nil
    var completedSetReps: [Int]? = nil

    // Largest closed sets per exercise suffice for every supported plan (up to 99 sets).
    var closedPlanSets: [String: [Int]]? = nil
    var currentMovementDuration: TimeInterval? = nil
    var restAdvice: RestAdvice? = nil
    var hasRestClock: Bool? = nil
    // Older watches use fixed 30/60/90/120-second reminders.
    var restReminderAt: Date? = nil
    var restReminderSeconds: Int? = nil

    static let recapSetLimit = 6

    func finishing(with saved: WorkoutHistory) -> Self {
        let sets = saved.workoutReport?.sets ?? []
        return Self(id: id, startedAt: startedAt, exercise: exercise, weight: weight,
                    group: sets.isEmpty ? group : sets.count,
                    repetitions: min(sets.last?.totalReps ?? repetitions, saved.totalReps),
                    total: saved.totalReps, activityAt: activityAt, phase: .finished,
                    completedExercises: ExerciseTotal.from(saved),
                    completedActiveDuration: saved.activeDuration ?? saved.workoutReport?.measuredDuration,
                    completedSetReps: sets.isEmpty ? nil : sets.suffix(Self.recapSetLimit).map(\.totalReps))
    }

    struct ExerciseTotal: Codable, Equatable, Sendable {
        let exercise: ExerciseType
        var reps: Int

        static func from(_ saved: WorkoutHistory) -> [Self] {
            var totals: [Self] = []
            for set in saved.workoutReport?.sets ?? [] {
                if let index = totals.firstIndex(where: { $0.exercise == set.exercise }) {
                    totals[index].reps += set.totalReps
                } else {
                    totals.append(Self(exercise: set.exercise, reps: set.totalReps))
                }
            }
            return totals.isEmpty ? [Self(exercise: saved.exerciseType, reps: saved.totalReps)] : totals
        }
    }

    var isValid: Bool {
        if let duration = completedActiveDuration {
            guard phase == .finished, duration.isFinite, duration >= 0 else { return false }
        }
        if let counts = completedSetReps {
            guard phase == .finished, !counts.isEmpty, counts.count <= min(group, Self.recapSetLimit),
                  counts.allSatisfy({ (0...10_000).contains($0) }), counts.reduce(0, +) <= total else { return false }
            if counts.count == group && counts.reduce(0, +) != total { return false }
        }
        if let completedExercises {
            guard phase == .finished, !completedExercises.isEmpty,
                  Set(completedExercises.map(\.exercise)).count == completedExercises.count,
                  completedExercises.count <= ExerciseType.allCases.count,
                  completedExercises.allSatisfy({ (0...10_000).contains($0.reps) }),
                  completedExercises.reduce(0, { $0 + $1.reps }) == total else { return false }
        }
        return startedAt.timeIntervalSinceReferenceDate.isFinite && activityAt.timeIntervalSinceReferenceDate.isFinite &&
            activityAt >= startedAt && weight.isFinite && weight >= 0 &&
            (1...10_001).contains(group) && (0...10_000).contains(total) && (0...total).contains(repetitions)
    }
}

struct LiveWorkoutUpdate: Codable, Sendable {
    static let kind = "gymcount.workout.live.v1"
    static let requestKind = "gymcount.workout.live.request.v1"
    static let receiptCapability = "supportsLiveReceipt"
    static let receiptKey = "liveReceipt"
    static var statusRequest: [String: Any] { ["kind": requestKind, receiptCapability: true] }
    static let mirrorRequest = Data(requestKind.utf8)
    static let endKind = "gymcount.workout.live.end.v1"
    static let startKind = "gymcount.workout.live.start.v1"
    let sentAt: TimeInterval
    let state: LiveWorkoutState?

    var message: [String: Any] {
        ["kind": Self.kind, "payload": (try? JSONEncoder().encode(self)) ?? Data()]
    }

    static func decode(_ message: [String: Any]) -> Self? {
        guard message["kind"] as? String == kind, let data = message["payload"] as? Data else { return nil }
        return decode(data)
    }

    static func decode(_ data: Data) -> Self? {
        guard data.count <= 4_096, let update = try? JSONDecoder().decode(Self.self, from: data),
              update.sentAt.isFinite, update.sentAt > 0, update.state?.isValid ?? true else { return nil }
        return update
    }
}

enum LiveWorkoutCue: Equatable {
    case begin(ExerciseType), exercise(ExerciseType), count(Int), group(Int, Int?)
    case plannedSet, plannedExercise
    case restAdvice(RestAdvice, seconds: Int)
    case rest60, rest90, rest120
    case rest, continueAfterRest, dailyGoal, idle, pause, resume, review, finish([LiveWorkoutState.ExerciseTotal]?, Int)

    static func transition(from previous: LiveWorkoutState?, to current: LiveWorkoutState, allowLiveCount: Bool = true) -> Self? {
        let prior = previous?.id == current.id ? previous : nil
        guard prior?.phase != .finished else { return nil }
        // One snapshot can contain both a state transition and a new live repetition.
        if allowLiveCount, let marker = current.liveRepetition, marker != prior?.liveRepetition,
           current.repetitions > 0, current.total > (prior?.total ?? 0),
           current.phase == .training || current.phase == .review {
            if let prior, current.group > prior.group { return .group(current.group, current.repetitions) }
            return .count(current.repetitions)
        }
        guard let previous = prior else {
            return current.phase == .training ? .begin(current.exercise) : nil
        }
        if current.phase == .resting, let stage = current.restAdvice {
            guard previous.restAdvice != stage || previous.activityAt != current.activityAt ||
                    previous.exercise != current.exercise else { return nil }
            return .restAdvice(stage, seconds: current.exercise.recommendedRestSeconds)
        }
        if current.phase == .resting, let deadline = current.restReminderAt,
           previous.restReminderAt != deadline {
            switch current.restReminderSeconds {
            case 60: return .rest60
            case 90: return .rest90
            case 120: return .rest120
            default: return .continueAfterRest
            }
        }
        if previous.phase != current.phase {
            switch current.phase {
            case .finished: return .finish(current.completedExercises, current.total)
            case .resting: return .rest
            case .idle: return .idle
            case .paused: return .pause
            case .review: return .review
            case .saving: return nil
            case .training: if previous.phase == .paused { return .resume }
            }
        }
        guard current.phase == .training else { return nil }
        if current.exercise != previous.exercise { return .exercise(current.exercise) }
        if current.group > previous.group { return .group(current.group, nil) }
        return nil
    }
}
