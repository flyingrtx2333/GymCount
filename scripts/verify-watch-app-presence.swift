import Foundation

@main
enum VerifyWatchAppPresence {
    static func main() {
        let suite = "WatchAppPresenceTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        func offline(_ presence: WatchAppPresence) -> WatchSetupState {
            presence.state(paired: true, installed: false, reachable: false, directory: nil)
        }
        func launch(history: Bool = false) -> WatchAppPresence {
            WatchAppPresence(defaults: defaults, hasWatchHistory: history)
        }

        let firstLaunch = launch()
        precondition(offline(firstLaunch) == .notInstalled)

        // Upgrade from build 83 with watch records but no readable WC directory.
        precondition(offline(launch(history: true)) == .waiting)
        precondition(offline(launch()) == .waiting)
        precondition(launch().state(paired: false, installed: false, reachable: false, directory: nil) == .unpaired)

        // Each independent positive signal survives relaunch as previous use.
        let directory = FileManager.default.temporaryDirectory
        for (installed, reachable, url) in [(true, false, nil as URL?), (false, true, nil), (false, false, directory)] {
            defaults.removePersistentDomain(forName: suite)
            precondition(launch().state(paired: true, installed: installed, reachable: reachable, directory: url) == .ready)
            precondition(offline(launch()) == .waiting)
        }

        defaults.removePersistentDomain(forName: suite)
        var live = launch()
        let now = Date()
        live.confirmLiveReply(now: now)
        precondition(offline(live) == .ready)
        precondition(live.state(paired: true, installed: false, reachable: false, directory: nil, now: now.addingTimeInterval(3601)) == .waiting)
        live.endActivation()
        precondition(offline(live) == .waiting)
        defaults.removePersistentDomain(forName: suite)
        firstLaunch.confirmPreviousUse() // Accepted watch history without a live session.
        precondition(offline(launch()) == .waiting)
        print("Watch onboarding, upgrade, relaunch, disconnection and pairing scenarios passed")
    }
}
