#if os(iOS)
import SwiftUI
import AVFAudio

extension EnvironmentValues {
    @Entry var companionSpeaker: CompanionSpeaker? = nil
}

/// Short responses to explicit taps. A new training cue always takes priority.
@MainActor
final class CompanionSpeaker {
    private let defaults: UserDefaults
    private var player: AVAudioPlayer?
    var isPlaying: Bool { player?.isPlaying == true }
    private let language: String
    var canPlay: () -> Bool = { true }

    private static let recordings: [String: Data] = {
        guard let url = Bundle.main.url(forResource: "CompanionVoice-zh", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Data].self, from: data)) ?? [:]
    }()

    init(defaults: UserDefaults, language: String = Bundle.main.preferredLocalizations.first ?? "en") {
        self.defaults = defaults
        self.language = language
    }

    var enabled: Bool {
        language.hasPrefix("zh") &&
        (defaults.object(forKey: "training.live.voice") as? Bool ?? true) &&
        (defaults.object(forKey: "training.voice.encouragement") as? Bool ?? true) &&
        (defaults.object(forKey: "training.companion.visible") as? Bool ?? true)
    }

    @discardableResult
    func play(_ id: String) -> Bool {
        stop()
        guard enabled, canPlay(), let data = Self.recordings[id],
              let next = try? AVAudioPlayer(data: data) else { return false }
        do {
            // Respect the silent switch and mix with music outside training announcements.
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        } catch { return false }
        guard next.play() else { return false }
        player = next
        return true
    }

    func stop() {
        player?.stop()
        player = nil
    }
}
#endif
