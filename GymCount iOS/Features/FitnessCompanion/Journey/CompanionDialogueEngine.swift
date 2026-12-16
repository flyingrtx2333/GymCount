import Foundation

struct CompanionPersonality {
    let character: CompanionCharacter
    let memory: CompanionMemory
    var bundle: Bundle = .main

    func line(_ cue: CompanionDialogueEngine.Cue, turn: Int) -> String {
        let key = character.rawValue + "." + cue.scene.rawValue
        let table = bundle.localizedString(forKey: key, value: nil, table: "Companion")
        let lines = table.components(separatedBy: "|")
        let raw = lines[turn % lines.count]
        let text = raw.replacingOccurrences(of: "{e}", with: cue.exercise?.recordName ?? "")
            .replacingOccurrences(of: "{n}", with: "\(cue.number)")
            .replacingOccurrences(of: "{a}", with: "\(cue.previous)")
            .replacingOccurrences(of: "{b}", with: "\(cue.current)")
        guard !memory.nickname.isEmpty, memory.encouragement == .personal,
              [.hello, .due, .daily, .back, .week, .long, .first, .milestone].contains(cue.scene) else { return text }
        return memory.nickname + " · " + text
    }
}

struct CompanionDialogueEngine {
    enum Scene: String, CaseIterable {
        case hello, daily, plan, free, rest, reply, start, pause, finish, partial, complete
        case first, milestone, progress, due, met, missed, agreed, back, week, long, recall
    }
    struct Cue: Equatable {
        let scene: Scene
        var exercise: ExerciseType?
        var number = 0
        var previous = 0
        var current = 0
        var celebrates: Bool { [.first, .milestone, .met, .complete, .progress].contains(scene) }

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
    var pending: Int? { memory.appointments.pending(today: today, fulfilled: insights.fulfilled) }

    func recap(_ entry: CompanionTrainingInsights.Entry, fallback: Scene) -> Cue {
        if let count = entry.milestone { return Cue(count == 1 ? .first : .milestone, number: count) }
        if entry.met { return Cue(.met) }
        if let change = entry.progress {
            return Cue(.progress, exercise: change.current.exercise, previous: change.previous, current: change.last)
        }
        return Cue(fallback)
    }

    func greeting(_ base: Scene) -> Cue {
        if let first = insights.journal.first, first.day == today {
            // A second session on the same day should not hide today's milestone.
            let entries = insights.journal.prefix { $0.day == today }
            let special = entries.first { $0.milestone != nil } ?? entries.first { $0.met }
            let fallback: Scene = base == .complete ? .complete : base == .partial ? .partial : .finish
            return recap(special ?? first, fallback: fallback)
        }
        if pending == today { return Cue(.due) }
        if base == .rest { return Cue(.rest) }
        if base == .complete || base == .partial { return Cue(base) }
        if memory.encouragement == .quiet { return Cue(base) }
        if let last = memory.appointments.history.last, last.cancelled == nil,
           last.day < today, !insights.fulfilled.contains(last.day),
           let missed = TrainingPlanCalendar.date(for: last.day, in: calendar),
           (insights.lastDate ?? .distantPast) < missed,
           CompanionTrainingInsights.distance(from: missed, to: now, calendar: calendar) == 1 {
            return Cue(.missed)
        }
        if let gap = CompanionTrainingInsights.distance(from: insights.lastDate, to: now, calendar: calendar), gap >= 3 {
            return Cue(gap >= 14 ? .long : gap >= 7 ? .week : .back, number: gap)
        }
        if insights.lastDate == nil && base == .daily { return Cue(.hello) }
        if (base == .free || base == .daily), let recall { return recall }
        return Cue(base)
    }

    var recall: Cue? {
        guard memory.encouragement == .personal, let move = insights.favorite,
              let count = insights.latest[move]?.counts.last else { return nil }
        return Cue(.recall, exercise: move, number: count)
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
