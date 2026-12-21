#if GYMCOUNT_SYNC
import Foundation

/// A Watch break has one timeline, even if heart rate updates rebuild the
/// card or the phone joins halfway through. No progress is written to disk.
struct CompanionRest: Equatable {
    struct ID: Equatable {
        let workout: UUID
        let exercise: ExerciseType
        let group: Int
        let lastRep: Date
    }

    let id: ID
    let character: CompanionCharacter
    let start: Date
    let prepare: Date
    let comparison: Comparison?
    let invites: Bool
    let record: Bool

    enum Comparison { case more, same }

    init?(_ state: LiveWorkoutState, character: CompanionCharacter, connected: Bool, reduceMotion: Bool,
          record: Bool = false) {
        guard connected, state.phase == .resting, state.repetitions > 0, state.hasRestClock == true else { return nil }
        id = ID(workout: state.id, exercise: state.exercise, group: state.group, lastRep: state.activityAt)
        self.character = character
        start = RestAdvice.suggest.deadline(after: state.activityAt, for: state.exercise)
        prepare = RestAdvice.prepare.deadline(after: state.activityAt, for: state.exercise)
        if state.group > 1, let previous = state.previousSetReps, previous >= 3,
           state.repetitions >= previous, previous <= state.total - state.repetitions {
            comparison = state.repetitions > previous ? .more : .same
        } else {
            comparison = nil
        }
        // Give the first set a chance to breathe. Feiyu leads more often.
        let interval = character == .feiyu ? 2 : 3
        self.record = record && !reduceMotion
        invites = (self.record && character == .feiyu) ||
            (!reduceMotion && state.repetitions >= 3 && state.group >= 2 && (state.group - 2).isMultiple(of: interval))
    }

    var cue: Date { start.addingTimeInterval(CompanionRestMotion.cue) }
    var end: Date { start.addingTimeInterval(CompanionRestMotion.end) }
    func canSpeak(at date: Date) -> Bool { (0..<1).contains(date.timeIntervalSince(cue)) }
    func canTap(at date: Date) -> Bool { invites && cue <= date && date < end }

    func motion(at date: Date, contact: Date?, tap: Float = 12) -> CompanionRestMotion {
        CompanionRestMotion(time: Float(date.timeIntervalSince(start)), character: character, group: id.group,
                            preparation: Float(prepare.timeIntervalSince(start)), invites: invites,
                            contact: contact.map { Float($0.timeIntervalSince(start)) }, tap: tap, record: record)
    }
}
#endif
