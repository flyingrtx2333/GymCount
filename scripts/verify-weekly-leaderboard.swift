import Foundation
@testable import GymCount

// Run against the Debug simulator app module and GymCount.debug.dylib.
@main enum VerifyWeeklyLeaderboard {
    @MainActor static func main() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let week = DateInterval(start: start, duration: 604_800)
        func time(_ offset: Double) -> Date { start.addingTimeInterval(offset) }
        func session(_ lower: Double, _ upper: Double, _ active: Double?) -> PhoneTrainingSession {
            let summary = WorkoutHistory(id: UUID(), date: time(lower), exerciseType: .squat, totalReps: 2,
                                         maxWeight: 20, duration: upper - lower, activeDuration: active)
            return PhoneTrainingSession(id: summary.id, startTime: time(lower), endTime: time(upper),
                                        exercise: .squat, weight: 20, watchSummary: summary)
        }
        func score(_ items: [PhoneTrainingSession]) -> Int {
            WeeklyTrainingScore.seconds(items, during: week, now: time(500))
        }
        let measured = session(20, 100, 14.4)
        var manual = session(30, 45, 15)
        manual.manualEntry = true
        var crossing = session(-15, 20, 18)
        let reps = [(-5.0, 3.0), (2.0, 5.0), (15.0, 18.0)].map {
            WorkoutReport.Repetition(id: UUID(), completedAt: time($0.1), startedAt: time($0.0), weight: 20)
        }
        crossing.watchSummary?.workoutReport = WorkoutReport(startedAt: time(-15), endedAt: time(20),
            sets: [.init(id: UUID(), exercise: .squat, repetitions: reps)])
        precondition(score([measured, measured, manual, session(200, 240, nil), session(520, 600, 20)]) == 14)
        precondition(score([crossing]) == 8)
        precondition(score([session(-30, -5, 10), session(-10, 10, 10)]) == 0)
        precondition(score([measured, crossing, session(110, 150, 1.4)]) == 24)
        print("Weekly scoring passed: deduplication, manual, rest, missing duration, future, week boundary, overlap and rounding.")
    }
}
