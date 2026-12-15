import Foundation

@main
enum VerifyVoiceFragments {
    @MainActor static func main() {
        let prompts = TrainingPromptFactory(language: "zh-Hans")
        precondition(prompts.prompt(for: .group(3, 1)).clip == "count-1")
        precondition(prompts.prompt(for: .group(3, nil)).clip == "group-3")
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
