#if GYMCOUNT_SYNC
import SwiftUI
import Combine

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
    @Published private(set) var voiceEnabled: Bool
    @Published private(set) var caption: String?
    @Published private(set) var previewingClip: String?
    var didReachDailyGoal: ((LiveWorkoutState?, LiveWorkoutState, Date) -> Bool)?
    let started = PassthroughSubject<Void, Never>()
    let finished = PassthroughSubject<UUID, Never>()
    let motion = PhoneLiveMotion()
    let liveActivity: WorkoutLiveActivity
    private let defaults: UserDefaults
    private let voice: TrainingVoice
    private var lastUpdate: TimeInterval = 0
    private var finishedWorkoutID: UUID?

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
        if connection != .connected { voice.stopWorkoutAudio(preservingCompletion: true) }
        if connection == .unpaired || connection == .notInstalled { reset() }
        else if connection != .connected { liveActivity.connectionLost() }
    }

    func reset() {
        lastUpdate = 0
        workout = nil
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
            if !wasConnected, update.sentAt == lastUpdate, let state = update.state, state == workout {
                liveActivity.receive(state, at: now)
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
        liveActivity.receive(current, at: now)
        guard current.phase != .finished || previous?.id == current.id else { return }
        voice.updateWorkout(from: previous, to: current, freshRep: (-5...4).contains(now.timeIntervalSince(current.activityAt)) && (-5...4).contains(now.timeIntervalSince1970 - sentAt))
        motion.selectWorkout(current.id)
        if let rep = current.liveRepetition, previous?.liveRepetition != rep {
            motion.mark(id: rep, at: current.activityAt.timeIntervalSince1970)
        }
        if previous != current { workout = current }
        if previous?.id != current.id, current.phase != .finished { started.send() }
        if current.phase == .finished, previous?.phase != .finished {
            finishedWorkoutID = current.id
            finished.send(current.id)
        }
        let age = now.timeIntervalSince1970 - sentAt
        guard (-5...4).contains(age) else { return }
        let cue = LiveWorkoutCue.transition(from: previous, to: current)
        if !announce {
            // A status reply may deliver the final result or the latest rep ahead of the push.
            guard wasConnected else { return }
            switch cue {
            case .finish, .continueAfterRest, nil: break
            case .count, .group(_, .some):
                guard previous?.id == current.id,
                      (-5...4).contains(now.timeIntervalSince(current.activityAt)) else { return }
            default: return
            }
        }
        if cue == .continueAfterRest {
            guard let deadline = current.restReminderAt, (-1...4).contains(now.timeIntervalSince(deadline)) else { return }
        }
        let day = TrainingPlanCalendar.key(now, in: TrainingPlanCalendar.local)
        let prior = previous?.id == current.id ? previous : nil
        let progressChanged = current.liveRepetition != prior?.liveRepetition ||
            current.currentMovementDuration != prior?.currentMovementDuration
        let reached = progressChanged && current.liveRepetition != nil && (current.phase == .training || current.phase == .review)
            && (-5...4).contains(now.timeIntervalSince(current.activityAt))
            && defaults.integer(forKey: "training.voice.goalDay") != day
            && didReachDailyGoal?(prior, current, now) == true
        guard let message = cue ?? (reached ? .dailyGoal : nil) else { return }
        if reached { defaults.set(day, forKey: "training.voice.goalDay") }
        voice.speak(message, audible: voiceEnabled, duringTraining: current.phase == .training,
                    reachedGoal: reached && message != .dailyGoal)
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
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var daysSinceTraining: Int?
    @State private var dayIndex = 0

    var body: some View {
        Text(message)
            .font(Studio.Fonts.section)
            .foregroundStyle(Studio.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("live-training-welcome")
            .onChange(of: store.historyRevision, initial: true) { refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refresh() }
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
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        dayIndex = calendar.ordinality(of: .day, in: .era, for: today) ?? 0
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return }
        daysSinceTraining = store.trainingDates.lazy.filter { $0 < tomorrow }.max().flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day
        }
    }
}

struct PhoneLiveTrainingView: View {
    @ObservedObject var live: PhoneLiveTraining
    let isSelected: Bool
    let subscribe: (Bool) -> Void
    let refreshConnection: () -> Void
    let start: (ExerciseType) async throws -> Void
    @State private var selectedExercise = ExerciseType.benchPress
    @State private var starting = false
    @State private var startError: String?
    @State private var freeTraining = false
    let end: (UUID) async throws -> Void
    @State private var confirmingEnd: UUID?
    @State private var ending = false
    @State private var endError: String?
    let openRecord: (UUID) -> Void
    let logSet: (ExerciseType, Date) -> Void
    let showRecords: (Date) -> Void
    @Environment(\.colorScheme) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 94
    @ScaledMetric(relativeTo: .title2) private var totalSize: CGFloat = 38

    private var dataMotion: Animation? { RecordMotion.press(reduced: reduceMotion) }

    private var showsConnectionOnWatchFace: Bool {
        live.connection == .connected || live.connection == .checking
    }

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
            if live.workout == nil && !freeTraining {
                TrainingPlanHome(start: planStart,
                                 connectionDetail: waitingDetail, freeTraining: { freeTraining = true },
                                 logSet: logSet, showRecords: showRecords)
            } else {
                workoutScreen
            }
        }
        .sheet(isPresented: $starting) {
            VStack(spacing: 16) {
                ProgressView().accessibilityHidden(true)
                Text("正在等待手表启动训练")
                    .font(.headline)
                Text("在手表上打开健身计数器")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding()
            .presentationDetents([.medium])
            .interactiveDismissDisabled()
            .accessibilityIdentifier("watch-training-start-modal")
        }
        .alert(String(localized: "结束训练"), isPresented: Binding(get: { confirmingEnd != nil }, set: { if !$0 { confirmingEnd = nil } }), presenting: confirmingEnd) { id in
            Button(String(localized: "结束训练")) {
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
                        Image(systemName: "chevron.backward")
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel(String(localized: "今日训练")).accessibilityIdentifier("free-training-back")
                    TrainingWelcome()
                        .frame(maxWidth: .infinity, alignment: .leading)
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
            Divider().overlay(Studio.line)
            if let workout = live.workout, workout.phase == .finished {
                FinishedTrainingSummary(workout: workout, motion: live.motion, openRecord: openRecord,
                                        returnToTraining: live.dismissFinishedWorkout)
            } else {
                liveContent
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

    private var liveContent: some View {
        GeometryReader { viewport in
            ScrollView {
                Group {
                    if let workout = live.workout {
                        VStack(spacing: 12) {
                            active(workout)
                            TimelineView(.periodic(from: .now, by: 5)) { timeline in
                                let bpm = workout.heartRate.flatMap { value -> String? in
                                    guard live.connection == .connected, value.isFinite, value > 0,
                                          let date = workout.heartRateAt,
                                          (-5...30).contains(timeline.date.timeIntervalSince(date)) else { return nil }
                                    return value.formatted(.number.precision(.fractionLength(0)))
                                }
                                LabeledContent {
                                    Text((bpm ?? "—") + " BPM").font(Studio.Fonts.metric.monospacedDigit())
                                } label: { Label("心率", systemImage: "heart.fill") }
                            }
                            Button { confirmingEnd = workout.id } label: {
                                Text("结束训练").frame(maxWidth: .infinity)
                            }.accessibilityIdentifier("end-workout").buttonStyle(StudioSecondaryButton()).disabled(ending || workout.phase == .saving)
                            if let endError { Text(endError).font(Studio.Fonts.caption) }
                        }
                    } else {
                        waiting.transition(.opacity)
                    }
                }
                .frame(maxWidth: 540)
                .padding(Studio.inset)
                .frame(maxWidth: .infinity, minHeight: live.workout == nil ? viewport.size.height : nil)
                .animation(dataMotion, value: live.workout == nil)
            }
        }
        .background {
            if appearance == .dark && live.workout == nil {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black.opacity(0.17), location: 0.13),
                        .init(color: .black.opacity(0.17), location: 0.8),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
        }
        .animation(dataMotion, value: live.workout == nil)
    }

    private var waiting: some View {
        VStack(spacing: Studio.spacing) {
            TrainingReadyArtwork(connected: live.connection == .connected)
                .overlay {
                    GeometryReader { geometry in
                        let height = min(geometry.size.height, geometry.size.width / 0.78)
                        if showsConnectionOnWatchFace {
                            connectionStatus
                                .frame(width: height * 0.39, alignment: .trailing)
                                .position(x: geometry.size.width / 2 - height * 0.01,
                                          y: geometry.size.height / 2 - height * 0.18)
                        }
                    }
                }
                .containerRelativeFrame(.vertical) { height, _ in
                    if typeSize.isAccessibilitySize { return min(230, max(140, height * 0.37)) }
                    let fraction = showsConnectionOnWatchFace ? 0.526 : 0.44
                    return min(320, max(176, height * fraction))
                }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ExerciseSelectionButton(selected: selectedExercise) { exercise in
                    if let exercise { selectedExercise = exercise }
                }
                .padding(.leading, 8)
                .accessibilityIdentifier("live-training-exercise-picker")
                .disabled(starting)

                Button(action: startSelectedExercise) {
                    if starting { ProgressView().tint(Studio.onAccent) }
                    else { Label(String(localized: "开始训练"), systemImage: "play.fill") }
                }
                .buttonStyle(StudioPrimaryButton())
                .fixedSize(horizontal: true, vertical: false)
                .disabled(starting || !selectedExercise.hasCalibratedCounting
                          || [.unpaired, .notInstalled, .updateRequired].contains(live.connection))
                .accessibilityLabel(String(localized: "开始训练"))
                .accessibilityIdentifier("live-training-start")
            }
            .padding(8)
            .frame(maxWidth: 390)
            .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
            .overlay(RoundedRectangle(cornerRadius: Studio.mediaRadius).strokeBorder(Studio.line, lineWidth: Studio.hairline))
            if let detail = startError ?? waitingDetail {
                Text(detail)
                    .font(Studio.Fonts.body)
                    .foregroundStyle(startError == nil ? Studio.muted : Studio.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("live-training-guidance")
            }
            Button(String(localized: "手动补记")) { logSet(selectedExercise, .now) }
                .buttonStyle(RecordPressStyle()).foregroundStyle(Studio.accent)
                .frame(minHeight: Studio.controlHeight)
        }
        .frame(maxWidth: .infinity)
    }

    @MainActor
    private func startWithWatch(_ exercise: ExerciseType) async throws {
        guard !starting else { return }
        starting = true
        defer { starting = false }
        try await start(exercise)
    }

    private func startSelectedExercise() {
        guard !starting else { return }
        startError = nil
        Task { @MainActor in
            do { try await startWithWatch(selectedExercise) }
            catch {
                startError = error.localizedDescription
                refreshConnection()
            }
        }
    }

    private var connectionStatus: some View {
        HStack(spacing: 4) {
            if live.connection == .checking {
                ProgressView().controlSize(.mini).accessibilityHidden(true)

            } else {
                Circle()
                    .fill(live.connection == .connected ? Studio.accent : Studio.muted)
                    .frame(width: 4, height: 4)
                    .accessibilityHidden(true)
            }
            Text(live.connection.title).font(Studio.Fonts.caption)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .foregroundStyle(.white.opacity(0.9))
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live-training-status")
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
        let weight = Text(workout.weight.formatted(.number.precision(.fractionLength(0...2))) + " " + String(localized: "公斤"))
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

private struct FinishedTrainingSummary: View {
    let workout: LiveWorkoutState
    let motion: PhoneLiveMotion
    let openRecord: (UUID) -> Void
    let returnToTraining: () -> Void
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 78

    var body: some View {
        let record = store.history.first { $0.id == workout.id }
        let report = record?.workoutReport
        let sets = record?.reportMatchesCorrection == true ? report?.sets : nil
        let setCount = sets?.count ?? (record == nil || record?.reportMatchesCorrection == true ? workout.group : nil)
        let counts = record == nil ? workout.completedSetReps ?? [] : sets?.suffix(LiveWorkoutState.recapSetLimit).map(\.totalReps) ?? []
        let exercises = record?.exercises ?? workout.completedExercises?.map(\.exercise) ?? []
        let total = record?.totalReps ?? workout.total
        let duration = record == nil ? workout.completedActiveDuration : record?.displayDuration

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(workout.startedAt, format: .dateTime.month().day().weekday().hour().minute())
                        .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                        .accessibilityIdentifier("live-finished-date")
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
                    layout {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(String(localized: "累计次数")).font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                            RecordNumberText(value: String(localized: "\(total) 次"),
                                             numberFont: .system(size: min(countSize, 108), weight: .semibold),
                                             unitFont: Studio.Fonts.section)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("live-training-count")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if setCount != nil || duration != nil {
                            VStack(alignment: .leading, spacing: 10) {
                                if let setCount {
                                    figure(String(localized: "组数"), setCount.formatted(), id: "live-finished-sets")
                                }
                                if let duration {
                                    figure(String(localized: "训练时长"), RecordTrendMetric.clock(duration), id: "live-finished-duration")
                                }
                            }
                            .padding(.leading, 14)
                            .overlay(alignment: .leading) { Rectangle().fill(Studio.accent).frame(width: 2) }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle(String(localized: "动作"))
                    if exercises.isEmpty {
                        HStack(spacing: 12) {
                            RecordExerciseIcon(exercise: workout.exercise, size: 40)
                            Text(String(localized: "最后动作：\(workout.exercise.recordName)")).font(Studio.Fonts.body)
                        }
                    } else {
                        ForEach(exercises, id: \.self) { exercise in
                            let count: Int? = if let record {
                                record.canAttributeTotalsToExercises ? record.repetitions(for: exercise) : nil
                            } else {
                                workout.completedExercises?.first(where: { $0.exercise == exercise })?.reps
                            }
                            HStack(spacing: 12) {
                                RecordExerciseIcon(exercise: exercise, size: 42)
                                Text(exercise.recordName).font(Studio.Fonts.section)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if let count {
                                    Text(String(localized: "\(count) 次"))
                                        .font(Studio.Fonts.body).monospacedDigit().foregroundStyle(Studio.muted)
                                }
                            }
                            .padding(.vertical, 2).accessibilityElement(children: .combine)
                        }
                    }
                }

                if !counts.isEmpty, let setCount {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle(counts.count == setCount ? String(localized: "每组次数")
                                     : String(localized: "最近 \(counts.count) 组"))
                        setPreview(counts, groups: setCount)
                    }
                }

                if !motion.frames.isEmpty {
                    PhoneLiveWaveform(motion: motion, streaming: false, isRecap: true)
                }

                let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                actions {
                    if let record {
                        Button { openRecord(record.id) } label: {
                            Label(report == nil ? String(localized: "查看训练记录") : String(localized: "查看训练报告"),
                                  systemImage: "list.bullet.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(StudioPrimaryButton()).accessibilityIdentifier("live-finished-open")
                    } else {
                        let deleted = store.wasDeleted(workout.id)
                        Label(deleted ? String(localized: "记录已删除") : String(localized: "等待手表同步记录"),
                              systemImage: deleted ? "trash" : "clock.arrow.circlepath")
                            .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("live-finished-status")
                    }
                    Button(action: returnToTraining) {
                        Text(String(localized: "返回训练"))
                    }
                    .buttonStyle(StudioSecondaryButton()).accessibilityIdentifier("live-finished-return")
                }
            }
            .foregroundStyle(Studio.ink)
            .frame(maxWidth: 540, alignment: .leading)
            .padding(Studio.inset)
            .frame(maxWidth: .infinity)
        }
        .contentMargins(.bottom, Studio.spacing, for: .scrollContent)
    }

    private func sectionTitle(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(Studio.line)
            Text(title).font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
        }
    }

    private func figure(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            Text(value).font(Studio.Fonts.rowMetric).monospacedDigit()
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier(id)
    }

    private func setPreview(_ counts: [Int], groups: Int) -> some View {
        let peak = max(1, counts.max() ?? 0)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            ForEach(counts.indices, id: \.self) { index in
                GridRow {
                    Text(String(localized: "第 \(groups - counts.count + index + 1) 组"))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    if !typeSize.isAccessibilitySize {
                        GeometryReader { proxy in
                            Capsule().fill(Studio.line)
                            Capsule().fill(Studio.accent)
                                .frame(width: proxy.size.width * CGFloat(counts[index]) / CGFloat(peak))
                        }
                        .frame(height: 5).accessibilityHidden(true)
                    }
                    Text(String(localized: "\(counts[index]) 次")).monospacedDigit().font(Studio.Fonts.body)
                        .gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct TrainingReadyArtwork: View {
    let connected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var appearance
    @State private var settled = false

    private var canAnimate: Bool {
        scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height, geometry.size.width / 0.78)
            let entering = canAnimate && !settled
            artwork(height: height, angle: entering ? 29.4 : 32, lift: entering ? 3.2 : 0)
        }
        .animation(RecordMotion.press(reduced: !canAnimate), value: connected)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(RecordMotion.animation(reduced: !canAnimate)) { settled = true }
        }
        .onDisappear { settled = false }
    }

    private func artwork(height: CGFloat, angle: Double, lift: CGFloat) -> some View {
        ZStack {
            orbit(height: height)
            orbit(height: height).rotationEffect(.degrees(180))
        }
        .rotationEffect(.degrees(angle))
        .opacity(connected ? 1 : 0.5)
        .overlay {
            Image("TrainingReadyWatch")
                .resizable()
                .scaledToFit()
                .frame(height: max(0, height - 4))
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.12),
                        .init(color: .black, location: 0.87),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .brightness(appearance == .dark ? 0.028 : 0)
                .saturation(connected ? 1 : 0.55)
                .overlay {
                    Image("TrainingWatchAppIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: height * 0.22)
                        .clipShape(Circle())
                        .offset(x: -height * 0.01)
                }
                .offset(x: 2, y: lift)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func orbit(height: CGFloat) -> some View {
        let strength = appearance == .dark ? 0.52 : 0.36
        return Ellipse()
            .trim(from: 0.33, to: 0.64)
            .stroke(LinearGradient(colors: [Studio.accent.opacity(0.04), Studio.accent.opacity(strength),
                                            Studio.accent.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: Studio.hairline, lineCap: .round))
            .frame(width: height * 1.08, height: height * 0.72)
    }
}
#endif
