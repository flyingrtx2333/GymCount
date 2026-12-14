#if GYMCOUNT_SYNC
import Charts
import SwiftUI
import Combine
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
    let started = PassthroughSubject<Void, Never>()
    let finished = PassthroughSubject<UUID, Never>()
    let motion = PhoneLiveMotion()
    let liveActivity: WorkoutLiveActivity
    private let defaults: UserDefaults
    private let voice: TrainingVoice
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
            updateRestClock(nil, now: .now)
            voice.stopWorkoutAudio(preservingCompletion: true)
        }
        if connection == .unpaired || connection == .notInstalled { reset() }
        else if connection != .connected { liveActivity.connectionLost() }
    }

    func reset() {
        updateRestClock(nil, now: .now)
        lastUpdate = 0
        pendingBegin = nil
        workout = nil
        heartRateSamples = []
        liveActivity.clear()
        motion.selectWorkout(nil)
        voice.stopWorkoutAudio(preservingCompletion: true)
    }

    func receive(_ update: LiveWorkoutUpdate, announce: Bool, now: Date = Date()) {
        if let state = update.state, state.id == finishedWorkoutID, state.phase != .finished { return }
        let wasConnected = connection == .connected
        setConnection(.connected)
        guard update.sentAt > lastUpdate else {
            // The Watch reuses the timestamp when a status reply confirms an unchanged workout.
            if update.sentAt == lastUpdate, let state = update.state, state == workout {
                if !wasConnected {
                    liveActivity.receive(state, at: now)
                    updateRestClock(state, now: now)
                }
                if announce, pendingBegin == state.id, (-5...4).contains(now.timeIntervalSince1970 - update.sentAt) {
                    pendingBegin = nil
                    voice.speak(.begin(state.exercise), audible: voiceEnabled, duringTraining: true)
                }
            }
            return
        }
        lastUpdate = update.sentAt
        guard let current = update.state else { reset(); lastUpdate = update.sentAt; return }
        apply(current, sentAt: update.sentAt, announce: announce, wasConnected: wasConnected, now: now)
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
        // Allow a slightly delayed live rep, never replay an old status or stale milestones.
        let freshRep = current.liveRepetition != nil && (-5...6).contains(age)
            && (-5...6).contains(now.timeIntervalSince(current.activityAt))
        voice.updateWorkout(from: previous, to: current, freshRep: freshRep)
        motion.selectWorkout(current.id)
        if let rep = current.liveRepetition, previous?.liveRepetition != rep {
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
        guard freshUpdate || freshRep else { return }
        let cue = LiveWorkoutCue.transition(from: previous, to: current,
            allowLiveCount: freshRep && current.liveRepetition != lastAnnouncedRepetition)
        let isCount = switch cue {
        case .count, .group(_, .some): true
        default: false
        }
        guard freshUpdate || isCount else { return }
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
                    milestone: cue == nil ? nil : milestone)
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

private struct TrainingWelcome: View {
    let active: Bool
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var reminder: PhoneTrainingReminder
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var daysSinceTraining: Int?
    @State private var dayIndex = 0
    @State private var today = TrainingPlanActivity.Day()

    var body: some View {
        TrainingPlanGreeting(moment: .freeTraining(message), active: active) {
            VStack(alignment: .leading, spacing: 6) {
                Text("自由训练")
                    .font(Studio.Fonts.title.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("live-training-welcome")
                duration
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: store.historyRevision, initial: true) { refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refresh() }
    }

    private var duration: some View {
        let minutes = today.duration.map { ($0 / 60).rounded(.down).formatted(.number.grouping(.never)) }
            ?? (today.hasRecords ? "—" : "0")
        let goal = Double(reminder.goalMinutes * 60)
        let seconds = today.duration ?? 0
        var value = AttributedString(localized: "\(minutes)/\(reminder.goalMinutes) 分钟")
        value.font = Studio.Fonts.section
        if let slash = value.characters.firstIndex(of: "/") {
            value[value.startIndex..<slash].font = .largeTitle.bold()
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(value).monospacedDigit()
            StudioProgressBar(value: seconds, total: goal, tint: seconds >= goal ? Studio.success : Studio.accent)
                .background(Studio.ink.opacity(0.12), in: Capsule())
                .animation(RecordMotion.press(reduced: reduced), value: seconds)
            Text("动作时长").font(Studio.Fonts.caption).foregroundStyle(Studio.ink.opacity(0.8))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("动作时长"))
        .accessibilityValue(Text(value))
        .accessibilityIdentifier("free-training-duration")
    }

    private var message: String {
        let options: [String]
        switch daysSinceTraining {
        case nil:
            options = [String(localized: "欢迎来训练，从第一组开始吧。"), String(localized: "第一次来？先挑个喜欢的动作。"), String(localized: "准备好了，就从一组开始。")]
        case 0:
            options = [String(localized: "今天已经练过了，给自己一点掌声。"), String(localized: "今天的训练，已经记下啦。"), String(localized: "今天练过了，歇一歇也很好。")]
        case 1:
            options = [String(localized: "昨天练得不错，今天也按自己的节奏来。"), String(localized: "昨天的努力还在，今天慢慢来。"), String(localized: "昨天见过，今天又见面了。")]
        case let days?:
            options = [String(localized: "上次训练是 \(days) 天前，今天轻松来一组？"), String(localized: "先做个熟悉的动作，找找感觉。"), String(localized: "欢迎回来，按今天的状态来。")]
        }
        return options[dayIndex % options.count]
    }

    private func refresh() {
        let calendar = TrainingPlanCalendar.local
        let now = Date()
        let today = calendar.startOfDay(for: now)
        dayIndex = calendar.ordinality(of: .day, in: .era, for: today) ?? 0
        let records = store.history.filter { $0.startTime >= today && $0.startTime <= now }
        self.today = TrainingPlanActivity(records: records, now: now, calendar: calendar).day(on: now, in: calendar)
        daysSinceTraining = store.trainingDates.lazy.filter { $0 <= now }.max().flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day
        }
    }
}

struct PhoneLiveTrainingView: View {
    var companion = CompanionPreferences()
    @ObservedObject var live: PhoneLiveTraining
    let isSelected: Bool
    let subscribe: (Bool) -> Void
    let refreshConnection: () -> Void
    let start: (ExerciseType, () -> Void) async throws -> Void
    @State private var selectedExercise = ExerciseType.benchPress
    @State private var starting = false
    @State private var startingExercise: ExerciseType?
    @State private var startTask: Task<Void, Error>?
    @State private var startSent = false
    @State private var startError: String?
    @State private var freeTraining = false
    @State private var choosingExercise = false
    @State private var exerciseTags = ExerciseTagFilter()
    let end: (UUID) async throws -> Void
    @State private var confirmingEnd: UUID?
    @State private var ending = false
    @State private var endError: String?
    let openRecord: (UUID) -> Void
    let logSet: (ExerciseType, Date) -> Void
    let showRecords: (Date) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 94
    @ScaledMetric(relativeTo: .title2) private var totalSize: CGFloat = 38

    private var dataMotion: Animation? { RecordMotion.press(reduced: reduceMotion) }

    private var previewWorkoutID: UUID? {
        guard isSelected, scenePhase == .active, let workout = live.workout else { return nil }
        switch workout.phase {
        case .training, .resting, .idle, .review: return workout.id
        case .paused, .saving, .finished: return nil
        }
    }

    private var planStart: ((ExerciseType) async throws -> Void)? {
        guard ![.unpaired, .notInstalled, .updateRequired].contains(live.connection) else { return nil }
        return { exercise in try await startWithWatch(exercise) }
    }

    var body: some View {
        NavigationStack {
            if live.workout == nil {
                TrainingPlanHome(start: planStart,
                                 connectionDetail: waitingDetail, freeTraining: { freeTraining = true },
                                 logSet: logSet, showRecords: showRecords)
                    .navigationDestination(isPresented: $freeTraining) {
                        workoutScreen
                    }
            } else {
                workoutScreen
            }
        }
        .sheet(isPresented: $starting) {
            VStack(spacing: 16) {
                ProgressView().tint(Studio.accent).accessibilityHidden(true)
                Text(String(localized: "正在等待手表启动训练"))
                    .font(Studio.Fonts.modalTitle)
                    .foregroundStyle(Studio.ink)
                Text(String(localized: "在手表上打开健身计数器"))
                    .font(Studio.Fonts.body)
                    .foregroundStyle(Studio.muted)
                HStack(spacing: 12) {
                    if let exercise = startingExercise {
                        Button(String(localized: "手动补记")) {
                            cancelStarting()
                            logSet(exercise, .now)
                        }
                        .buttonStyle(StudioSecondaryButton())
                        .accessibilityIdentifier("watch-training-start-manual")
                    }
                    Button(String(localized: "取消")) { cancelStarting() }
                        .buttonStyle(StudioSecondaryButton())
                        .accessibilityIdentifier("watch-training-start-cancel")
                }
                .padding(.top, 4)
                .disabled(startSent)
            }
            .multilineTextAlignment(.center)
            .padding(Studio.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Studio.background)
            .presentationDetents([.medium])
            .interactiveDismissDisabled()
            .accessibilityIdentifier("watch-training-start-modal")
        }
        .alert(String(localized: "结束训练"), isPresented: Binding(get: { confirmingEnd != nil }, set: { if !$0 { confirmingEnd = nil } }), presenting: confirmingEnd) { id in
            Button(String(localized: "结束训练"), role: .destructive) {
                guard live.workout?.id == id, !ending else { return }
                ending = true
                endError = nil
                Task { @MainActor in
                    defer { ending = false }
                    do { try await end(id) } catch {
                        if live.workout?.id == id { endError = error.localizedDescription }
                    }
                }
            }.accessibilityIdentifier("confirm-end-workout")
            Button(String(localized: "取消"), role: .cancel) {}
        } message: { _ in
            if let total = live.workout?.total, total > 0 {
                Text(String(localized: "当前已记录 \(total) 次，结束后将保存本次训练。"))
            } else {
                Text(String(localized: "结束后将停止本次手表计数。"))
            }
        }
        .onChange(of: live.workout?.id) { _, id in
            confirmingEnd = nil
            endError = nil
            startError = nil
            if id != nil { freeTraining = false }
        }
        .task(id: previewWorkoutID) {
            guard previewWorkoutID != nil else { subscribe(false); return }
            while !Task.isCancelled {
                subscribe(true)
                let delay: Duration = live.motion.frames.isEmpty ? .seconds(1) : .seconds(6)
                do { try await Task.sleep(for: delay) } catch { return }
            }
        }
        .onDisappear { subscribe(false) }
    }

    private var workoutScreen: some View {
        VStack(spacing: 0) {
            if live.workout == nil {
                HStack(spacing: 12) {
                    Button { freeTraining = false; startError = nil } label: {
                        Label(String(localized: "今日训练"), systemImage: "chevron.backward")
                            .font(Studio.Fonts.section).foregroundStyle(Studio.accent)
                            .frame(minHeight: Studio.controlHeight)
                            .contentShape(Rectangle())
                    }.accessibilityLabel(String(localized: "今日训练")).accessibilityIdentifier("free-training-back")
                    Spacer(minLength: 0)
                    voiceButton
                }
                .padding(.horizontal, Studio.inset)
                .buttonStyle(RecordPressStyle())
            } else if live.workout?.phase == .finished {
                RecordPageHeader(title: String(localized: "训练完成"), identifier: "live-training-status") {
                    voiceButton
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Text(live.caption ?? String(localized: "训练"))
                        .font(Studio.Fonts.title)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("live-training-heading")
                    voiceButton
                }
                .padding(.horizontal, Studio.inset)
            }
            if live.workout != nil { Divider().overlay(Studio.line) }
            if let workout = live.workout, workout.phase == .finished {
                FinishedTrainingSummary(workout: workout, motion: live.motion, openRecord: openRecord,
                                        returnToTraining: live.dismissFinishedWorkout)
            } else if let workout = live.workout {
                liveContent(workout)
            } else {
                waiting
            }
        }
        .recordCanvasSpacing()
        .background(Studio.background)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var voiceButton: some View {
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

    private func liveContent(_ workout: LiveWorkoutState) -> some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 600 && !typeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: compact ? 10 : 12) {
                    active(workout)
                    LiveHeartRate(samples: live.heartRateSamples, connected: live.connection == .connected,
                                  height: compact ? 72 : 84)
                    if companion.isShown {
                        TrainingCompanion(workout: workout, connected: live.connection == .connected, motion: live.motion)
                            .id(workout.id)
                    }
                    Button { confirmingEnd = workout.id } label: {
                        Text("结束训练").frame(maxWidth: .infinity)
                    }.accessibilityIdentifier("end-workout").buttonStyle(StudioSecondaryButton()).disabled(ending || workout.phase == .saving)
                    if let endError { Text(endError).font(Studio.Fonts.caption) }
                }
                .frame(maxWidth: 540)
                .padding(.horizontal, Studio.inset)
                .padding(.vertical, compact ? 12 : Studio.inset)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var waiting: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 540
            let pinActions = !typeSize.isAccessibilitySize && viewport.size.height >= 400
            let icon: CGFloat = compact ? 64 : 88
            ScrollView {
                VStack(spacing: 0) {
                    TrainingWelcome(active: isSelected && !choosingExercise && !starting)
                    exercisePicker(icon: icon)
                    Rectangle().fill(Studio.line).frame(height: Studio.hairline)
                    connectionStatus(icon: icon)
                    if !pinActions { freeTrainingActions.padding(.vertical, 8) }
                }
                .padding(.horizontal, Studio.inset)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if pinActions {
                    freeTrainingActions
                        .padding(.horizontal, Studio.inset)
                        .padding(.vertical, 8)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                        .background(Studio.surface)
                }
            }
            .background(Studio.surface)
        }
        .sheet(isPresented: $choosingExercise) {
            ExerciseSelectionSheet(purpose: .training, selected: selectedExercise, tags: exerciseTags) { exercise, tags in
                exerciseTags = tags
                if let exercise { selectedExercise = exercise }
            }
        }
    }

    private func exercisePicker(icon: CGFloat) -> some View {
        let exercise = selectedExercise
        let details = ([exercise.equipment.title] + exercise.muscles.map(\.title)).joined(separator: " · ")
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        return Button { choosingExercise = true } label: {
            layout {
                RecordExerciseIcon(exercise: exercise, size: icon)
                VStack(alignment: .leading, spacing: 6) {
                    Text(exercise.recordName).font(Studio.Fonts.modalTitle).foregroundStyle(Studio.ink)
                    Text(details).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    Text("选择动作")
                    Image(systemName: "chevron.forward")
                }.font(Studio.Fonts.control).foregroundStyle(Studio.accent)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, icon > 64 ? 16 : 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioRowPressStyle())
        .disabled(starting)
        .accessibilityLabel(Text("选择动作"))
        .accessibilityValue(exercise.recordName)
        .accessibilityIdentifier("live-training-exercise-picker")
    }

    private func connectionStatus(icon: CGFloat) -> some View {
        let connected = live.connection == .connected
        return HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                TrainingReadyArtwork(connected: connected)
                    .frame(width: icon, height: icon * 0.9)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(live.connection.title).font(Studio.Fonts.section)
                        .accessibilityIdentifier("live-training-status")
                    if live.connection == .checking {
                        ProgressView().controlSize(.small).accessibilityHidden(true)
                    } else if connected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Studio.success).accessibilityHidden(true)
                    }
                }
                if let detail = startError ?? waitingDetail {
                    Text(detail)
                        .font(Studio.Fonts.body)
                        .foregroundStyle(startError == nil ? Studio.muted : Studio.warning)
                        .accessibilityIdentifier("live-training-guidance")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Studio.ink)
        .padding(.vertical, icon > 64 ? 16 : 8)
    }

    private var freeTrainingActions: some View {
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button(action: startSelectedExercise) {
                HStack(spacing: 8) {
                    if starting { ProgressView().tint(Studio.onAccent) }
                    else { Label(String(localized: "开始训练"), systemImage: "play.fill") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(StudioPrimaryButton())
            .disabled(starting || !selectedExercise.canStartWorkout
                      || [.unpaired, .notInstalled, .updateRequired].contains(live.connection))
            .accessibilityLabel(String(localized: "开始训练"))
            .accessibilityIdentifier("live-training-start")

            Button { logSet(selectedExercise, .now) } label: {
                Label(String(localized: "手动补记"), systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(StudioSecondaryButton())
            .overlay(Studio.accent.opacity(0.08).clipShape(RoundedRectangle(cornerRadius: Studio.controlRadius)).allowsHitTesting(false))
            .accessibilityIdentifier("free-training-manual")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @MainActor
    private func startWithWatch(_ exercise: ExerciseType) async throws {
        guard !starting else { return }
        startingExercise = exercise
        starting = true
        startSent = false
        let task = Task { @MainActor in
            try Task.checkCancellation()
            try await start(exercise) { startSent = true }
        }
        startTask = task
        defer {
            if startTask == task {
                startTask = nil
                starting = false
                startingExercise = nil
                startSent = false
            }
        }
        do { try await task.value }
        catch { if !task.isCancelled { throw error } }
    }

    private func cancelStarting() {
        guard !startSent else { return }
        startTask?.cancel()
        startTask = nil
        starting = false
        startingExercise = nil
    }

    private func startSelectedExercise() {
        guard !starting else { return }
        startError = nil
        Task { @MainActor in
            do { try await startWithWatch(selectedExercise) }
            catch is CancellationError { return }
            catch {
                startError = error.localizedDescription
                refreshConnection()
            }
        }
    }



    private var waitingDetail: String? {
        switch live.connection {
        case .connected, .checking: nil
        case .waiting: String(localized: "在手表上打开健身计数器")
        case .unpaired: String(localized: "打开 iPhone 上的 Watch App 完成配对。")
        case .notInstalled: String(localized: "若手表上没有健身计数器，可在手表 App Store 安装。")
        case .updateRequired: String(localized: "在手表的 App Store 搜索「健身计数器」。")
        }
    }

    private func active(_ workout: LiveWorkoutState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    exercise(workout).fixedSize()
                    Spacer(minLength: 0)
                    statusLabel(workout).fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) { exercise(workout); statusLabel(workout) }
            }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "第 \(workout.group) 组"))
                        .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                        .contentTransition(.opacity)
                        .animation(dataMotion, value: workout.group)
                    let reps = workout.repetitions
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(reps, format: .number.grouping(.never))
                            .font(.system(size: min(countSize, 140), weight: .semibold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.4)
                            .contentTransition(.numericText(value: Double(reps)))
                            .animation(dataMotion, value: reps)
                            .accessibilityLabel(Text(String(localized: "\(reps) 次")))
                            .accessibilityIdentifier("live-training-count")
                        Text(String(localized: "次")).font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.bottom, typeSize > .large ? 0 : -18)
                }
                .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
                if live.connection == .connected && (workout.phase == .resting || workout.phase == .idle) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "组间休息")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        timer(since: workout.activityAt)
                    }
                } else if workout.group > 1 {
                    VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "累计次数")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    Text(workout.total, format: .number.grouping(.never))
                        .font(.system(size: min(totalSize, 68), weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Studio.accent)
                        .contentTransition(.numericText(value: Double(workout.total)))
                        .animation(dataMotion, value: workout.total)
                        .accessibilityIdentifier("live-training-total")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func exercise(_ workout: LiveWorkoutState) -> some View {
        let name = Text(workout.exercise.recordName).font(Studio.Fonts.section)
        let detail = workout.exercise.usesManualCounting ? String(localized: "手动计数") : workout.exercise.equipment.title
        let weight = Text(workout.exercise.equipment == .bodyweight ? detail :
            workout.weight.formatted(.number.precision(.fractionLength(0...2))) + " " + String(localized: "公斤"))
            .font(Studio.Fonts.control).monospacedDigit().foregroundStyle(Studio.muted)
        return HStack(spacing: 10) {
            RecordExerciseIcon(exercise: workout.exercise, size: 44)
                .id(workout.exercise)
                .transition(.opacity)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    name.fixedSize()
                    Rectangle().fill(Studio.line).frame(width: Studio.hairline, height: 12)
                        .accessibilityHidden(true)
                    weight.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    name.fixedSize(horizontal: false, vertical: true)
                    weight
                }
            }
            .contentTransition(.opacity)
        }
        .animation(dataMotion, value: workout.exercise)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live-training-exercise")
    }

    private func statusLabel(_ workout: LiveWorkoutState) -> some View {
        let running = live.connection == .connected && workout.phase == .training
        return Text(status(workout)).font(Studio.Fonts.control)
            .foregroundStyle(running ? Studio.accent : Studio.muted)
            .contentTransition(.opacity)
            .animation(dataMotion, value: status(workout))
            .accessibilityIdentifier("live-training-status")
    }

    private func timer(since date: Date) -> some View {
        TimelineView(.periodic(from: date, by: 1)) { context in
            let elapsed = Duration.seconds(max(0, context.date.timeIntervalSince(date))).formatted(.time(pattern: .minuteSecond))
            Label {
                Text(elapsed).font(.system(size: min(totalSize, 68), weight: .semibold)).monospacedDigit().foregroundStyle(Studio.accent)
            } icon: {
                Image(systemName: "timer").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    .accessibilityHidden(true)
            }
            .accessibilityLabel(String(localized: "组间休息"))
            .accessibilityValue(elapsed)
        }
        .accessibilityIdentifier("live-training-timer")
    }

    private func status(_ workout: LiveWorkoutState) -> String {
        guard live.connection == .connected || workout.phase == .finished else { return live.connection.title }
        return workout.phase.title
    }
}

private struct LiveHeartRate: View {
    let samples: [WorkoutReport.HeartRatePoint]
    let connected: Bool
    let height: CGFloat
    @State private var waitingSince = Date()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { timeline in
            let visible = samples.filter { (-5...120).contains(timeline.date.timeIntervalSince($0.date)) }
            let latest = visible.last
            let age = latest.map { max(0, timeline.date.timeIntervalSince($0.date)) }
            let fresh = connected && (age ?? .infinity) <= 30
            let color = fresh ? Studio.heartRate : Studio.muted
            let bpm = latest?.bpm.formatted(.number.precision(.fractionLength(0)))
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent {
                    Text((bpm ?? "—") + " BPM").font(Studio.Fonts.metric.monospacedDigit())
                        .accessibilityIdentifier("live-heart-rate-value")
                } label: {
                    Label {
                        if let age, !fresh {
                            Text(String(localized: "上次心率 · \(Int(age)) 秒前"))
                                .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                        } else {
                            Text(String(localized: "心率")).font(Studio.Fonts.body)
                        }
                    } icon: {
                        Image(systemName: "heart.fill").foregroundStyle(color)
                    }
                }
                if !connected || (latest == nil && timeline.date.timeIntervalSince(waitingSince) >= 30) {
                    Text(connected ? String(localized: "暂无心率，请检查手表佩戴和心率读取权限。") : String(localized: "等待手表连接"))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let first = visible.first, let latest {
                    let upper = max(timeline.date, latest.date)
                    let lower = max(upper.addingTimeInterval(-120), min(first.date, upper.addingTimeInterval(-30)))
                    let values = visible.map(\.bpm)
                    let minBPM = max(0, (values.min() ?? latest.bpm) - 5)
                    let maxBPM = (values.max() ?? latest.bpm) + 5
                    Chart(segmented(visible), id: \.point.date) { sample in
                        LineMark(
                            x: .value("Time", sample.point.date),
                            y: .value("BPM", sample.point.bpm),
                            series: .value("Segment", sample.segment)
                        )
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(color)
                        PointMark(x: .value("Time", sample.point.date), y: .value("BPM", sample.point.bpm))
                            .symbolSize(sample.point.date == latest.date ? 24 : 8)
                            .foregroundStyle(color)
                    }
                    .chartXScale(domain: lower...upper)
                    .chartYScale(domain: minBPM...maxBPM)
                    .chartXAxis(.hidden)
                    .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                    .frame(height: height)
                    .accessibilityLabel(String(localized: "心率"))
                    .accessibilityIdentifier("live-heart-rate-chart")
                }
            }
        }
    }

    private func segmented(_ points: [WorkoutReport.HeartRatePoint]) -> [(point: WorkoutReport.HeartRatePoint, segment: Int)] {
        var segment = 0
        return points.enumerated().map { index, point in
            if index > 0, point.date.timeIntervalSince(points[index - 1].date) > 30 { segment += 1 }
            return (point, segment)
        }
    }
}

/// The companion follows the same Watch snapshot as the counter.
struct TrainingCompanion: View {
    var companion = CompanionPreferences()
    let workout: LiveWorkoutState
    let connected: Bool
    var strings: Bundle = .main
    var motion: PhoneLiveMotion? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var request = 0
    @State private var reply: String?
    @State private var portraitVisible = true

    private var resting: Bool { workout.phase == .resting || workout.phase == .idle }
    private var motionEnabled: Bool { portraitVisible && !reduceMotion && scenePhase == .active }
    private var message: String {
        guard connected else { return String(localized: "我陪你等手表连接。", bundle: strings, locale: locale) }
        if resting { return String(localized: "歇口气，我在这儿。", bundle: strings, locale: locale) }
        if workout.phase == .training { return String(localized: "我陪你一下一下练。", bundle: strings, locale: locale) }
        return String(localized: "我在，按你的节奏来。", bundle: strings, locale: locale)
    }

    private var portrait: some View {
        CompanionPortrait(character: companion.character, exercise: workout.exercise, training: connected && workout.phase == .training,
                          resting: connected && resting, motion: motion, repetition: workout.liveRepetition,
                          request: $request, animating: motionEnabled, strings: strings)
    }

    private struct Moment: Equatable {
        let phase: LiveWorkoutState.Phase
        let connected: Bool
        let exercise: ExerciseType
        let group: Int
        let request: Int
    }

    var body: some View {
        let moment = Moment(phase: workout.phase, connected: connected, exercise: workout.exercise,
                            group: workout.group, request: request)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if #available(iOS 18, *) {
                portrait.onScrollVisibilityChange(threshold: 0.01) { portraitVisible = $0 }
            } else {
                portrait
            }
            Button {
                request += 1
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(companion.character.name(in: strings)).font(Studio.Fonts.control)
                        Text(reply ?? message).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "bubble.left").foregroundStyle(Studio.muted)
                }
                .frame(minHeight: typeSize.isAccessibilitySize ? 44 : 120)
                .contentShape(Rectangle())
            }
            .accessibilityHint(Text(companion.character == .lili ? "点一下，让栗栗给你打气" : "点一下，让星澜给你打气", bundle: strings))
            .accessibilityIdentifier("companion-encourage")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
        .buttonStyle(.plain)
        .task(id: moment) {
            reply = nil
            guard request > 0, connected else { return }
            let fallback = if resting {
                String(localized: "下一组也一起。", bundle: strings, locale: locale)
            } else if companion.character == .xinglan {
                String(localized: "星澜给你加油！", bundle: strings, locale: locale)
            } else {
                String(localized: "栗栗给你加油！", bundle: strings, locale: locale)
            }
            reply = fallback
            #if canImport(FoundationModels)
            if #available(iOS 26, *), SystemLanguageModel.default.availability == .available,
               SystemLanguageModel.default.supportsLocale(locale) {
                let session = LanguageModelSession(instructions: "You are a friendly workout partner. Give one short, warm sentence in the requested language. No medical advice, instructions to increase effort, invented observations, or questions.")
                let prompt = "Language: \(locale.identifier). Exercise: \(workout.exercise.rawValue). Phase: \(workout.phase.rawValue). Set: \(workout.group). Reps: \(workout.repetitions)."
                if let response = try? await session.respond(to: prompt), !Task.isCancelled {
                    let line = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !line.isEmpty && line.count <= 120 { reply = line }
                }
            }
            #endif
        }
    }

}
#endif
