import Foundation

/// A brief spoken reaction to the visible diary entry. Dynamic values stay
/// in the card instead of being stitched together from unrelated recordings.
struct CompanionHomeVoice: Equatable {
    enum Line: String, CaseIterable {
        case morning, day, evening, `return`, long, rhythm, plan, resume, progress
        case first, milestone, done, complete, memory, ready
    }

    let id: String
    let day: Int
    let achievement: Bool

    init?(dialogue: CompanionDialogueEngine, cue: CompanionDialogueEngine.Cue,
          character: CompanionCharacter, restID: String) {
        let hour = dialogue.calendar.component(.hour, from: dialogue.now)
        guard (7..<22).contains(hour) else { return nil }
        day = dialogue.today
        let recent = dialogue.insights.lastSharedEnd.map {
            (0..<300).contains(dialogue.now.timeIntervalSince($0))
        } ?? false
        achievement = recent && cue.celebrates
        if cue.scene == .rest {
            id = restID
            return
        }
        let line: Line
        switch cue.scene {
        case .first: line = .first
        case .milestone: line = .milestone
        case .progress, .thenAndNow: line = .progress
        case .partial: line = .resume
        case .complete: line = .complete
        case .logged, .finish, .nextPlan: line = .done
        case .week, .long: line = .long
        case .back: line = .return
        case .plan: line = .plan
        case .free, .start, .pause, .reply, .rest: return nil
        default:
            if dialogue.feeling(for: cue).emotion == .expectant { line = .rhythm }
            else if [.recall, .lastTotal, .familiarExercise, .origin].contains(cue.scene) && dialogue.offset.isMultiple(of: 2) {
                line = .memory
            } else if hour < 11 { line = .morning }
            else if hour >= 18 { line = .evening }
            else { line = dialogue.offset.isMultiple(of: 2) ? .day : .ready }
        }
        id = character.rawValue + ".home." + line.rawValue
    }

    // Shared across both characters and app launches. Allow at most one
    // extra celebration after a new workout, never for a late historical sync.
    func isDue(in defaults: UserDefaults) -> Bool {
        defaults.integer(forKey: achievement ? "companion.celebrationDay" : "companion.greetingDay") != day
    }

    func didPlay(in defaults: UserDefaults) {
        defaults.set(day, forKey: "companion.greetingDay")
        if achievement { defaults.set(day, forKey: "companion.celebrationDay") }
    }
}
