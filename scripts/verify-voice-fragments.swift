import Foundation

@main
enum VerifyVoiceFragments {
    static func main() {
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
