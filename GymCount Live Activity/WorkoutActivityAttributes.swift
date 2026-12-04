import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let workoutID: UUID?
        let startedAt: Date
        let exercise: String
        let exerciseIcon: String?
        let group: Int
        let repetitions: Int
        let status: String
        let symbol: String
    }

    static let trainingURL = URL(string: "powerreps://training")!
}
