import Foundation

struct CompanionDialogueEngine {
    enum Scene: String, CaseIterable {
        case hello, daily, plan, free, rest, reply, start, pause, finish, partial, complete
        case first, milestone, progress, nextPlan, rhythm, logged, lastTotal, back, week, long, recall
        case familiarExercise, origin, thenAndNow
    }
    struct Cue: Equatable {
        let scene: Scene
        var exercise: ExerciseType?
        var number = 0
        var previous = 0
        var current = 0
        var celebrates: Bool { [.first, .milestone, .complete, .progress, .thenAndNow].contains(scene) }

        init(_ scene: Scene, exercise: ExerciseType? = nil, number: Int = 0, previous: Int = 0, current: Int = 0) {
            self.scene = scene
            self.exercise = exercise
            self.number = number
            self.previous = previous
            self.current = current
        }
    }

    let memory: CompanionMemory
    let insights: CompanionTrainingInsights
    var now = Date.now
    var calendar = TrainingPlanCalendar.local
    var today: Int { TrainingPlanCalendar.key(now, in: calendar) }

    func feeling(for cue: Cue) -> CompanionFeeling {
        if let last = insights.journal.first, let end = insights.lastSharedEnd,
           (0..<300).contains(now.timeIntervalSince(end)) {
            return CompanionFeeling(emotion: last.progress != nil || last.milestone != nil ? .excited : .happy,
                                    since: end)
        }
        switch cue.scene {
        case .rest, .pause, .back, .week, .long, .origin: return .init(emotion: .gentle)
        case .start, .partial: return .init(emotion: .focused)
        case .hello, .complete, .milestone, .first, .progress, .thenAndNow: return .init(emotion: .happy)
        case .rhythm: return .init(emotion: .expectant)
        default:
            let expecting = insights.journal.first?.day != today && insights.usuallyTrains(at: now, calendar: calendar)
            return .init(emotion: expecting ? .expectant : .calm)
        }
    }

    func highlight(_ entry: CompanionTrainingInsights.Entry) -> Cue? {
        if let count = entry.milestone { return Cue(count == 1 ? .first : .milestone, number: count) }
        if let change = entry.progress {
            if CompanionBond(days: entry.sharedDay) >= .inSync, let start = change.firstTogether,
               start < change.previous {
                return Cue(.thenAndNow, exercise: change.current.exercise, previous: start, current: change.last)
            }
            return Cue(.progress, exercise: change.current.exercise, previous: change.previous, current: change.last)
        }
        return nil
    }

    func greeting(_ base: Scene, exercise: ExerciseType? = nil,
                  schedule: TrainingPlanSchedule = TrainingPlanSchedule()) -> Cue {
        let key = today
        // In the picker the chosen movement is more useful than a different workout from today.
        if base == .free, let exercise { return recall(for: exercise) ?? Cue(.free) }
        if let first = insights.journal.first, first.day == key {
            let entries = insights.journal.prefix { $0.day == key }
            if let cue = highlight(entries.first { $0.milestone != nil } ?? first) { return cue }
            if base == .partial || base == .plan { return Cue(.partial) }
            if let (_, next) = schedule.nextTraining(after: now, in: calendar),
               let movement = next.exercises.first?.exercise {
                return Cue(.nextPlan, exercise: movement)
            }
            if base == .complete { return Cue(.complete) }
            if let move = first.exercise { return Cue(.logged, exercise: move, number: first.reps) }
            return Cue(.finish)
        }
        if base == .rest || base == .complete || base == .partial { return Cue(base) }
        let gap = CompanionTrainingInsights.distance(from: insights.lastDate, to: now, calendar: calendar)
        if base == .daily, schedule.startsOn == nil, let gap, gap == insights.interval {
            return Cue(.rhythm, number: gap)
        }
        if let gap, gap >= 3 {
            return Cue(gap >= 14 ? .long : gap >= 7 ? .week : .back, number: gap)
        }
        if insights.lastDate == nil && base == .daily { return Cue(.hello) }
        if base == .daily, insights.bond >= .familiar {
            if offset.isMultiple(of: 4), insights.bond >= .trusted, let origin { return origin }
            if offset.isMultiple(of: 3), let frequent = insights.frequent {
                return Cue(.familiarExercise, exercise: frequent)
            }
            if offset.isMultiple(of: 2) { return Cue(.daily) }
        }
        return recall(for: exercise) ?? Cue(base)
    }

    private var origin: Cue? {
        guard let first = insights.journal.last, let exercise = first.exercise else { return nil }
        return Cue(.origin, exercise: exercise, number: first.reps)
    }

    func reply(to cue: Cue, exercise: ExerciseType?, request: Int) -> Cue {
        guard !request.isMultiple(of: 2) && cue.scene != .rest else { return cue }
        if request == 1 {
            if insights.bond >= .close, exercise == nil, cue.scene != .origin, let origin { return origin }
            if !cue.celebrates, cue.scene != .recall, cue.scene != .lastTotal,
               let prior = recall(for: exercise) { return prior }
        }
        return Cue(.reply)
    }

    func recall(for exercise: ExerciseType?) -> Cue? {
        guard let move = exercise ?? insights.lastExercise else { return nil }
        if let count = insights.latest[move]?.counts.last {
            return Cue(.recall, exercise: move, number: count)
        }
        guard let total = insights.lastTotals[move] else { return nil }
        return Cue(.lastTotal, exercise: move, number: total)
    }

    // A different line on successive calendar days; user taps cycle through
    // the dialogue without rerolling when a frame or a live count changes.
    var offset: Int {
        guard let first = memory.periods.first else { return 0 }
        return max(0, CompanionTrainingInsights.distance(from: first.start, to: now, calendar: calendar) ?? 0)
    }
}

extension CompanionMemoryStore {
    var dialogue: CompanionDialogueEngine { CompanionDialogueEngine(memory: memory, insights: insights) }
}
