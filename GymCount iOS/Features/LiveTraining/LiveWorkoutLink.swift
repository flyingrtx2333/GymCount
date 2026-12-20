#if GYMCOUNT_SYNC
import Foundation
import OSLog

/// One monitor per workout. Elapsed times use system uptime, never the Watch clock.
struct LiveWorkoutLink {
    static let log = Logger(subsystem: "com.flyingrtx.GymCount", category: "LiveTraining")
    enum Action { case none, probe, heartProbe, lost }

    private var lastContact: TimeInterval
    private var gapStart: TimeInterval?
    private var probeAt: TimeInterval?
    private var heartProbeAt: TimeInterval?
    private var waiting = false

    init(now: TimeInterval) { lastContact = now }

    // An explicit status reply can confirm an unchanged snapshot with its original stamp.
    static func accepts(stamp: TimeInterval, last: TimeInterval, sameState: Bool) -> Bool {
        stamp > last || (stamp == last && sameState)
    }

    mutating func contact(now: TimeInterval) -> TimeInterval? {
        let duration = waiting ? gapStart.map { now - $0 } : nil
        lastContact = now
        gapStart = nil
        probeAt = nil
        waiting = false
        return duration
    }

    mutating func poll(now: TimeInterval, reachable: Bool, staleHeart: Bool = false) -> Action {
        if !reachable {
            if gapStart == nil { gapStart = now }
            probeAt = nil
            if !waiting, let gapStart, now - gapStart >= 2 {
                waiting = true
                return .lost
            }
            return .none
        }
        if let probeAt {
            guard now - probeAt >= 5 else { return .none }
            if !waiting {
                waiting = true
                self.probeAt = nil
                return .lost
            }
        }
        if gapStart != nil || now - lastContact >= 8 {
            if gapStart == nil { gapStart = now }
            probeAt = now
            // The same snapshot also refreshes heart rate.
            if staleHeart { heartProbeAt = now }
            return .probe
        }
        if staleHeart, heartProbeAt.map({ now - $0 >= 10 }) ?? true {
            heartProbeAt = now
            return .heartProbe
        }
        return .none
    }
}
#endif
