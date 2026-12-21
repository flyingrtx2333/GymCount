#if GYMCOUNT_SYNC
import Charts
import SwiftUI
import Combine
import OSLog
#if canImport(FoundationModels)
import FoundationModels
#endif

@MainActor
final class PhoneLiveTraining: ObservableObject {
    enum Connection: Equatable {
        case checking, unpaired, notInstalled, waiting, connected, updateRequired

        var title: String {
            switch self {
            case .checking: String(localized: "正在连接手表…")
            case .unpaired: String(localized: "尚未配对手表")
            case .notInstalled, .waiting: String(localized: "等待手表连接")
            case .connected: String(localized: "手表已连接")
            case .updateRequired: String(localized: "请更新手表上的健身计数器")
            }
        }
    }

    @Published private(set) var connection = Connection.checking
    @Published private(set) var workout: LiveWorkoutState?
    @Published private(set) var heartRateSamples: [WorkoutReport.HeartRatePoint] = []
    @Published private(set) var voiceEnabled: Bool
    @Published private(set) var caption: String?
    @Published private(set) var previewingClip: String?
    var planMilestone: ((LiveWorkoutState?, LiveWorkoutState, Date) -> LiveWorkoutCue?)?
    var companionContext: ((LiveWorkoutState, Date) -> CompanionTraining.Context)?
    private(set) var companion = CompanionTraining()
    let started = PassthroughSubject<Void, Never>()
    let finished = PassthroughSubject<UUID, Never>()
    let motion = PhoneLiveMotion()
    let liveActivity: WorkoutLiveActivity
    private let defaults: UserDefaults
    private let voice: TrainingVoice
    var companionSpeaker: CompanionSpeaker { voice.companionSpeaker }
    private var lastUpdate: TimeInterval = 0
    private var lastAnnouncedRepetition: UUID?
    private var pendingBegin: UUID?
    private var finishedWorkoutID: UUID?
    private var restTask: Task<Void, Never>?
    private var restAnchor: (UUID, ExerciseType, Date)?
    private var deliveredRest: Set<RestAdvice> = []

    private func updateRestClock(_ state: LiveWorkoutState?, now: Date) {
        guard let state, state.hasRestClock == true, state.total > 0,
              state.phase == .training || state.phase == .resting else {
            restTask?.cancel()
            restTask = nil
            return
        }
        let anchor = (state.id, state.exercise, state.activityAt)
        if let restAnchor, restAnchor == anchor {
            if restTask != nil { return }
        } else {
            restAnchor = anchor
            deliveredRest.removeAll()
        }
        restTask?.cancel()
        // Let the Watch speak first. A sleeping display can delay its next packet.
        restTask = Task { [weak self] in
            for stage in RestAdvice.allCases {
                let due = stage.deadline(after: anchor.2, for: anchor.1)
                guard due >= now.addingTimeInterval(-1) else { continue }
                do { try await Task.sleep(for: .seconds(max(0, due.timeIntervalSinceNow + 0.85))) }
                catch { return }
                guard !Task.isCancelled, let self, self.connection == .connected,
                      let active = self.restAnchor, active == anchor else { return }
                guard (-1...4).contains(-due.timeIntervalSinceNow),
                      self.deliveredRest.insert(stage).inserted else { continue }
                self.voice.speak(.restAdvice(stage, seconds: anchor.1.recommendedRestSeconds),
                                 audible: self.voiceEnabled, duringTraining: false)
            }
        }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        voice = TrainingVoice(defaults: defaults)
        liveActivity = WorkoutLiveActivity(defaults: defaults)
        voiceEnabled = defaults.object(forKey: "training.live.voice") as? Bool ?? true
        voice.onCaption = { [weak self] text in self?.caption = text }
        voice.$previewingClip.assign(to: &$previewingClip)
    }

    func setConnection(_ connection: Connection) {
        guard self.connection != connection else { return }
        self.connection = connection
        if connection != .connected {
            companion = CompanionTraining()
            updateRestClock(nil, now: .now)
            voice.stopWorkoutAudio(preservingCompletion: true)
        }
        if connection == .unpaired || connection == .notInstalled { reset() }
        else if connection != .connected { liveActivity.connectionLost() }
    }

    func reset() {
        companion = CompanionTraining()
        updateRestClock(nil, now: .now)
        lastUpdate = 0
        pendingBegin = nil
        workout = nil
        heartRateSamples = []
        liveActivity.clear()
        motion.selectWorkout(nil)
        voice.stopWorkoutAudio(preservingCompletion: true)
    }

    @discardableResult
    func receive(_ update: LiveWorkoutUpdate, announce: Bool, now: Date = Date()) -> Bool {
        if let state = update.state, state.id == finishedWorkoutID, state.phase != .finished { return false }
        guard LiveWorkoutLink.accepts(stamp: update.sentAt, last: lastUpdate, sameState: update.state == workout)
        else { return false }
        let wasConnected = connection == .connected
        setConnection(.connected)
        guard update.sentAt > lastUpdate else {
            // The Watch reuses the timestamp when a status reply confirms an unchanged workout.
            if let state = update.state {
                if !wasConnected {
                    liveActivity.receive(state, at: now)
                    updateRestClock(state, now: now)
                }
                if announce, pendingBegin == state.id, (-5...4).contains(now.timeIntervalSince1970 - update.sentAt) {
                    pendingBegin = nil
                    voice.speak(.begin(state.exercise), audible: voiceEnabled, duringTraining: true)
                }
            }
            return true
        }
        lastUpdate = update.sentAt
        guard let current = update.state else { reset(); lastUpdate = update.sentAt; return true }
        apply(current, sentAt: update.sentAt, announce: announce, wasConnected: wasConnected, now: now)
        return true
    }

    // The durable record can arrive after the Watch has already ended the mirrored session.
    func confirmSavedWorkout(_ saved: WorkoutHistory, now: Date = .now) {
        guard let current = workout, current.id == saved.id, current.phase != .finished else { return }
        let finished = current.finishing(with: saved)
        guard finished.isValid else { return }
        apply(finished, sentAt: saved.date.addingTimeInterval(saved.duration).timeIntervalSince1970,
              announce: true, wasConnected: connection == .connected, now: now)
    }

    private func apply(_ current: LiveWorkoutState, sentAt: TimeInterval, announce: Bool, wasConnected: Bool, now: Date) {
        let previous = workout
        pendingBegin = nil
        liveActivity.receive(current, at: now)
        guard current.phase != .finished || previous?.id == current.id else { return }
        let age = now.timeIntervalSince1970 - sentAt
        let freshUpdate = (-5...4).contains(age)
        // A late snapshot still corrects the display, never the audio timeline.
        let freshRep = current.liveRepetition != nil && freshUpdate
            && TrainingPromptFactory.Prompt.timelyCount(at: current.activityAt, now: now)
        voice.updateWorkout(from: previous, to: current, freshRep: freshRep)
        let context = companionContext
        let beat = companion.update(from: previous, to: current, fresh: freshRep && wasConnected,
                                    rhythm: voice.rhythm, context: { context?(current,now) ?? .init() }, now: now)
        motion.selectWorkout(current.id)
        if let rep = current.liveRepetition, previous?.liveRepetition != rep {
            let latency = now.timeIntervalSince(current.activityAt) * 1_000
            LiveWorkoutLink.log.info("rep received event_ms=\(latency) transport_ms=\(age * 1_000) timely=\(freshRep)")
            motion.mark(id: rep, at: current.activityAt.timeIntervalSince1970)
        }
        if previous?.id != current.id || current.phase == .finished { heartRateSamples = [] }
        if current.phase != .finished { recordHeartRate(current, now: now) }
        if previous != current { workout = current }
        updateRestClock(current, now: now)
        if previous?.id != current.id, current.phase != .finished { started.send() }
        if current.phase == .finished, previous?.phase != .finished {
            finishedWorkoutID = current.id
            finished.send(current.id)
        }
        guard freshUpdate else { return }
        let cue = LiveWorkoutCue.transition(from: previous, to: current,
            allowLiveCount: freshRep && current.liveRepetition != lastAnnouncedRepetition)
        let isCount = switch cue {
        case .count, .group(_, .some): true
        default: false
        }
        if case .begin = cue, current.total > 0 { return }
        if !announce, !isCount {
            // An initial status reply can beat the matching push on the other transport.
            if case .begin = cue, current.total == 0 { pendingBegin = current.id }
            guard wasConnected else { return }
            switch cue {
            case .finish, .restAdvice, .continueAfterRest, .rest60, .rest90, .rest120, nil: break
            default: return
            }
        }
        if case .restAdvice(let stage, _) = cue {
            let deadline = stage.deadline(after: current.activityAt, for: current.exercise)
            guard (-1...4).contains(now.timeIntervalSince(deadline)),
                  current.hasRestClock != true || deliveredRest.insert(stage).inserted else { return }
        } else if let cue, [LiveWorkoutCue.continueAfterRest, .rest60, .rest90, .rest120].contains(cue) {
            // A paired older Watch may still send the old 30-second prompts.
            guard current.restReminderSeconds == current.exercise.recommendedRestSeconds,
                  let deadline = current.restReminderAt, (-1...4).contains(now.timeIntervalSince(deadline)) else { return }
        }
        let day = TrainingPlanCalendar.key(now, in: TrainingPlanCalendar.local)
        let prior = previous?.id == current.id ? previous : nil
        let progressChanged = current.liveRepetition != prior?.liveRepetition ||
            current.currentMovementDuration != prior?.currentMovementDuration
        var milestone: LiveWorkoutCue?
        if progressChanged, current.liveRepetition != nil, current.phase == .training || current.phase == .review,
           (-5...4).contains(now.timeIntervalSince(current.activityAt)) {
            milestone = planMilestone?(prior, current, now)
            if milestone == .dailyGoal {
                if defaults.integer(forKey: "training.voice.goalDay") == day { milestone = nil }
                else { defaults.set(day, forKey: "training.voice.goalDay") }
            }
        }
        guard let message = cue ?? milestone else { return }
        if isCount { lastAnnouncedRepetition = current.liveRepetition }
        voice.speak(message, audible: voiceEnabled, duringTraining: current.phase == .training,
                    milestone: cue == nil ? nil : milestone, repetitionAt: isCount ? current.activityAt : nil,
                    beat: isCount && milestone == nil ? beat : nil)
    }

    private func recordHeartRate(_ workout: LiveWorkoutState, now: Date) {
        guard let bpm = workout.heartRate, (1...300).contains(bpm),
              let date = workout.heartRateAt, date >= workout.startedAt,
              (-5...120).contains(now.timeIntervalSince(date)) else { return }
        let point = WorkoutReport.HeartRatePoint(date: date, bpm: bpm)
        var samples = heartRateSamples
        if let last = samples.last {
            guard date >= last.date, last != point else { return }
            if date == last.date { samples.removeLast() }
        }
        samples.append(point)
        heartRateSamples = Array(samples.filter { now.timeIntervalSince($0.date) <= 120 }.suffix(120))
    }

    func dismissFinishedWorkout() {
        if workout?.phase == .finished { workout = nil }
    }

    func toggleVoice() {
        voiceEnabled.toggle()
        defaults.set(voiceEnabled, forKey: "training.live.voice")
        if !voiceEnabled { voice.stopWorkoutAudio() }
    }

    func toggleVoicePreview(id: String, audio: Data) -> Bool {
        guard workout == nil else { return false }
        return voice.togglePreview(id: id, audio: audio)
    }

    func stopVoicePreview() { voice.stopPreview() }
}
#endif
