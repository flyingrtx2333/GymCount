import Foundation
import Testing
@testable import GymCount_Watch_App

struct WorkoutHeartRateTests {
    private typealias Point = LiveWorkoutMetrics.HeartRatePoint
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func heartRecoveryTracksSampleAgeAndBacksOffWhenStale() {
        let start = now.addingTimeInterval(-100)
        let sample = Point(date: now.addingTimeInterval(-12), beatsPerMinute: 97)
        #expect(Point.nextCheck(since: start, latest: sample, at: now) == 3)
        #expect(Point.nextCheck(since: now, latest: sample, at: now) == 15)
        #expect(Point.nextCheck(since: start, latest: nil, at: now) == 10)
        #expect(Point.nextCheck(since: start, latest: sample, at: now.addingTimeInterval(5)) == 10)
    }

    @Test func recoveryOnlyLooksInsideTheCurrentActiveInterval() {
        let start = now.addingTimeInterval(-300)
        let old = Point(date: start, beatsPerMinute: 100)
        let recent = Point(date: now.addingTimeInterval(-14), beatsPerMinute: 100)
        #expect(Point.recoveryWindow(since: start, latest: recent, at: now) == nil)
        #expect(Point.recoveryWindow(since: start, latest: old, at: now)?.duration == 30)
        let resumed = now.addingTimeInterval(-15)
        #expect(Point.recoveryWindow(since: resumed, latest: old, at: now)?.start == resumed)
        #expect(Point.recoveryWindow(since: resumed, latest: nil, at: now)?.start == resumed)
        #expect(Point.recoveryWindow(since: start, latest: recent, at: now.addingTimeInterval(1))?.start == recent.date)
    }

    @Test func lateResultsCannotRollBackTheLiveSampleOrRefreshItsTimestamp() {
        let start = now.addingTimeInterval(-30)
        let earlier = Point(date: now.addingTimeInterval(-6), beatsPerMinute: 110)
        let latest = Point(date: now, beatsPerMinute: 110)
        #expect(latest.canReplace(earlier, since: start, at: now))
        #expect(!earlier.canReplace(latest, since: start, at: now))
        #expect(!latest.canReplace(latest, since: start, at: now.addingTimeInterval(35)))
        #expect(!earlier.canReplace(nil, since: now, at: now))
        #expect(!latest.canReplace(earlier, since: start, at: earlier.date))
        for bpm in [0, -1, 301, .nan, .infinity] as [Double] {
            #expect(!Point(date: now, beatsPerMinute: bpm).canReplace(earlier, since: start, at: now))
        }
    }
}
