#if os(iOS)
import SwiftUI
import AVFAudio

extension EnvironmentValues {
    @Entry var companionSpeaker: CompanionSpeaker? = nil
}

/// Owns short interactions. TrainingVoice retains sole control of the workout
/// queue and audio session while this object observes its actual player.
@MainActor
final class CompanionSpeaker {
    private let defaults: UserDefaults
    private let language: String
    private var player: AVAudioPlayer?
    private var pending: Task<Void, Never>?
    private var lastID: String?
    private var lastStart: ContinuousClock.Instant?
    #if GYMCOUNT_SYNC
    private var lastBreak: CompanionRest.ID?
    private var palmSound: AVAudioPlayer?
    #endif
    var isPlaying: Bool { player?.isPlaying == true }
    var canPlay: () -> Bool = { true }
    var counting: () -> Bool = { false }

    private weak var source: AVAudioPlayer?
    private var actor: CompanionCharacter?
    private var speech: CompanionSpeech?

    private nonisolated static let recordings = load("CompanionVoice-zh", as: [String: Data].self) ?? [:]
    private nonisolated static let tracks = load("CompanionSpeech", as: [String: [String: Data]].self) ?? [:]

    private nonisolated static func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    init(defaults: UserDefaults, language: String = Bundle.main.preferredLocalizations.first ?? "en") {
        self.defaults = defaults
        self.language = language
        Task.detached(priority: .utility) { _ = CompanionSpeaker.tracks }
    }

    var enabled: Bool { language.hasPrefix("zh") && feedbackEnabled }

    private var feedbackEnabled: Bool {
        (defaults.object(forKey: "training.live.voice") as? Bool ?? true) &&
        (defaults.object(forKey: "training.voice.encouragement") as? Bool ?? true) &&
        (defaults.object(forKey: "training.companion.visible") as? Bool ?? true)
    }

    func followTraining(_ player: AVAudioPlayer, resource: String, clip: String) {
        source = player
        actor = defaults.string(forKey: CompanionCharacter.selectionKey)
            .flatMap(CompanionCharacter.init(rawValue:)) ?? .defaultCharacter
        speech = Self.tracks[resource]?[clip].flatMap(CompanionSpeech.init)
    }

    func frame(for character: CompanionCharacter, workout: Bool) -> CompanionSpeech.Frame? {
        guard actor == character, let source, source === player || workout,
              let speech, source.isPlaying else { return nil }
        return speech.frame(at: source.currentTime, duration: source.duration)
    }

    func greet(_ offer: CompanionHomeVoice) {
        guard offer.isDue(in: defaults), pending == nil, !isPlaying,
              lastStart.map({ $0.duration(to: .now) >= .seconds(12) }) ?? true,
              play(offer.id) else { return }
        offer.didPlay(in: defaults)
    }

    #if GYMCOUNT_SYNC
    static func trainingClip(_ key: String) -> Data? {
        key.contains(".live.") ? recordings[key] : nil
    }

    /// A tap is never queued behind a count. Keep the short impact separate
    /// from speech so it cannot replace the reply or drive the mouth.
    func highFive(_ reply: String, character: CompanionCharacter) {
        respond(reply)
        guard feedbackEnabled, canPlay(),
              defaults.object(forKey: "training.voice.rest") as? Bool ?? true else { return }
        if palmSound == nil, let url = Bundle.main.url(forResource: "CompanionPalm", withExtension: "wav") {
            palmSound = try? AVAudioPlayer(contentsOf: url)
        }
        guard let palmSound else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        } catch { return }
        palmSound.volume = character == .feiyu ? 0.78 : 0.56
        palmSound.currentTime = 0
        palmSound.play()
    }

    /// Optional, one-shot speech. Never enqueue behind a Watch cue or
    /// interrupt a touch. A recreated card cannot repeat the offer.
    func offer(_ line: String, during rest: CompanionRest, at now: Date = .now) {
        guard rest.canSpeak(at: now), rest.id != lastBreak else { return }
        lastBreak = rest.id
        guard defaults.object(forKey: "training.voice.rest") as? Bool ?? true,
              pending == nil, !isPlaying, canPlay(),
              lastStart.map({ $0.duration(to: .now) >= .seconds(5) }) ?? true else { return }
        play(line)
    }
    #endif

    /// The first touch is immediate. During a burst, wait for the last tap.
    /// Only a short number can defer a reply. A preview, a new cue or leaving
    /// the view cancels it completely, never replaying a stale half sentence.
    func respond(_ id: String) {
        pending?.cancel()
        pending = nil
        guard enabled, Self.recordings[id] != nil else { stop(); return }
        let now = ContinuousClock.now
        if lastID == id, let lastStart, lastStart.duration(to: now) < .milliseconds(1250) { return }
        guard canPlay() || counting() else { return }
        let burst = lastStart.map { $0.duration(to: now) < .milliseconds(550) } ?? false
        if canPlay() && !burst { play(id); return }
        pending = Task { [weak self] in
            let deadline = now + .milliseconds(900)
            if burst { try? await Task.sleep(for: .milliseconds(240)) }
            while !Task.isCancelled, ContinuousClock.now < deadline, self?.counting() == true {
                try? await Task.sleep(for: .milliseconds(40))
            }
            guard !Task.isCancelled, let self else { return }
            pending = nil
            if ContinuousClock.now < deadline && canPlay() { play(id) }
        }
    }

    @discardableResult
    func play(_ id: String) -> Bool {
        stop()
        guard enabled, canPlay(), let data = Self.recordings[id],
              let next = try? AVAudioPlayer(data: data) else { return false }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        } catch { return false }
        guard next.play() else { return false }
        player = next
        source = next
        actor = CompanionCharacter(rawValue: String(id.prefix { $0 != "." }))
        speech = Self.tracks["CompanionVoice-zh"]?[id].flatMap(CompanionSpeech.init)
        lastStart = .now
        lastID = id
        return true
    }

    func stop() {
        #if GYMCOUNT_SYNC
        palmSound?.stop()
        #endif
        pending?.cancel()
        pending = nil
        player?.stop()
        player = nil
    }
}
#endif
