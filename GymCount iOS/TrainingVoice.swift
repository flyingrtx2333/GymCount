#if GYMCOUNT_SYNC
import Foundation
import Combine
@preconcurrency import AVFoundation

enum MandarinCoachingVoice: String, CaseIterable {
    case original
    case xiaoY = "bufeiyan" // Keep the preference saved by earlier builds.

    static let preferenceKey = "training.live.mandarinVoice"

    var title: String {
        switch self {
        case .original: String(localized: "默认女声")
        case .xiaoY: String(localized: "小Y")
        }
    }

    private var suffix: String { self == .original ? "zh" : "zh-xiaoy" }
    var resource: String { "TrainingAudio-" + suffix }
    var coachingResource: String { "TrainingCoach-" + suffix }

    // Use one voice for counts, form cues and rest reminders in training and preview.
    func recordings() throws -> [String: Data] {
        var bank = try TrainingVoice.loadRecordings(named: resource)
        if let coaching = try? TrainingVoice.loadRecordings(named: coachingResource) {
            bank.merge(coaching) { original, _ in original }
        }
        return bank
    }

    static let available = allCases.filter { Bundle.main.url(forResource: $0.resource, withExtension: "json") != nil }

    static func resolve(_ saved: String?) -> Self {
        guard let saved, let choice = Self(rawValue: saved), available.contains(choice) else { return .original }
        return choice
    }
}

extension LiveWorkoutState.ExerciseTotal {
    var completionText: String {
        let name = exercise.recordName
        return reps == 1 ? String(localized: "完成，\(name) 1 次。") : String(localized: "完成，\(name) \(reps) 次。")
    }
}

@MainActor
final class TrainingVoice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    enum Encouragement: String, CaseIterable {
        case tenReps, twentyReps, surpassedSet, firstSetBack
        case rhythm, nice, steady, going
        case lovely, justRight, pace, strongSet, yourPace
        case easy, greatRep, breathe, steadyNow, focus
        case inGroove, eachRep, goodSet, withYou, bravo
        case oneByOne, ownRhythm, cheer, keepItUp, energy

        case benchBeat, squatBeat, deadliftBeat, barPressBeat, shoulderBeat, rowBeat, curlBeat, hammerBeat, frontBeat, lateralBeat, splitBeat
        case pressSteady, curlSteady, squatSteady, raiseSteady, slower, backAgain, matchedSet

        static let neutral: [Self] = [.nice, .steady, .going, .lovely, .yourPace, .greatRep, .breathe, .focus, .eachRep, .goodSet, .withYou, .bravo, .oneByOne, .cheer, .keepItUp, .energy, .justRight, .pace, .strongSet, .easy, .steadyNow, .inGroove, .ownRhythm, .rhythm]
        var text: String {
            switch self {
            case .tenReps: String(localized: "这一组十次了！")
            case .twentyReps: String(localized: "这一组已经二十次了。")
            case .surpassedSet: String(localized: "比上一组多一次了！")
            case .firstSetBack: String(localized: "新的一组，开了个好头。")
            case .benchBeat: String(localized: "卧推节奏正好，保持住。")
            case .squatBeat: String(localized: "深蹲一下一下，节奏真稳。")
            case .deadliftBeat: String(localized: "这组硬拉，节奏很稳。")
            case .barPressBeat: String(localized: "杠铃推举，保持这个节奏。")
            case .shoulderBeat: String(localized: "哑铃推举，一下一下跟上了。")
            case .rowBeat: String(localized: "这几下划船节奏很好。")
            case .curlBeat: String(localized: "哑铃弯举，就照这个节奏来。")
            case .hammerBeat: String(localized: "锤式弯举，这几下很有节奏。")
            case .frontBeat: String(localized: "前平举，保持这几下的节奏。")
            case .lateralBeat: String(localized: "侧平举，这组节奏真稳。")
            case .splitBeat: String(localized: "分腿蹲，这几下节奏正好。")
            case .pressSteady: String(localized: "这几下推得很稳。")
            case .curlSteady: String(localized: "弯举节奏很好。")
            case .squatSteady: String(localized: "这几下深蹲节奏很好。")
            case .raiseSteady: String(localized: "平举节奏很稳。")
            case .slower: String(localized: "慢一点也好，按自己的节奏。")
            case .backAgain: String(localized: "好，接上了。")
            case .matchedSet: String(localized: "追平上一组了！")
            case .rhythm: String(localized: "加油，保持节奏！")
            case .nice: String(localized: "做得好！")
            case .steady: String(localized: "稳稳来！")
            case .going: String(localized: "继续加油！")
            case .lovely: String(localized: "漂亮！")
            case .justRight: String(localized: "对，就这样！")
            case .pace: String(localized: "节奏不错！")
            case .strongSet: String(localized: "这组有劲儿！")
            case .yourPace: String(localized: "按你的节奏来。")
            case .easy: String(localized: "慢慢来，不着急。")
            case .greatRep: String(localized: "这一下很棒！")
            case .breathe: String(localized: "呼吸放轻松。")
            case .steadyNow: String(localized: "稳住，漂亮！")
            case .focus: String(localized: "专注眼前这一下。")
            case .inGroove: String(localized: "找到感觉了！")
            case .eachRep: String(localized: "每一下都算数。")
            case .goodSet: String(localized: "练得不错！")
            case .withYou: String(localized: "我陪你练。")
            case .bravo: String(localized: "好样的！")
            case .oneByOne: String(localized: "一个一个来。")
            case .ownRhythm: String(localized: "对，保持这个速度。")
            case .cheer: String(localized: "给自己点个赞！")
            case .keepItUp: String(localized: "真棒，继续！")
            case .energy: String(localized: "好，有力量！")
            }
        }
    }

    private struct Prompt {
        enum Kind { case message, count, encouragement, completion, advice }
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
    private let defaults: UserDefaults
    private(set) var loadedResource: String?
    private var clips: [String: Data] = [:]
    private var coach = TrainingCoach()
    private var currentExercise: ExerciseType?
    private var guidanceForCount: ExerciseType?
    @Published private(set) var previewingClip: String?

    nonisolated static func loadRecordings(named resource: String) throws -> [String: Data] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([String: Data].self, from: Data(contentsOf: url))
    }

    private func loadVoiceIfNeeded() {
        let mandarin = language.hasPrefix("zh")
            ? MandarinCoachingVoice.resolve(defaults.string(forKey: MandarinCoachingVoice.preferenceKey)) : nil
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
    private var queuedPrompts: ArraySlice<Prompt> = []
    private var remainingAudio: ArraySlice<Data> = []
    private var playing: Prompt.Kind?
    private var repsUntilEncouragement = Int.random(in: 3...4)
    private var encouragementDue = false
    private var intervals: [TimeInterval] = []
    private var contextualLine: Encouragement?
    private var lastRepTime: Date?
    private var encouragementDeck: [Encouragement] = []
    private var lastEncouragement: Encouragement?
    private var audioActive = false
    private var interruptions: AnyCancellable?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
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
        currentExercise = current.exercise
        if !sameSet || current.phase != .training { guidanceForCount = nil }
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
                    let baseline = (intervals[0] + intervals[1]) / 2
                    if max(intervals[0], intervals[1]) <= min(intervals[0], intervals[1]) * 1.4, dt > baseline * 1.5 { contextualLine = .slower }
                    else if intervals.max()! <= intervals.min()! * 1.25 {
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
        if enabled("form"), let exercise = guidanceForCount,
           !enabled("encouragement") || ![.matchedSet, .surpassedSet, .slower, .backAgain].contains(contextualLine),
           let hint = formPrompt(for: exercise) {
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

    func speak(_ cue: LiveWorkoutCue, audible: Bool, duringTraining: Bool, milestone: LiveWorkoutCue? = nil) {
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
        var prompts = prompts(for: cue)
        if let milestone, enabled("encouragement") {
            prompts.append(prompt(for: milestone))
        } else if duringTraining, enabled("form"), let exercise = currentExercise, exercise.usesManualCounting {
            // Manual corrections never generate a live count. Coach at the start instead.
            switch cue {
            case .begin, .exercise, .group(_, nil):
                if let hint = formPrompt(for: exercise) { prompts.append(hint) }
            default: break
            }
        }
        guard let first = prompts.first else { return }
        if first.kind == .count && duringTraining {
            repsUntilEncouragement = max(0, repsUntilEncouragement - 1)
            encouragementDue = repsUntilEncouragement == 0 || contextualLine == .matchedSet || contextualLine == .tenReps || contextualLine == .twentyReps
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
            // Watch updates can arrive in a burst. Speak every accepted count in order.
            queuedPrompts.append(contentsOf: prompts)
            return
        }
        cancelPlayback()
        queuedPrompts = prompts.dropFirst()
        play(next)
    }

    func stop() {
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
        showCaption(prompt.caption)
        guard activateAudio() else { return }
        playing = prompt.kind
        let audio: [Data]
        if let data = clips[prompt.clip] {
            audio = [data]
        } else {
            let keys = language.hasPrefix("zh") ? Self.mandarinFragments(for: prompt.clip, in: clips)
                : Self.numberFragments(for: prompt.clip, korean: language == "ko")
            let parts = keys.compactMap { clips[$0] }
            audio = parts.count == keys.count ? parts : []
        }
        if let first = audio.first {
            remainingAudio = audio.dropFirst()
            if playAudio(first) { return }
            remainingAudio = []
        }
        let utterance = AVSpeechUtterance(string: prompt.fallback)
        utterance.voice = fallbackVoice
        utterance.rate = prompt.kind == .count ? 0.50 : 0.45
        utterance.pitchMultiplier = 0.97
        currentSpeech = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    private func playAudio(_ data: Data) -> Bool {
        guard let next = try? AVAudioPlayer(data: data) else { return false }
        next.delegate = self
        player = next
        if next.play() { return true }
        player = nil
        return false
    }

    // A long set or workout can exceed the ranges recorded as complete phrases.
    // Speak the number and units with word pieces from the same offline voice.
    static func mandarinFragments(for key: String, in bank: [String: Data]) -> [String] {
        let pair = key.split(separator: "-", maxSplits: 1)
        guard pair.count == 2, let n = Int(pair[1]), n >= 0,
              ["count", "group", "reps", "finish"].contains(pair[0]) else { return [] }
        if pair[0] == "finish", bank["reps-\(n)"] != nil {
            return ["finish-prefix", "reps-\(n)"]
        }
        let symbols: [Character: String] = [
            "〇": "number-zero", "零": "number-zero", "一": "count-1", "二": "count-2",
            "三": "count-3", "四": "count-4", "五": "count-5", "六": "count-6",
            "七": "count-7", "八": "count-8", "九": "count-9", "十": "count-10",
            "百": "number-hundred", "千": "number-thousand", "万": "number-wan", "亿": "number-yi",
        ]
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.numberStyle = .spellOut
        let words = formatter.string(from: NSNumber(value: n)) ?? ""
        let keys = words.compactMap { symbols[$0] }
        // ICU switches to decimal notation above its spell-out limit.
        let number = !keys.isEmpty && keys.count == words.count ? keys : String(n).map {
            $0 == "0" ? "number-zero" : "count-\($0)"
        }
        switch pair[0] {
        case "group": return ["set-prefix"] + number + ["set-unit"]
        case "reps": return number + ["rep-unit"]
        case "finish": return ["finish-prefix"] + number + ["rep-unit"]
        default: return number
        }
    }

    static func numberFragments(for key: String, korean: Bool) -> [String] {
        let pair = key.split(separator: "-", maxSplits: 1)
        guard pair.count == 2, let n = Int(pair[1]), n >= 0,
              ["count", "group", "reps", "finish"].contains(pair[0]) else { return [] }
        var number: [String] = []
        var rest = n
        if n >= 100_000 {
            number = String(n).map { digit in
                if korean { return "number-\(digit)" }
                return digit == "0" ? "number-zero" : "count-\(digit)"
            }
        } else if korean {
            for (place, clip) in [(10000, "wan"), (1000, "thousand"), (100, "hundred"), (10, "ten")] {
                let digit = rest / place
                if digit > 1 { number.append("number-\(digit)") }
                if digit > 0 { number.append("number-" + clip) }
                rest %= place
            }
            if rest > 0 || n == 0 { number.append("number-\(rest)") }
        } else {
            for (place, clip) in [(1000, "thousand"), (100, "hundred")] {
                if rest >= place { number += ["count-\(rest / place)", "number-" + clip] }
                rest %= place
            }
            if rest > 0 { number.append("count-\(rest)") }
            if n == 0 { number.append("number-zero") }
        }
        switch pair[0] {
        case "group": return korean ? number + ["set-unit"] : ["set-prefix"] + number
        case "reps": return number + ["rep-unit"]
        case "finish": return ["finish-prefix"] + number + ["rep-unit"]
        default: return number
        }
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
        if completed, let part = remainingAudio.popFirst(), playAudio(part) { return }
        remainingAudio = []
        let finishedCount = completed && playing == .count
        playing = nil
        if let next = queuedPrompts.popFirst() { play(next); return }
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
                guard clips[intro] != nil else {
                    return [Prompt("", item.completionText, kind: .completion)]
                }
                return [Prompt(intro, item.exercise.recordName, kind: .completion),
                        Prompt(quantity, String(localized: "\(item.reps) 次"), kind: .completion)]
            }
        }
        return [prompt(for: cue)]
    }

    private var nextVariant: [String: Int] = [:]

    private func coachingPrompt(_ key: String) -> Prompt? {
        guard let text = TrainingCoach.Catalog.bundled.text(key, language: language) else { return nil }
        return Prompt("coach-" + key, text, kind: .advice)
    }

    private func formPrompt(for exercise: ExerciseType) -> Prompt? {
        coach.draw(for: exercise).flatMap { coachingPrompt($0) }
    }

    private func restPrompt(_ stage: RestAdvice, seconds: Int) -> Prompt {
        let key = switch stage {
        case .suggest: "rest\(seconds)"
        case .prepare: "soon"
        case .ready: "ready"
        }
        return coachingPrompt(key) ?? prompt(for: .rest)
    }

    private func variation(_ options: [Prompt]) -> Prompt {
        let key = options[0].clip
        let index = nextVariant[key] ?? Int.random(in: options.indices)
        nextVariant[key] = (index + 1) % options.count
        return options[index]
    }

    private func prompt(for cue: LiveWorkoutCue) -> Prompt {
        switch cue {
        case .restAdvice(let stage, let seconds): restPrompt(stage, seconds: seconds)
        case .begin(let exercise): .init("begin-\(exercise.rawValue)", String(localized: "开始。\(exercise.recordName)。"))
        case .exercise(let exercise): .init("exercise-\(exercise.rawValue)", exercise.recordName)
        case .count(let reps): count(reps)
        case .group(let group, let firstRep):
            firstRep.map(count) ?? .init("group-\(group)", String(localized: "第 \(group) 组。"))
        case .plannedSet: .init("plan-set", String(localized: "计划中的一组完成了。"), kind: .completion)
        case .plannedExercise: .init("plan-exercise", String(localized: "这个动作的计划组数全部完成了。"), kind: .completion)
        case .dailyGoal: variation([.init("daily-goal", String(localized: "今天的训练目标完成了！"), kind: .completion),
            Prompt("daily-goal-alt1", String(localized: "达标了！今天的目标完成。"), kind: .completion),
            Prompt("daily-goal-alt2", String(localized: "今天练到目标了，做得好！"), kind: .completion),
            Prompt("daily-goal-alt3", String(localized: "今天的训练目标，拿下了！"), kind: .completion)])
        case .rest60: variation([.init("rest-60-1", String(localized: "休息一分钟了，准备好就开始下一组。")),
            Prompt("rest-60-2", String(localized: "一分钟到了，调整呼吸，再接着练。")),
            Prompt("rest-60-3", String(localized: "已经歇了一分钟，下一组准备好了吗？"))])
        case .rest90: variation([.init("rest-90-1", String(localized: "九十秒了，按自己的节奏继续。")),
            Prompt("rest-90-2", String(localized: "休息一分半了，准备好了就接着练。")),
            Prompt("rest-90-3", String(localized: "歇了九十秒，下一组可以开始了吗？"))])
        case .rest120: variation([.init("rest-120-1", String(localized: "休息两分钟了，准备好就继续训练。")),
            Prompt("rest-120-2", String(localized: "两分钟到了，下一组准备好了吗？")),
            Prompt("rest-120-3", String(localized: "已经歇了两分钟，感觉怎么样？"))])
        case .continueAfterRest: variation([.init("rest-thirty", String(localized: "已休息三十秒，可以继续训练了。")),
            Prompt("rest-thirty-alt1", String(localized: "休息半分钟了，准备好就开始下一组。")),
            Prompt("rest-thirty-alt2", String(localized: "三十秒到了，按自己的节奏接着练。")),
            Prompt("rest-thirty-alt3", String(localized: "已经歇了三十秒，下一组准备好了吗？"))])
        case .rest: variation([.init("rest", String(localized: "这组不错，休息一下。")),
            Prompt("rest-alt1", String(localized: "这组先歇一下。")),
            Prompt("rest-alt2", String(localized: "休息一下，下一组再接上。")),
            Prompt("rest-alt3", String(localized: "这几下记好了，歇会儿。"))])
        case .idle: variation([.init("idle", String(localized: "准备好了，再继续。")),
            Prompt("idle-alt1", String(localized: "休息得怎么样？准备好了就接着练。")),
            Prompt("idle-alt2", String(localized: "下一组，等你准备好。"))])
        case .pause: variation([.init("pause", String(localized: "已暂停。")),
            Prompt("pause-alt1", String(localized: "训练暂停了，按继续就能接上。")),
            Prompt("pause-alt2", String(localized: "已暂停，先歇会儿。"))])
        case .resume: variation([.init("resume", String(localized: "继续。")),
            Prompt("resume-alt1", String(localized: "回来了，继续这一组。")),
            Prompt("resume-alt2", String(localized: "训练恢复，按自己的节奏来。"))])
        case .review: variation([.init("review", String(localized: "看一下手表上的次数。")),
            Prompt("review-alt1", String(localized: "看一眼手表，核对这组次数。")),
            Prompt("review-alt2", String(localized: "这组做了几次？请在手表上确认。"))])
        case .finish(_, let total): .init("finish-\(total)", String(localized: "训练结束，共 \(total) 次。"), kind: .completion)
        }
    }
}
#endif
