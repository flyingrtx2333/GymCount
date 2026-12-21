#if GYMCOUNT_SYNC
import Foundation

/// A reaction belongs to one Watch event. Heartbeats and redrawing the card
/// must never reset its clock or trigger a second announcement.
struct CompanionTraining {
    struct Beat: Equatable {
        let kind: CompanionBeat
        let date: Date
        var end: Date { date.addingTimeInterval(kind == .best ? 4 : 2.6) }

        func key(_ character: CompanionCharacter) -> String {
            character.rawValue + ".live." + kind.rawValue
        }
    }

    struct Context {
        var target: Int?
        var best: Int?
    }

    private(set) var beat: Beat?
    private(set) var celebrate = false
    private var eligible = false
    private var shown = Set<CompanionBeat>()
    private var lastRep: UUID?
    private var lastCount = 0

    static func rhythm(_ intervals: [TimeInterval]) -> CompanionBeat? {
        guard intervals.count == 3 else { return nil }
        let a = intervals[0], b = intervals[1], current = intervals[2]
        if max(a,b) <= min(a,b)*1.4 && current > (a+b)*0.75 { return .slower }
        if max(a,b,current) <= min(a,b,current)*1.25 { return .steady }
        return nil
    }

    /// Only the returned beat may enter the voice queue. A longer-lived
    /// visual response can survive a second rep or an ordinary status update.
    mutating func update(from old: LiveWorkoutState?, to state: LiveWorkoutState, fresh: Bool,
                         rhythm: CompanionBeat?, context: () -> Context, now: Date) -> Beat? {
        let same = old?.id == state.id && old?.exercise == state.exercise && old?.group == state.group
        let count = state.repetitions
        if !same {
            self = Self()
            eligible = count <= 1
            if state.phase == .training && count == 0 && state.total == 0 &&
                (-1...2).contains(now.timeIntervalSince(state.startedAt)) {
                beat = Beat(kind: .start, date: now)
            }
        } else if old?.weight != state.weight || count < (old?.repetitions ?? 0) {
            eligible = count == 0
            celebrate = false
            beat = nil
        }
        guard state.phase == .training else {
            beat = nil
            if state.phase != .resting { celebrate = false }
            return nil
        }
        if same, old?.repetitions != count, state.liveRepetition == nil {
            beat = nil
            celebrate = false
            eligible = count == 0
        }
        guard let marker = state.liveRepetition, marker != lastRep, marker != old?.liveRepetition,
              count > 0, !state.exercise.usesManualCounting else { return nil }
        lastRep = marker
        let advanced = same ? count == (old?.repetitions ?? 0)+1 : count == 1
        guard fresh, advanced, count > lastCount else {
            if !advanced { eligible = false }
            return nil
        }
        lastCount = count
        if beat?.kind == .two || beat?.kind == .start { beat = nil }
        let facts = context()
        let prior = state.previousSetReps ?? 0
        let closed = state.closedPlanSets?[state.exercise.rawValue]?.max() ?? 0
        let kind: CompanionBeat
        if eligible, let best = facts.best, best > 0, count-1 == max(best,prior,closed) {
            kind = .best
            celebrate = true
        } else if facts.target == count+2 {
            kind = .two
        } else if state.group > 1, prior >= 3, prior <= state.total-count, count-1 == prior {
            kind = .more
        } else if let rhythm, (beat?.end ?? .distantPast) <= now {
            kind = rhythm
        } else { return nil }
        guard shown.insert(kind).inserted else { return nil }
        let event = Beat(kind: kind, date: now)
        beat = event
        return event
    }
}
#endif
