#if GYMCOUNT_SYNC
import Foundation
import Combine
@preconcurrency import AVFoundation

extension LiveWorkoutState.ExerciseTotal {
    var completionText: String {
        let name = exercise.recordName
        return reps == 1 ? String(localized: "完成，\(name) 1 次。") : String(localized: "完成，\(name) \(reps) 次。")
    }
}

@MainActor
final class TrainingVoice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private enum Encouragement: String, CaseIterable {
        case rhythm, nice, steady, going

        var text: String {
            switch self {
            case .rhythm: String(localized: "加油，保持节奏！")
            case .nice: String(localized: "做得好！")
            case .steady: String(localized: "稳稳来！")
            case .going: String(localized: "继续加油！")
            }
        }
    }

    private struct Prompt {
        enum Kind { case message, count, encouragement }
        let clip: String
        let fallback: String
        let kind: Kind
        let caption: String

        init(_ clip: String, _ fallback: String, kind: Kind = .message, caption: String? = nil) {
            self.caption = caption ?? fallback
            self.clip = clip
            self.fallback = fallback
            self.kind = kind
        }
    }

    var onCaption: ((String?) -> Void)?
    private var captionExpiry: Task<Void, Never>?

    private func showCaption(_ text: String) {
        captionExpiry?.cancel()
        onCaption?(text)
        captionExpiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.onCaption?(nil)
        }
    }

    private let language = Bundle.main.preferredLocalizations.first ?? "en"
    private lazy var clips: [String: Data] = {
        guard language != "ko" else { return [:] }
        let pack = language.hasPrefix("zh") ? "zh" : "en"
        guard let url = Bundle.main.url(forResource: "TrainingAudio-\(pack)", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Data].self, from: data)) ?? [:]
    }()
    private lazy var fallbackVoice: AVSpeechSynthesisVoice? = {
        let locale = switch language {
        case "ko": "ko-KR"
        case "zh-Hant": "zh-TW"
        case "zh-Hans": "zh-CN"
        default: "en-US"
        }
        let voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == locale && $0.voiceTraits.intersection([.isNoveltyVoice, .isPersonalVoice]).isEmpty }
        let femaleVoices = voices.filter { $0.gender == .female }
        return (femaleVoices.isEmpty ? voices : femaleVoices)
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: locale)
    }()
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var currentSpeech: ObjectIdentifier?
    private var pending: (prompt: Prompt, date: ContinuousClock.Instant)?
    private var remaining: ArraySlice<Prompt> = []
    private var playing: Prompt.Kind?
    private var repsUntilEncouragement = Int.random(in: 3...4)
    private var encouragementDue = false
    private var lastEncouragement: Encouragement?
    private var audioActive = false
    private var interruptions: AnyCancellable?

    override init() {
        super.init()
        synthesizer.delegate = self
        interruptions = NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] notification in
                guard notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
                        AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.stop() }
            }
    }

    func updateWorkout(from previous: LiveWorkoutState?, to current: LiveWorkoutState) {
        if previous?.id != current.id {
            stop()
            repsUntilEncouragement = Int.random(in: 3...4)
        } else if current.phase != .training || current.exercise != previous?.exercise || current.group != previous?.group {
            encouragementDue = false
            if playing == .encouragement { stop() }
        }
    }

    private func takeEncouragement() -> Prompt? {
        guard encouragementDue,
              let line = Encouragement.allCases.filter({ $0 != lastEncouragement }).randomElement() else { return nil }
        encouragementDue = false
        repsUntilEncouragement = Int.random(in: 5...8)
        lastEncouragement = line
        return Prompt("encourage-\(line.rawValue)", line.text, kind: .encouragement)
    }

    func speak(_ cue: LiveWorkoutCue, audible: Bool, duringTraining: Bool) {
        if !audible, case .finish(let exercises?, _) = cue {
            showCaption(exercises.map(\.completionText).joined(separator: " "))
            return
        }
        let prompts = prompts(for: cue)
        guard let next = prompts.first else { return }
        if next.kind == .count && duringTraining {
            repsUntilEncouragement = max(0, repsUntilEncouragement - 1)
            encouragementDue = repsUntilEncouragement == 0
        } else {
            encouragementDue = false
        }
        guard audible else {
            if let line = takeEncouragement() { showCaption(next.caption + " · " + line.caption) }
            else { showCaption(next.caption) }
            return
        }
        if next.kind == .count, let playing, playing != .encouragement {
            // Keep the last live count responsive when two repetitions arrive close together.
            pending = (next, .now)
            return
        }
        pending = nil
        cancelPlayback()
        remaining = prompts.dropFirst()
        play(next)
    }

    func stop() {
        captionExpiry?.cancel()
        onCaption?(nil)
        pending = nil
        encouragementDue = false
        cancelPlayback()
        releaseAudio()
    }

    private func play(_ prompt: Prompt) {
        showCaption(prompt.caption)
        let session = AVAudioSession.sharedInstance()
        if !audioActive {
            do {
                try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
                try session.setActive(true)
                audioActive = true
            } catch { return }
        }
        playing = prompt.kind
        if let data = clips[prompt.clip], let next = try? AVAudioPlayer(data: data) {
            next.delegate = self
            player = next
            if next.play() { return }
            player = nil
        }
        let utterance = AVSpeechUtterance(string: prompt.fallback)
        utterance.voice = fallbackVoice
        utterance.rate = prompt.kind == .count ? 0.50 : 0.45
        utterance.pitchMultiplier = 0.97
        currentSpeech = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    private func cancelPlayback() {
        playing = nil
        remaining = []
        player?.stop()
        player = nil
        if currentSpeech != nil {
            currentSpeech = nil
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func releaseAudio() {
        guard audioActive else { return }
        audioActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func playPendingOrRelease(completed: Bool) {
        let finishedCount = completed && playing == .count
        playing = nil
        if let next = remaining.popFirst() { play(next); return }
        if let next = pending {
            pending = nil
            if next.date.duration(to: .now) < .seconds(1) { play(next.prompt); return }
            encouragementDue = false
        }
        if finishedCount, let line = takeEncouragement() { play(line); return }
        releaseAudio()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        finishedPlayer(ObjectIdentifier(player), completed: flag)
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        finishedPlayer(ObjectIdentifier(player), completed: false)
    }

    nonisolated private func finishedPlayer(_ id: ObjectIdentifier, completed: Bool) {
        Task { @MainActor in
            guard let player, ObjectIdentifier(player) == id else { return }
            self.player = nil
            playPendingOrRelease(completed: completed)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finishedSpeech(ObjectIdentifier(utterance), completed: true)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finishedSpeech(ObjectIdentifier(utterance), completed: false)
    }

    nonisolated private func finishedSpeech(_ id: ObjectIdentifier, completed: Bool) {
        Task { @MainActor in
            guard currentSpeech == id else { return }
            currentSpeech = nil
            playPendingOrRelease(completed: completed)
        }
    }

    private func count(_ reps: Int) -> Prompt {
        Prompt("count-\(reps)", reps.formatted(.number.grouping(.never)), kind: .count, caption: String(localized: "\(reps) 次"))
    }

    private func prompts(for cue: LiveWorkoutCue) -> [Prompt] {
        if case .finish(let exercises?, _) = cue {
            return exercises.flatMap { item -> [Prompt] in
                let intro = "completed-\(item.exercise.rawValue)"
                let quantity = "reps-\(item.reps)"
                guard clips[intro] != nil, clips[quantity] != nil else {
                    return [Prompt("", item.completionText)]
                }
                return [Prompt(intro, item.exercise.recordName), Prompt(quantity, String(localized: "\(item.reps) 次"))]
            }
        }
        return [prompt(for: cue)]
    }

    private func prompt(for cue: LiveWorkoutCue) -> Prompt {
        switch cue {
        case .begin(let exercise): .init("begin-\(exercise.rawValue)", String(localized: "开始。\(exercise.recordName)。"))
        case .exercise(let exercise): .init("exercise-\(exercise.rawValue)", exercise.recordName)
        case .count(let reps): count(reps)
        case .group(let group, let firstRep):
            firstRep.map(count) ?? .init("group-\(group)", String(localized: "第 \(group) 组。"))
        case .rest: .init("rest", String(localized: "这组不错，休息一下。"))
        case .idle: .init("idle", String(localized: "准备好了，再继续。"))
        case .pause: .init("pause", String(localized: "已暂停。"))
        case .resume: .init("resume", String(localized: "继续。"))
        case .review: .init("review", String(localized: "看一下手表上的次数。"))
        case .finish(_, let total): .init("finish-\(total)", String(localized: "训练结束，共 \(total) 次。"))
        }
    }
}
#endif
