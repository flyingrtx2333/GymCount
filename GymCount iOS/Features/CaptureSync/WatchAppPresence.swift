import Foundation

enum WatchSetupState: Equatable {
    case checking, unpaired, notInstalled, waiting, ready
}

struct WatchAppPresence {
    private var liveConfirmationUntil: Date?
    private let defaults: UserDefaults
    private static let previousUseKey = "watchSetup.hasUsedWatchApp"

    init(defaults: UserDefaults, hasWatchHistory: Bool) {
        self.defaults = defaults
        if hasWatchHistory { confirmPreviousUse() }
    }

    func confirmPreviousUse() {
        if !defaults.bool(forKey: Self.previousUseKey) {
            defaults.set(true, forKey: Self.previousUseKey)
        }
    }

    mutating func confirmLiveReply(now: Date = Date()) {
        confirmPreviousUse()
        liveConfirmationUntil = now.addingTimeInterval(3600)
    }

    mutating func endActivation() {
        liveConfirmationUntil = nil
    }

    func state(paired: Bool, installed: Bool, reachable: Bool, directory: URL?, now: Date = Date()) -> WatchSetupState {
        guard paired else { return .unpaired }
        if installed || reachable || directory != nil {
            confirmPreviousUse()
            return .ready
        }
        // Keep background history requests available after a recent live reply.
        if let liveConfirmationUntil, now < liveConfirmationUntil { return .ready }
        // Previous use suppresses first-time onboarding, including after a watch
        // switch. Only evidence from the selected watch can make it ready.
        return defaults.bool(forKey: Self.previousUseKey) ? .waiting : .notInstalled
    }
}
