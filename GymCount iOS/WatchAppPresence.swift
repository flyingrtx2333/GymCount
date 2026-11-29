import Foundation

/// A valid live reply identifies the app on this watch even if the installation
/// flag lags behind. iOS removes the watch directory when the app is uninstalled.
struct WatchAppPresence {
    private var lastWrittenDirectory: URL?
    private var temporaryConfirmation: (directory: URL?, until: Date)?

    mutating func confirm(directory: URL?, now: Date = Date()) {
        if let directory {
            if directory == lastWrittenDirectory { return }
            let marker = directory.appendingPathComponent("live-app-confirmed")
            if FileManager.default.fileExists(atPath: marker.path) || FileManager.default.createFile(atPath: marker.path, contents: nil) {
                lastWrittenDirectory = directory
                temporaryConfirmation = nil
                return
            }
        }
        // The per-watch directory can be unavailable. Keep this fallback
        // bounded to the current activation and never persist it globally.
        temporaryConfirmation = (directory, now.addingTimeInterval(3600))
    }

    mutating func isAvailable(installed: Bool, reachable: Bool, directory: URL?, now: Date = Date()) -> Bool {
        if installed || reachable { return true }
        if let directory, FileManager.default.fileExists(atPath: directory.appendingPathComponent("live-app-confirmed").path) { return true }
        lastWrittenDirectory = nil
        return temporaryConfirmation.map { $0.directory == directory && now < $0.until } ?? false
    }
}
