#if GYMCOUNT_SYNC
import SwiftUI
import Combine
@preconcurrency import AVFoundation

@MainActor
final class PhoneLiveTraining: ObservableObject {
    enum Connection: Equatable {
        case checking, unpaired, notInstalled, waiting, connected, updateRequired

        var title: String {
            switch self {
            case .checking: String(localized: "正在连接手表…")
            case .unpaired: String(localized: "尚未配对手表")
            case .notInstalled: String(localized: "请安装手表应用")
            case .waiting: String(localized: "等待手表连接")
            case .connected: String(localized: "手表已连接")
            case .updateRequired: String(localized: "请更新手表上的健身计数器")
            }
        }
    }

    @Published private(set) var connection = Connection.checking
    @Published private(set) var workout: LiveWorkoutState?
    @Published private(set) var voiceEnabled: Bool
    let started = PassthroughSubject<Void, Never>()
    let motion = PhoneLiveMotion()
    private let defaults: UserDefaults
    private let voice = TrainingVoice()
    private var lastUpdate: TimeInterval = 0

    init(defaults: UserDefaults) {
        self.defaults = defaults
        voiceEnabled = defaults.object(forKey: "training.live.voice") as? Bool ?? true
    }

    func setConnection(_ connection: Connection) {
        guard self.connection != connection else { return }
        self.connection = connection
        if connection != .connected { voice.stop() }
        if connection == .unpaired || connection == .notInstalled { reset() }
    }

    func reset() {
        lastUpdate = 0
        workout = nil
        motion.selectWorkout(nil)
        voice.stop()
    }

    func receive(_ update: LiveWorkoutUpdate, announce: Bool, now: Date = Date()) {
        setConnection(.connected)
        guard update.sentAt > lastUpdate else { return }
        lastUpdate = update.sentAt
        let previous = workout
        guard let current = update.state else { reset(); lastUpdate = update.sentAt; return }
        guard current.phase != .finished || previous?.id == current.id else { return }
        motion.selectWorkout(current.id)
        if let rep = current.liveRepetition, previous?.liveRepetition != rep {
            motion.mark(id: rep, at: current.activityAt.timeIntervalSince1970)
        }
        if previous != current { workout = current }
        if previous?.id != current.id, current.phase != .finished { started.send() }
        let age = now.timeIntervalSince1970 - update.sentAt
        if announce, voiceEnabled, (-5...4).contains(age), let cue = LiveWorkoutCue.transition(from: previous, to: current) {
            voice.speak(cue.spokenText)
        }
    }

    func toggleVoice() {
        voiceEnabled.toggle()
        defaults.set(voiceEnabled, forKey: "training.live.voice")
        if !voiceEnabled { voice.stop() }
    }

    func previewVoice() {
        guard voiceEnabled else { return }
        voice.speak(String(localized: "一、二、三。保持节奏，加油。"))
    }
}

private extension LiveWorkoutCue {
    var spokenText: String {
        switch self {
        case .begin(let exercise): String(localized: "训练开始，\(exercise.recordName)。")
        case .exercise(let exercise): String(localized: "切换到\(exercise.recordName)。")
        case .count(let count):
            count.isMultiple(of: 5) ? String(localized: "\(count)，保持节奏。") : count.formatted(.number.grouping(.never))
        case .group(let group, let count):
            if let count {
                String(localized: "第 \(group) 组。") + count.formatted(.number.grouping(.never))
            } else {
                String(localized: "第 \(group) 组，加油。")
            }
        case .rest: String(localized: "这一组做得好，休息一下。")
        case .idle: String(localized: "已经五分钟没有检测到动作。准备好后继续训练。")
        case .pause: String(localized: "训练已暂停。")
        case .resume: String(localized: "继续训练。")
        case .review: String(localized: "请在手表上检查计数状态。")
        case .finish(let total): String(localized: "训练结束，共 \(total) 次。")
        }
    }
}

@MainActor
private final class TrainingVoice: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var currentUtterance: ObjectIdentifier?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String) {
        let audio = AVAudioSession.sharedInstance()
        do {
            // Duck music and pause spoken audio only for the length of the cue.
            try audio.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try audio.setActive(true)
        } catch {
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        utterance.voice = AVSpeechSynthesisVoice(language: language.hasPrefix("zh") ? "zh-CN" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        currentUtterance = ObjectIdentifier(utterance)
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }

    func stop() {
        guard currentUtterance != nil else { return }
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        completed(ObjectIdentifier(utterance))
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        completed(ObjectIdentifier(utterance))
    }

    nonisolated private func completed(_ id: ObjectIdentifier) {
        Task { @MainActor in
            guard currentUtterance == id else { return }
            currentUtterance = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

struct PhoneLiveTrainingView: View {
    @ObservedObject var live: PhoneLiveTraining
    let subscribe: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 52

    private var needsMotionPreview: Bool {
        scenePhase == .active && live.connection == .connected && live.workout?.phase != nil &&
            live.workout?.phase != .paused && live.workout?.phase != .saving && live.workout?.phase != .finished
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                RecordPageHeader(title: String(localized: "训练"), identifier: "live-training-heading") {
                    Button { live.toggleVoice() } label: {
                        Image(systemName: live.voiceEnabled ? "speaker.wave.2" : "speaker.slash")
                            .font(.body.weight(.medium))
                            .foregroundStyle(live.voiceEnabled ? Studio.accent : Studio.muted)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(live.voiceEnabled ? String(localized: "关闭训练语音") : String(localized: "开启训练语音"))
                    .accessibilityIdentifier("live-training-voice")
                }
                Divider().overlay(Studio.line)
                ScrollView {
                    Group {
                        if let workout = live.workout {
                            VStack(spacing: 12) {
                                active(workout)
                                if workout.phase != .finished {
                                    PhoneLiveWaveform(motion: live.motion, streaming: needsMotionPreview)
                                }
                            }
                        } else { waiting }
                    }
                    .frame(maxWidth: 540)
                    .padding(Studio.inset)
                    .frame(maxWidth: .infinity)
                }
            }
            .recordCanvasSpacing()
            .background(Studio.background)
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: needsMotionPreview) {
            guard needsMotionPreview else { subscribe(false); return }
            while !Task.isCancelled {
                subscribe(true)
                do { try await Task.sleep(for: .seconds(6)) } catch { return }
            }
        }
        .onDisappear { subscribe(false) }
    }

    private var waiting: some View {
        VStack(spacing: 12) {
            Image(systemName: "applewatch").font(.largeTitle.weight(.light)).foregroundStyle(Studio.accent)
                .accessibilityHidden(true)
            Text(waitingTitle).font(Studio.Fonts.section).multilineTextAlignment(.center)
                .accessibilityIdentifier("live-training-status")
            if live.voiceEnabled {
                Button(String(localized: "试听语音")) { live.previewVoice() }
                    .buttonStyle(StudioSecondaryButton())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var waitingTitle: String {
        switch live.connection {
        case .waiting, .connected: String(localized: "在 Apple Watch 上开始训练")
        default: live.connection.title
        }
    }

    private func active(_ workout: LiveWorkoutState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    exercise(workout).fixedSize()
                    Spacer(minLength: 0)
                    statusLabel(workout).fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) { exercise(workout); statusLabel(workout) }
            }
            Divider().overlay(Studio.line)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(workout.phase == .finished ? String(localized: "累计次数") : String(localized: "第 \(workout.group) 组"))
                        .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                    let reps = workout.phase == .finished ? workout.total : workout.repetitions
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(reps, format: .number.grouping(.never))
                            .font(.system(size: min(countSize, 104), weight: .semibold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.4)
                            .accessibilityLabel(Text(String(localized: "\(reps) 次")))
                            .accessibilityIdentifier("live-training-count")
                        Text(String(localized: "次")).font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if workout.phase != .finished {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "累计次数")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        Text(workout.total, format: .number.grouping(.never)).font(Studio.Fonts.metric).monospacedDigit()
                            .accessibilityIdentifier("live-training-total")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if live.connection == .connected && (workout.phase == .resting || workout.phase == .idle) {
                        timer(String(localized: "组间休息"), since: workout.activityAt)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
    }

    private func exercise(_ workout: LiveWorkoutState) -> some View {
        HStack(spacing: 7) {
            RecordExerciseLabel(exercise: workout.exercise, size: 27)
                .font(Studio.Fonts.section).accessibilityIdentifier("live-training-exercise")
            Text(workout.weight.formatted(.number.precision(.fractionLength(0...2))) + " " + String(localized: "公斤"))
                .font(Studio.Fonts.caption).monospacedDigit().foregroundStyle(Studio.muted)
        }
    }

    private func statusLabel(_ workout: LiveWorkoutState) -> some View {
        Text(status(workout)).font(Studio.Fonts.control)
            .foregroundStyle(live.connection == .connected ? Studio.accent : Studio.muted)
            .accessibilityIdentifier("live-training-status")
    }

    private func timer(_ title: String, since date: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            TimelineView(.periodic(from: date, by: 1)) { context in
                Text(Duration.seconds(max(0, context.date.timeIntervalSince(date))).formatted(.time(pattern: .minuteSecond)))
                    .font(Studio.Fonts.metric).monospacedDigit()
            }
            .accessibilityIdentifier("live-training-timer")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func status(_ workout: LiveWorkoutState) -> String {
        guard live.connection == .connected || workout.phase == .finished else { return live.connection.title }
        switch workout.phase {
        case .training: return String(localized: "训练中")
        case .resting: return String(localized: "组间休息")
        case .idle: return String(localized: "久未检测到动作")
        case .paused: return String(localized: "训练已暂停")
        case .review: return String(localized: "请在手表上核对计数")
        case .saving: return String(localized: "正在保存…")
        case .finished: return String(localized: "训练结束")
        }
    }
}
#endif
