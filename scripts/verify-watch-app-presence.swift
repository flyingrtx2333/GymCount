import Foundation

@main
enum VerifyWatchAppPresence {
    static func main() throws {
        let fm = FileManager.default
        let a = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let b = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: a, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: a) }
        var presence = WatchAppPresence()
        precondition(!presence.isAvailable(installed: false, reachable: false, directory: a))
        precondition(presence.isAvailable(installed: false, reachable: true, directory: a))
        presence.confirm(directory: a)
        precondition(presence.isAvailable(installed: false, reachable: false, directory: a))
        presence = WatchAppPresence()
        precondition(presence.isAvailable(installed: false, reachable: false, directory: a))
        precondition(!presence.isAvailable(installed: false, reachable: false, directory: b))
        try fm.removeItem(at: a)
        precondition(!presence.isAvailable(installed: false, reachable: false, directory: a))
        let now = Date()
        presence.confirm(directory: nil, now: now)
        precondition(presence.isAvailable(installed: false, reachable: false, directory: nil, now: now))
        precondition(!presence.isAvailable(installed: false, reachable: false, directory: b, now: now))
        precondition(!presence.isAvailable(installed: false, reachable: false, directory: nil, now: now.addingTimeInterval(3601)))
        print("Watch installation evidence scenarios passed")
    }
}
