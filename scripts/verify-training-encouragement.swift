import SwiftUI
import Combine

// Simulator replay. Use this as GymCountApp.swift in an isolated copy of the
// paired iPhone target. Read tmp/encouragement-<locale>.txt in its data container.
@main struct VerifyTrainingEncouragement: App {
    @State private var result = "Running"

    var body: some Scene {
        WindowGroup {
            Text(result).task {
                guard result == "Running" else { return }
                do { result = try await replay() }
                catch { result = "FAIL \(error)" }
                let locale = Bundle.main.preferredLocalizations.first ?? "unknown"
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("encouragement-\(locale).txt")
                try? result.write(to: file, atomically: true, encoding: .utf8)
                print(result)
            }
        }
    }

    private struct Failure: Error, CustomStringConvertible { let description: String }
    private func check(_ expectation: Bool, _ reason: String) throws {
        if !expectation { throw Failure(description: reason) }
    }

    @MainActor private func replay() async throws -> String {
        let defaults = UserDefaults(suiteName: "VoiceReplay." + UUID().uuidString)!
        defaults.set(false, forKey: "training.live.voice")
        let live = PhoneLiveTraining(defaults: defaults)
        var history: [String] = []
        let observation = live.$caption.compactMap { $0 }.sink { history.append($0) }
        defer { observation.cancel(); live.reset() }
        let lines: Set<String> = [String(localized: "加油，保持节奏！"), String(localized: "做得好！"),
                                  String(localized: "稳稳来！"), String(localized: "继续加油！")]
        var id = UUID()
        let start = Date()
        var lastSent = 0.0
        func send(_ phase: LiveWorkoutState.Phase, group: Int = 1, reps: Int, total: Int,
                  marker: UUID? = nil, announce: Bool = true, age: TimeInterval = 0) {
            let now = Date()
            lastSent = max(now.timeIntervalSince1970, lastSent + 0.00001)
            let state = LiveWorkoutState(id: id, startedAt: start, exercise: .benchPress, weight: 40,
                                         group: group, repetitions: reps, total: total, activityAt: now,
                                         phase: phase, liveRepetition: marker)
            let update = LiveWorkoutUpdate(sentAt: lastSent, state: state)
            live.receive(update, announce: announce, now: now.addingTimeInterval(age))
        }
        func countText(_ n: Int) -> String { String(localized: "\(n) 次") }
        func verifySpacing(_ cues: [(Int, String)]) throws {
            try check(cues.count >= 2 && (3...4).contains(cues[0].0), "First cue out of range: \(cues)")
            for (previous, next) in zip(cues, cues.dropFirst()) {
                try check((5...8).contains(next.0 - previous.0) && previous.1 != next.1, "Cue spacing or repeat: \(cues)")
            }
        }

        send(.training, reps: 0, total: 0, announce: false)
        var silent: [(Int, String)] = []
        for i in 1...25 {
            let group = (i - 1) / 2 + 1, reps = (i - 1) % 2 + 1, marker = UUID()
            send(.training, group: group, reps: reps, total: i, marker: marker, announce: !i.isMultiple(of: 2))
            let parts = (live.caption ?? "").components(separatedBy: " · ")
            try check(parts.first == countText(reps), "Missing muted count \(i)")
            if parts.count > 1 {
                try check(parts.count == 2 && lines.contains(parts[1]), "Unexpected caption \(parts)")
                silent.append((i, parts[1]))
            }
            let before = history.count
            send(.training, group: group, reps: reps, total: i, marker: marker)
            try check(history.count == before, "Duplicate push or status cue")
            if reps == 2 { send(.resting, group: group, reps: reps, total: i, marker: marker) }
        }
        try verifySpacing(silent)

        id = UUID()
        send(.training, reps: 0, total: 0, announce: false)
        let before = history.count
        for i in 1...4 { send(.training, reps: i, total: i) }
        for i in 5...8 { send(.training, reps: i, total: i, marker: UUID(), age: 9) }
        try check(history.count == before, "Corrections or stale messages spoke")
        for i in 9...10 {
            send(.training, reps: i, total: i, marker: UUID())
            try check(live.caption == countText(i), "A stale update advanced the encouragement schedule")
        }

        live.toggleVoice()
        id = UUID()
        send(.training, reps: 0, total: 0, announce: false)
        var audible: [(Int, String)] = []
        for i in 1...13 {
            if i == 7 { send(.resting, reps: 6, total: 6, announce: false) }
            let group = i <= 6 ? 1 : 2
            let reps = i <= 6 ? i : i - 6
            send(.training, group: group, reps: reps, total: i, marker: UUID())
            try check(live.caption == countText(reps), "A spoken line blocked count \(reps) in set \(group)")
            // Advance immediately when encouragement starts, while its audio is still playing.
            let deadline = ContinuousClock.now + .milliseconds(1100)
            while ContinuousClock.now < deadline {
                if let text = live.caption, lines.contains(text) { audible.append((i, text)); break }
                try await Task.sleep(for: .milliseconds(15))
            }
        }
        try verifySpacing(audible)

        // Two fast reps queue the latest count. A silent save must cancel optional coaching.
        id = UUID()
        send(.training, reps: 0, total: 0, announce: false)
        live.toggleVoice()
        for i in 1...2 { send(.training, reps: i, total: i, marker: UUID()) }
        live.toggleVoice()
        let saving = history.count
        for i in 3...4 { send(.training, reps: i, total: i, marker: UUID()) }
        send(.saving, reps: 4, total: 4, announce: false)
        try await Task.sleep(for: .milliseconds(1400))
        let tail = Array(history.dropFirst(saving))
        try check(tail == [countText(3), countText(4)], "Save interrupted counts or leaked encouragement: \(tail)")
        return "PASS\nMuted: \(silent)\nSpoken: \(audible)\nSaving: \(tail)"
    }
}
