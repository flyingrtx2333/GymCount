#if GYMCOUNT_SYNC
import Foundation
import Combine
import OSLog
@preconcurrency import AVFoundation

@MainActor
final class TrainingVoice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private typealias Prompt = TrainingPromptFactory.Prompt
    private lazy var promptFactory = TrainingPromptFactory(language: language)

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
    private let defaults: UserDefaults
    let companionSpeaker: CompanionSpeaker
    private(set) var loadedResource: String?
    private var clips: [String: Data] = [:]
    private var currentExercise: ExerciseType?
    private var guidanceForCount: ExerciseType?
    @Published private(set) var previewingClip: String?

    private func loadVoiceIfNeeded() {
        // Japanese uses on-device speech for the entire cue, including counts and tips.
        guard language != "ja" else { return }
        let mandarin = language.hasPrefix("zh")
            ? MandarinCoachingVoice.current(in: defaults) : nil
        let resource = mandarin?.resource ?? (language == "ko" ? "TrainingAudio-ko" : "TrainingAudio-en")
        guard resource != loadedResource else { return }
        loadedResource = resource
        if let mandarin {
            clips = (try? mandarin.recordings()) ?? [:]
            return
        }
        clips = (try? Self.loadRecordings(named: resource)) ?? [:]
        if let bank = try? Self.loadRecordings(named: language == "ko" ? "TrainingCoach-ko" : "TrainingCoach-en") {
            clips.merge(bank) { original, _ in original }
        }
    }
    private lazy var fallbackVoice: AVSpeechSynthesisVoice? = {
        let locale = switch language {
        case "ko": "ko-KR"
        case "ja": "ja-JP"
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
    private var speechRepetitionAt: Date?
    private var queuedPrompts: ArraySlice<Prompt> = []
    private struct Recording {
        let key: String
        let resource: String
        let data: Data
    }
    private var remainingAudio: ArraySlice<Recording> = []
    private var playing: Prompt.Kind?
    private var repsUntilEncouragement = Int.random(in: 3...4)
    private var encouragementDue = false
    private var intervals: [TimeInterval] = []
    var rhythm: CompanionBeat? { CompanionTraining.rhythm(intervals) }
    private var liveBeat: CompanionTraining.Beat?
    private var lastLiveLine: Date?
    private var contextualLine: Encouragement?
    private var lastRepTime: Date?
    private var encouragementDeck: [Encouragement] = []
    private var lastEncouragement: Encouragement?
    private var audioActive = false
    private var interruptions: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        companionSpeaker = CompanionSpeaker(defaults: defaults)
        super.init()
        companionSpeaker.canPlay = { [weak self] in
            guard let self else { return false }
            return !self.audioActive && self.playing == nil && self.previewingClip == nil
        }
        companionSpeaker.counting = { [weak self] in self?.playing == .count }
        synthesizer.delegate = self
        interruptions = NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] notification in
                guard notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
                        AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.stop() }
            }
    }

    func updateWorkout(from previous: LiveWorkoutState?, to current: LiveWorkoutState, freshRep: Bool = true) {
        let sameSet = previous?.id == current.id && previous?.exercise == current.exercise && previous?.group == current.group
        if previous?.phase == .resting && (!sameSet || current.phase != .resting || previous?.activityAt != current.activityAt) {
            companionSpeaker.stop()
        }
        currentExercise = current.exercise
        if !sameSet || current.phase != .training { guidanceForCount = nil }
        // Sampling warnings can coexist with valid reps. A heart-only frame must not erase one.
        if !sameSet || (current.phase != .training && current.phase != .review) {
            queuedPrompts.removeAll { $0.kind == .count }
        }
        if !sameSet || (previous?.phase != current.phase && current.phase != .resting) ||
            (current.phase == .training && previous?.activityAt != current.activityAt) {
            queuedPrompts.removeAll { $0.kind == .advice }
            if playing == .advice { stop() }
        }
        if previous?.id != current.id {
            stop()
            repsUntilEncouragement = Int.random(in: 3...4)
        }
        if !sameSet || current.phase != .training {
            liveBeat = nil
            contextualLine = nil
            encouragementDue = false
            intervals.removeAll()
            if !sameSet || (current.phase != .resting && current.phase != .idle) { lastRepTime = nil }
            if playing == .encouragement { stop() }
        }
        guard current.phase == .training else { return }
        guard let marker = current.liveRepetition, marker != previous?.liveRepetition else {
            if previous?.repetitions != current.repetitions {
                lastRepTime = nil
                intervals.removeAll()
                contextualLine = nil
            }
            return
        }
        contextualLine = nil
        liveBeat = nil
        guidanceForCount = nil
        guard freshRep else {
            lastRepTime = nil
            intervals.removeAll()
            encouragementDue = false
            return
        }
        if sameSet, current.repetitions == (previous?.repetitions ?? 0) + 1, let lastRepTime {
            let dt = current.activityAt.timeIntervalSince(lastRepTime)
            if dt >= 10 {
                contextualLine = .backAgain
                intervals.removeAll()
            } else if (0.4..<10).contains(dt) {
                intervals.append(dt)
                intervals = Array(intervals.suffix(3))
                if intervals.count == 3 {
                    if rhythm == .slower { contextualLine = .slower }
                    else if rhythm == .steady {
                        switch current.exercise {
                        case .benchPress: contextualLine = lastEncouragement == .benchBeat ? .pressSteady : .benchBeat
                        case .squat: contextualLine = lastEncouragement == .squatBeat ? .squatSteady : .squatBeat
                        case .deadlift: contextualLine = lastEncouragement == .deadliftBeat ? .pace : .deadliftBeat
                        case .overheadPress: contextualLine = lastEncouragement == .barPressBeat ? .pressSteady : .barPressBeat
                        case .dumbbellShoulderPress: contextualLine = lastEncouragement == .shoulderBeat ? .pressSteady : .shoulderBeat
                        case .barbellRow: contextualLine = lastEncouragement == .rowBeat ? .pace : .rowBeat
                        case .bicepCurl: contextualLine = lastEncouragement == .curlBeat ? .curlSteady : .curlBeat
                        case .crunch, .russianTwist: contextualLine = .pace
                        case .hammerCurl: contextualLine = lastEncouragement == .hammerBeat ? .curlSteady : .hammerBeat
                        case .frontRaise: contextualLine = lastEncouragement == .frontBeat ? .raiseSteady : .frontBeat
                        case .lateralRaise: contextualLine = lastEncouragement == .lateralBeat ? .raiseSteady : .lateralBeat
                        case .bulgarianSplitSquat: contextualLine = lastEncouragement == .splitBeat ? .squatSteady : .splitBeat
                        }
                    }
                }
            } else { intervals.removeAll() }
        } else { intervals.removeAll() }
        lastRepTime = current.activityAt
        // Share the encouragement slots instead of adding another voice between fast reps.
        if current.exercise.canStartWorkout, (3...9).contains(current.repetitions) {
            guidanceForCount = current.exercise
        }
        if current.group > 1, current.repetitions >= 3, current.repetitions == current.previousSetReps {
            contextualLine = .matchedSet
        } else if current.group > 1, let prior = current.previousSetReps, prior >= 3, current.repetitions == prior + 1 {
            contextualLine = .surpassedSet
        } else if current.repetitions == 10 || current.repetitions == 20 {
            contextualLine = current.repetitions == 10 ? .tenReps : .twentyReps
        } else if current.group > 1, current.previousSetReps != nil, current.repetitions == 1 {
            contextualLine = .firstSetBack
        }
    }

    private func enabled(_ category: String) -> Bool {
        defaults.object(forKey: "training.voice." + category) as? Bool ?? true
    }

    private func takeEncouragement() -> Prompt? {
        guard encouragementDue else { return nil }
        encouragementDue = false
        repsUntilEncouragement = Int.random(in: 5...8)
        if let event = liveBeat {
            liveBeat = nil
            guard event.end > .now, companionSpeaker.enabled else { return nil }
            let actor = defaults.string(forKey: CompanionCharacter.selectionKey)
                .flatMap(CompanionCharacter.init(rawValue:)) ?? .defaultCharacter
            let key = event.key(actor)
            if CompanionSpeaker.trainingClip(key) != nil {
                lastLiveLine = .now
                return Prompt(key, Bundle.main.localizedString(forKey: key, value: nil, table: "Companion"), kind: .encouragement)
            }
        }
        if enabled("form"), let exercise = guidanceForCount,
           !enabled("encouragement") || ![.matchedSet, .surpassedSet, .slower, .backAgain].contains(contextualLine),
           let hint = promptFactory.formPrompt(for: exercise) {
            return hint
        }
        guard enabled("encouragement") else { return nil }
        if encouragementDeck.isEmpty {
            encouragementDeck = Encouragement.neutral.shuffled()
            if encouragementDeck.last == lastEncouragement {
                encouragementDeck.swapAt(0, encouragementDeck.count - 1)
            }
        }
        let line: Encouragement
        if let contextualLine, contextualLine != lastEncouragement || contextualLine == .matchedSet {
            line = contextualLine
        } else {
            switch contextualLine {
            case .pressSteady, .curlSteady, .raiseSteady, .squatSteady: line = .rhythm
            case .slower: line = .easy
            default: line = encouragementDeck.removeLast()
            }
        }
        lastEncouragement = line
        return Prompt("encourage-\(line.rawValue)", line.text, kind: .encouragement)
    }

    func speak(_ cue: LiveWorkoutCue, audible: Bool, duringTraining: Bool,
               milestone: LiveWorkoutCue? = nil, repetitionAt: Date? = nil,
               beat: CompanionTraining.Beat? = nil) {
        switch cue {
        case .restAdvice, .rest, .rest60, .rest90, .rest120, .continueAfterRest:
            guard enabled("rest"), playing != .count, playing != .completion else { return }
        case .dailyGoal, .plannedExercise, .plannedSet:
            guard enabled("encouragement") else { return }
        default: break
        }
        if !audible, case .finish(let exercises?, _) = cue {
            showCaption(exercises.map(\.completionText).joined(separator: " "))
            return
        }
        if audible { loadVoiceIfNeeded() }
        var prompts = promptFactory.prompts(for: cue, clips: clips)
        if prompts.first?.kind == .count { prompts[0].repetitionAt = repetitionAt }
        if let milestone, enabled("encouragement") {
            prompts.append(promptFactory.prompt(for: milestone))
        } else if duringTraining, enabled("form"), let exercise = currentExercise, exercise.usesManualCounting {
            // Manual corrections never generate a live count. Coach at the start instead.
            switch cue {
            case .begin, .exercise, .group(_, nil):
                if let hint = promptFactory.formPrompt(for: exercise) { prompts.append(hint) }
            default: break
            }
        }
        guard let first = prompts.first else { return }
        if first.kind == .count && duringTraining {
            repsUntilEncouragement = max(0, repsUntilEncouragement - 1)
            encouragementDue = repsUntilEncouragement == 0 || contextualLine == .matchedSet || contextualLine == .tenReps || contextualLine == .twentyReps
            // Reuse the interruptible encouragement slot after the number.
            // Avoid queuing a second voice, even when counting is disabled.
            if let beat, audible, companionSpeaker.enabled, previewingClip == nil,
               !(intervals.count >= 2 && intervals.suffix(2).allSatisfy({ $0 < 1 })),
               lastLiveLine.map({ beat.date.timeIntervalSince($0) >= 5 }) ?? true {
                liveBeat = beat
                encouragementDue = true
            }
        } else {
            encouragementDue = false
        }
        if first.kind == .count && !enabled("count") {
            prompts.removeFirst()
            if prompts.isEmpty, let guidance = takeEncouragement() { prompts.append(guidance) }
            if prompts.isEmpty { showCaption(first.caption); return }
        }
        guard let next = prompts.first else { return }
        guard audible else {
            if let milestone = prompts.last, milestone.kind == .completion { showCaption(milestone.caption) }
            else if prompts.count > 1, let hint = prompts.last, hint.kind == .advice {
                showCaption(next.caption + " · " + hint.caption)
            }
            else if let line = takeEncouragement() { showCaption(next.caption + " · " + line.caption) }
            else { showCaption(next.caption) }
            return
        }
        if next.kind == .count || [.dailyGoal, .plannedSet, .plannedExercise].contains(cue),
           let playing, playing != .encouragement, playing != .advice {
            queuedPrompts.enqueueLive(prompts)
            return
        }
        cancelPlayback()
        queuedPrompts = prompts.dropFirst()
        play(next)
    }

    func stop() {
        companionSpeaker.stop()
        captionExpiry?.cancel()
        onCaption?(nil)
        encouragementDue = false
        cancelPlayback()
        releaseAudio()
    }

    func togglePreview(id: String, audio: Data) -> Bool {
        if previewingClip == id { stopPreview(); return true }
        if previewingClip != nil { cancelPlayback() }
        guard playing == nil, activateAudio() else { return false }
        guard playAudio(audio) else { releaseAudio(); return false }
        previewingClip = id
        return true
    }

    func stopPreview() {
        guard previewingClip != nil else { return }
        cancelPlayback()
        releaseAudio()
    }

    func stopWorkoutAudio(preservingCompletion: Bool = false) {
        guard previewingClip == nil, !(preservingCompletion && playing == .completion) else { return }
        stop()
    }

    private func activateAudio() -> Bool {
        companionSpeaker.stop()
        if audioActive { return true }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
            try session.setActive(true)
            audioActive = true
            return true
        } catch { return false }
    }

    private func play(_ prompt: Prompt) {
        guard activateAudio() else { showCaption(prompt.caption); return }
        guard prompt.isTimely(at: .now) else {
            LiveWorkoutLink.log.info("skipped expired count")
            playPendingOrRelease(completed: false)
            return
        }
        showCaption(prompt.caption)
        playing = prompt.kind
        if language.hasPrefix("zh"), prompt.kind == .encouragement, let data = CompanionSpeaker.trainingClip(prompt.clip) {
            if !playClip(Recording(key: prompt.clip, resource: "CompanionVoice-zh", data: data)) {
                playPendingOrRelease(completed: false)
            }
            return
        }
        let keys: [String]
        if clips.isEmpty {
            keys = []
        } else if clips[prompt.clip] != nil {
            keys = [prompt.clip]
        } else {
            keys = language.hasPrefix("zh") ? TrainingSpeechFragments.mandarinFragments(for: prompt.clip, in: clips)
                : TrainingSpeechFragments.numberFragments(for: prompt.clip, korean: language == "ko")
        }
        // Snapshot both the audio and its track key. Changing the selected
        // voice while a number plays must not splice two banks together.
        let audio = keys.compactMap { key -> Recording? in
            guard let data = clips[key], let loadedResource else { return nil }
            return Recording(key: key, resource: loadedResource, data: data)
        }
        if let first = audio.first, audio.count == keys.count {
            remainingAudio = audio.dropFirst()
            if playClip(first) {
                if let at = prompt.repetitionAt {
                    LiveWorkoutLink.log.info("count audio started event_ms=\(-at.timeIntervalSinceNow * 1_000)")
                }
                return
            }
            remainingAudio = []
        }
        let utterance = AVSpeechUtterance(string: prompt.fallback)
        utterance.voice = fallbackVoice
        utterance.rate = prompt.kind == .count ? 0.50 : 0.45
        utterance.pitchMultiplier = 0.97
        speechRepetitionAt = prompt.repetitionAt
        currentSpeech = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    // Bind each fragment separately. A preview or speech synthesizer fallback
    // has no matching timeline and must never borrow the preceding one.
    private func playClip(_ recording: Recording) -> Bool {
        guard playAudio(recording.data), let player else { return false }
        companionSpeaker.followTraining(player, resource: recording.resource, clip: recording.key)
        return true
    }

    private func playAudio(_ data: Data) -> Bool {
        guard let next = try? AVAudioPlayer(data: data) else { return false }
        next.delegate = self
        player = next
        if next.play() { return true }
        player = nil
        return false
    }

    private func cancelPlayback() {
        if previewingClip != nil { previewingClip = nil }
        playing = nil
        queuedPrompts = []
        remainingAudio = []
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
        if completed, let part = remainingAudio.popFirst(), playClip(part) { return }
        remainingAudio = []
        let finishedCount = completed && playing == .count
        playing = nil
        if let next = queuedPrompts.popFirst() { play(next); return }
        // Skip optional chatter when the next rep is already imminent or
        // a rep followed an earlier cue before its audio could finish.
        if finishedCount, encouragementDue, intervals.count >= 2,
           intervals.suffix(2).allSatisfy({ $0 < 1.0 }) {
            encouragementDue = false
            repsUntilEncouragement = max(2, repsUntilEncouragement)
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
            if previewingClip != nil {
                previewingClip = nil
                releaseAudio()
                return
            }
            playPendingOrRelease(completed: completed)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        let start = Date()
        Task { @MainActor in
            guard currentSpeech == id, let at = speechRepetitionAt else { return }
            LiveWorkoutLink.log.info("count speech started event_ms=\(start.timeIntervalSince(at) * 1_000)")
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
}
#endif
