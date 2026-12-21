import Foundation

@main
enum VerifyVoiceFragments {
    @MainActor static func main() {
        let prompts = TrainingPromptFactory(language: "zh-Hans")
        precondition(prompts.prompt(for: .group(3, 1)).clip == "count-1")
        precondition(prompts.prompt(for: .group(3, nil)).clip == "group-3")
        let japanese = TrainingPromptFactory(language: "ja")
        for (rep, reading) in [(1, "いち"), (4, "よん"), (7, "なな"), (9, "きゅう"), (10, "じゅう"), (11, "11"), (1000, "1000")] {
            let cue = japanese.prompt(for: .count(rep))
            precondition(cue.fallback == reading && cue.kind == .count)
            precondition(japanese.prompt(for: .group(2, rep)).fallback == reading)
        }
        let coachCatalog = try! JSONDecoder().decode(TrainingCoach.Catalog.self,
            from: Data(contentsOf: URL(fileURLWithPath: "GymCount iOS/TrainingCoach.json")))
        for (id, line) in coachCatalog.lines {
            precondition(line["ja"]?.isEmpty == false && coachCatalog.text(id, language: "ja") == line["ja"])
        }
        let now = Date(timeIntervalSince1970: 100)
        var queue: ArraySlice<TrainingPromptFactory.Prompt> = []
        var count = prompts.prompt(for: .count(11))
        count.repetitionAt = now
        queue.enqueueLive([count, prompts.prompt(for: .dailyGoal)])
        count = prompts.prompt(for: .count(12))
        count.repetitionAt = now.addingTimeInterval(0.5)
        queue.enqueueLive([count])
        precondition(queue.count == 2 && queue.first?.kind == .completion)
        precondition(queue.last?.clip == "count-12")
        precondition(queue.last?.isTimely(at: now.addingTimeInterval(2.4)) == true)
        precondition(queue.last?.isTimely(at: now.addingTimeInterval(2.6)) == false)
        precondition(queue.first?.isTimely(at: now.addingTimeInterval(30)) == true)
        // Reconnection with the last count from nine seconds ago must not replay it.
        let snapshot = LiveWorkoutState(id: UUID(), startedAt: now.addingTimeInterval(-35),
            exercise: .lateralRaise, weight: 7.5, group: 1, repetitions: 13, total: 13,
            activityAt: now.addingTimeInterval(-9), phase: .training, liveRepetition: UUID())
        let timely = TrainingPromptFactory.Prompt.timelyCount(at: snapshot.activityAt, now: now)
        precondition(!timely)
        precondition(LiveWorkoutCue.transition(from: nil, to: snapshot, allowLiveCount: timely) != .count(13))
        let fresh = LiveWorkoutState(id: snapshot.id, startedAt: snapshot.startedAt, exercise: .lateralRaise,
            weight: 7.5, group: 1, repetitions: 14, total: 14, activityAt: now, phase: .training, liveRepetition: UUID())
        precondition(LiveWorkoutCue.transition(from: snapshot, to: fresh) == .count(14))
        precondition(LiveWorkoutCue.transition(from: fresh, to: fresh) == nil)
        let finish = LiveWorkoutCue.finish([.init(exercise: .squat, reps: 8)], 8)
        let recorded = prompts.prompts(for: finish, clips: ["completed-squat": Data()])
        precondition(recorded.map(\.clip) == ["completed-squat", "reps-8"])
        let fallback = prompts.prompts(for: finish, clips: [:])
        precondition(fallback.count == 1 && fallback[0].clip.isEmpty && !fallback[0].fallback.isEmpty)
        let pause = (0..<3).map { _ in prompts.prompt(for: .pause).clip }
        precondition(Set(pause).count == 3)
        typealias Clips = TrainingSpeechFragments
        precondition(Clips.mandarinFragments(for: "finish-25", in: ["reps-25": Data()]) == ["finish-prefix", "reps-25"])
        precondition(Clips.mandarinFragments(for: "count-12", in: [:]) == ["count-10", "count-2"])
        precondition(Clips.numberFragments(for: "group-12", korean: true) == ["number-ten", "number-2", "set-unit"])
        precondition(Clips.numberFragments(for: "finish-102", korean: false) == ["finish-prefix", "count-1", "number-hundred", "count-2", "rep-unit"])
        precondition(Clips.numberFragments(for: "count--1", korean: false).isEmpty)
        let catalog = TrainingCoach.Catalog(exercises: ["squat": ["a", "b"]], lines: [:])
        var coach = TrainingCoach(catalog: catalog)
        let draws = (0..<10).compactMap { _ in coach.draw(for: .squat) }
        precondition(draws.count == 10 && zip(draws, draws.dropFirst()).allSatisfy { $0 != $1 })
        precondition(coach.draw(for: .crunch) == nil)
        print("PASS speech fragments and coaching rotation")
    }
}
