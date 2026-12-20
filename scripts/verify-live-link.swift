import Foundation

@main
enum VerifyLiveLink {
    static func main() {
        var link = LiveWorkoutLink(now: 0)
        // Short handoff, extended loss, recovery and rate-limited probes.
        precondition(link.poll(now: 1, reachable: false) == .none)
        precondition(link.poll(now: 2, reachable: false) == .none)
        precondition(link.poll(now: 2.5, reachable: true) == .probe)
        precondition(link.contact(now: 2.7) == nil)
        precondition(link.poll(now: 3, reachable: true) == .none)
        precondition(link.poll(now: 4, reachable: false) == .none)
        precondition(link.poll(now: 6, reachable: false) == .lost)
        precondition(link.poll(now: 7, reachable: false) == .none)
        precondition(link.poll(now: 8, reachable: true) == .probe)
        precondition(link.poll(now: 9, reachable: true) == .none)
        precondition(link.poll(now: 13, reachable: true) == .probe)
        precondition(link.contact(now: 14) == 10)

        // An attached but silent transport must prove it still delivers snapshots.
        precondition(link.poll(now: 21, reachable: true) == .none)
        precondition(link.poll(now: 22, reachable: true) == .probe)
        precondition(link.poll(now: 26, reachable: true) == .none)
        precondition(link.poll(now: 27, reachable: true) == .lost)
        precondition(link.poll(now: 28, reachable: true) == .probe)
        precondition(link.contact(now: 29) == 7)

        // A foreground wake after suspension starts with a probe, not a timeout.
        precondition(link.poll(now: 500, reachable: true) == .probe)
        precondition(link.contact(now: 501) == nil)
        for t in 502...530 {
            _ = link.contact(now: Double(t))
            let action = link.poll(now: Double(t), reachable: true, staleHeart: t >= 516)
            precondition(action == ([516, 526].contains(t) ? .heartProbe : .none))
        }
        precondition(LiveWorkoutLink.accepts(stamp: 20, last: 20, sameState: true))
        precondition(!LiveWorkoutLink.accepts(stamp: 20, last: 20, sameState: false))
        precondition(!LiveWorkoutLink.accepts(stamp: 19, last: 20, sameState: true))
        precondition(LiveWorkoutLink.accepts(stamp: 21, last: 20, sameState: false))
        print("Live link handoff, timeout, reconnect, heart-rate and ordering checks passed")
    }
}
