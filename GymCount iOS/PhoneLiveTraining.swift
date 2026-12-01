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
    let started = PassthroughSubject<Void, Never>()
    let finished = PassthroughSubject<UUID, Never>()
    let motion = PhoneLiveMotion()
    private let defaults: UserDefaults
    private let voice = TrainingVoice()
    private var lastUpdate: TimeInterval = 0

    init(defaults: UserDefaults) {
        self.defaults = defaults
        voiceEnabled = defaults.object(forKey: "training.live.voice") as? Bool ?? true
        voice.onCaption = { [weak self] text in self?.caption = text }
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
        let wasConnected = connection == .connected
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
        if current.phase == .finished, previous?.phase != .finished { finished.send(current.id) }
        let age = now.timeIntervalSince1970 - update.sentAt
        guard (-5...4).contains(age),
              let cue = LiveWorkoutCue.transition(from: previous, to: current) else { return }
        if !announce {
            // A status reply may deliver the final result or the latest rep ahead of the push.
            guard wasConnected else { return }
            switch cue {
            case .finish: break
            case .count, .group(_, .some):
                guard previous?.id == current.id,
                      (-5...4).contains(now.timeIntervalSince(current.activityAt)) else { return }
            default: return
            }
        }
        voice.speak(cue, audible: voiceEnabled)
    }

    func dismissFinishedWorkout() {
        if workout?.phase == .finished { workout = nil }
    }

    func toggleVoice() {
        voiceEnabled.toggle()
        defaults.set(voiceEnabled, forKey: "training.live.voice")
        if !voiceEnabled { voice.stop() }
    }
}

private struct TrainingWelcome: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var daysSinceTraining: Int?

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
        switch daysSinceTraining {
        case nil: String(localized: "欢迎来训练，从第一组开始吧。")
        case 0: String(localized: "今天已经练过了，给自己一点掌声。")
        case 1: String(localized: "昨天练得不错，今天也按自己的节奏来。")
        case let days?: String(localized: "上次训练是 \(days) 天前，今天轻松来一组？")
        }
    }

    private func refresh() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return }
        daysSinceTraining = store.trainingDates.lazy.filter { $0 < tomorrow }.max().flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day
        }
    }
}

struct PhoneLiveTrainingView: View {
    @ObservedObject var live: PhoneLiveTraining
    let subscribe: (Bool) -> Void
    let reconnect: () -> Void
    let start: (ExerciseType) async throws -> Void
    @State private var selectedExercise = ExerciseType.benchPress
    @State private var starting = false
    @State private var startError: String?
    let openRecord: (UUID) -> Void
    @Environment(\.colorScheme) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 94
    @ScaledMetric(relativeTo: .title2) private var totalSize: CGFloat = 38

    private var dataMotion: Animation? { RecordMotion.press(reduced: reduceMotion) }

    private var canCheckConnection: Bool {
        live.connection != .connected && live.connection != .checking
    }

    private var needsMotionPreview: Bool {
        scenePhase == .active && live.connection == .connected && live.workout?.phase != nil &&
            live.workout?.phase != .paused && live.workout?.phase != .saving && live.workout?.phase != .finished
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if live.workout == nil {
                    HStack(spacing: 12) {
                        TrainingWelcome()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        voiceButton
                    }
                    .padding(.horizontal, Studio.inset)
                    .buttonStyle(RecordPressStyle())
                } else {
                    RecordPageHeader(title: live.caption ?? String(localized: "训练"), identifier: "live-training-heading") {
                        voiceButton
                    }
                }
                Divider().overlay(Studio.line)
                if let workout = live.workout, workout.phase == .finished {
                    FinishedTrainingSummary(workout: workout, openRecord: openRecord)
                    Button(String(localized: "选择动作"), action: live.dismissFinishedWorkout)
                        .buttonStyle(RecordPressStyle())
                } else {
                    liveContent
                }
            }
            .onChange(of: live.workout?.id) { _, _ in startError = nil }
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
                            PhoneLiveWaveform(motion: live.motion, streaming: needsMotionPreview)
                                .transition(.opacity)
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
                        watchStatusControl
                            .frame(width: height * 0.39, alignment: .trailing)
                            .position(x: geometry.size.width / 2 - height * 0.01,
                                      y: geometry.size.height / 2 - height * 0.18)
                    }
                }
                .containerRelativeFrame(.vertical) { height, _ in
                    if typeSize.isAccessibilitySize { return min(230, max(140, height * 0.37)) }
                    let fraction = canCheckConnection ? 0.44 : 0.526
                    return min(320, max(176, height * fraction))
                }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Menu {
                    Picker(String(localized: "选择动作"), selection: $selectedExercise) {
                        ForEach(ExerciseType.trainingOptions, id: \.self) { exercise in
                            Text(exercise.recordName).tag(exercise)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        RecordExerciseLabel(exercise: selectedExercise, size: 32)
                            .font(Studio.Fonts.primaryAction)
                        Image(systemName: "chevron.down")
                            .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                    .padding(.leading, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "选择动作"))
                .accessibilityValue(selectedExercise.recordName)
                .accessibilityIdentifier("live-training-exercise-picker")
                .disabled(starting)

                Button(action: startSelectedExercise) {
                    if starting { ProgressView().tint(Studio.onAccent) }
                    else { Label(String(localized: "开始训练"), systemImage: "play.fill") }
                }
                .buttonStyle(StudioPrimaryButton())
                .fixedSize(horizontal: true, vertical: false)
                .disabled(starting || [.unpaired, .notInstalled, .updateRequired].contains(live.connection))
                .accessibilityLabel(String(localized: "开始训练"))
                .accessibilityIdentifier("live-training-start")
            }
            .padding(8)
            .frame(maxWidth: 390)
            .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
            .overlay(RoundedRectangle(cornerRadius: Studio.mediaRadius).strokeBorder(Studio.line, lineWidth: Studio.hairline))
            if let detail = startError ?? waitingDetail {
                Text(detail).font(Studio.Fonts.body).foregroundStyle(Studio.ink)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func startSelectedExercise() {
        guard !starting else { return }
        starting = true
        startError = nil
        Task { @MainActor in
            defer { starting = false }
            do { try await start(selectedExercise) }
            catch {
                startError = error.localizedDescription
                reconnect()
            }
        }
    }

    @ViewBuilder private var watchStatusControl: some View {
        if canCheckConnection {
            Button(action: reconnect) {
                connectionStatus
                    .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "检查连接"))
            .accessibilityValue(idleStatus)
            .accessibilityIdentifier("live-training-reconnect")
        } else {
            connectionStatus
        }
    }

    private var connectionStatus: some View {
        HStack(spacing: 4) {
            if live.connection == .checking {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            } else if canCheckConnection {
                Image(systemName: "arrow.clockwise").font(.caption2).accessibilityHidden(true)
            } else {
                Circle()
                    .fill(live.connection == .connected ? Studio.accent : Studio.muted)
                    .frame(width: 4, height: 4)
                    .accessibilityHidden(true)
            }
            Text(idleStatus).font(Studio.Fonts.caption)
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

    private var idleStatus: String {
        switch live.connection {
        case .waiting, .notInstalled: String(localized: "等待连接")
        default: live.connection.title
        }
    }

    private var waitingDetail: String? {
        switch live.connection {
        case .connected, .checking, .waiting: nil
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "累计次数")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    Text(workout.total, format: .number.grouping(.never))
                        .font(.system(size: min(totalSize, 68), weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Studio.accent)
                        .contentTransition(.numericText(value: Double(workout.total)))
                        .animation(dataMotion, value: workout.total)
                        .accessibilityIdentifier("live-training-total")
                    if live.connection == .connected && (workout.phase == .resting || workout.phase == .idle) {
                        timer(since: workout.activityAt)
                            .transition(.opacity)
                    }
                }
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 14)
                .overlay(alignment: .leading) {
                    if !typeSize.isAccessibilitySize {
                        Rectangle().fill(Studio.line).frame(width: Studio.hairline)
                            .accessibilityHidden(true)
                    }
                }
                .animation(dataMotion, value: workout.phase)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func exercise(_ workout: LiveWorkoutState) -> some View {
        let name = Text(workout.exercise.recordName).font(Studio.Fonts.section)
        let weight = Text(workout.weight.formatted(.number.precision(.fractionLength(0...2))) + " " + String(localized: "公斤"))
            .font(Studio.Fonts.control).monospacedDigit().foregroundStyle(Studio.muted)
        return HStack(spacing: 10) {
            RecordExerciseIcon(exercise: workout.exercise, size: 34)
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
                Text(elapsed).font(Studio.Fonts.metric).monospacedDigit()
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

private struct FinishedTrainingSummary: View {
    let workout: LiveWorkoutState
    let openRecord: (UUID) -> Void
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let record = store.history.first { $0.id == workout.id }
        let report = record?.workoutReport
        let sets = record?.reportMatchesCorrection == true ? report?.sets : nil
        let exercises = record?.exercises ?? [workout.exercise]
        let total = record?.totalReps ?? workout.total

        VStack(spacing: 0) {
            GeometryReader { viewport in
                ScrollView {
                    VStack(alignment: .leading, spacing: Studio.spacing) {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                heading.fixedSize(horizontal: true, vertical: false)
                                Spacer(minLength: 8)
                                startDate.fixedSize()
                            }
                            VStack(alignment: .leading, spacing: 4) { heading; startDate }
                        }
                        Divider().overlay(Studio.line)
                        if workout.completedExercises == nil, !exercises.isEmpty {
                            HStack(spacing: 10) {
                                if exercises.count == 1, let exercise = exercises.first, !typeSize.isAccessibilitySize {
                                    RecordExerciseIcon(exercise: exercise, size: 48)
                                }
                                Text(record == nil ? String(localized: "最后动作：\(workout.exercise.recordName)") : exercises.map(\.recordName).joined(separator: " · "))
                                    .font(Studio.Fonts.section)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(alignment: .top, spacing: Studio.spacing))
                        layout {
                            RecordMetric(title: String(localized: "累计次数"), value: total.formatted(), labelFont: Studio.Fonts.body)
                                .accessibilityIdentifier("live-training-count")
                            if let sets {
                                RecordMetric(title: String(localized: "组数"), value: sets.count.formatted(), labelFont: Studio.Fonts.body)
                                    .accessibilityIdentifier("live-finished-sets")
                            }
                            if let duration = record?.displayDuration {
                                RecordMetric(title: String(localized: "训练时长"), value: RecordTrendMetric.clock(duration), labelFont: Studio.Fonts.body)
                                    .accessibilityIdentifier("live-finished-duration")
                            }
                        }
                        if let sets, !sets.isEmpty {
                            Divider().overlay(Studio.line)
                            setPreview(sets)
                        }
                    }
                    .padding(.vertical, Studio.spacing)
                    .frame(maxWidth: 540)
                    .padding(.horizontal, Studio.inset)
                    .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .center)
                }
            }
            VStack(spacing: 0) {
                Divider().overlay(Studio.line)
                if let record {
                    Button { openRecord(record.id) } label: {
                        HStack {
                            Text(report == nil ? String(localized: "查看训练记录") : String(localized: "查看训练报告"))
                            Spacer()
                            Image(systemName: "chevron.forward").font(Studio.Fonts.body)
                        }.font(Studio.Fonts.section).contentShape(Rectangle())
                    }
                    .buttonStyle(RecordPressStyle())
                    .accessibilityIdentifier("live-finished-open")
                } else {
                    Text(store.wasDeleted(workout.id) ? String(localized: "记录已删除") : String(localized: "训练记录尚未同步"))
                        .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                        .accessibilityIdentifier("live-finished-status")
                }
            }
            .frame(maxWidth: 540)
            .padding(.horizontal, Studio.inset)
        }
    }

    private var heading: some View {
        let title = workout.completedExercises?.map(\.completionText).joined(separator: " ") ?? String(localized: "训练结束")
        return Label(title, systemImage: "checkmark")
            .font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("live-training-status")
    }

    private var startDate: some View {
        Text(workout.startedAt, format: .dateTime.month().day().hour().minute())
            .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
    }

    private func setPreview(_ sets: [WorkoutReport.SetRecord]) -> some View {
        let visible = sets.prefix(4)
        let maximum = visible.map(\.totalReps).max() ?? 0
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            ForEach(visible.indices, id: \.self) { index in
                let reps = visible[index].totalReps
                GridRow {
                    Text(String(localized: "第 \(index + 1) 组")).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    if !typeSize.isAccessibilitySize {
                        GeometryReader { proxy in
                            Rectangle().fill(Studio.accent)
                                .frame(width: proxy.size.width * CGFloat(reps) / CGFloat(max(1, maximum)))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Studio.line)
                        }
                        .frame(height: 4).accessibilityHidden(true)
                    }
                    Text(String(localized: "\(reps) 次")).font(Studio.Fonts.body).monospacedDigit()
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
    @State private var visible = false
    @State private var started: Date?
    @State private var held: TimeInterval = 0

    private var moving: Bool { visible && scenePhase == .active && !reduceMotion }

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height, geometry.size.width / 0.78)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { frame in
                let elapsed = held + (started.map { max(0, frame.date.timeIntervalSince($0)) } ?? 0)
                let phase = reduceMotion ? 0 : elapsed * 2 * .pi / 12
                ZStack {
                    orbit(height: height)
                    orbit(height: height).rotationEffect(.degrees(180))
                }
                .rotationEffect(.degrees(32 + sin(phase) * 2.6))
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
                        .offset(x: 2, y: cos(phase) * 1.6 - 1.6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .animation(RecordMotion.press(reduced: reduceMotion), value: connected)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .onChange(of: moving) { _, active in
            if active { started = .now }
            else if let started {
                held = (held + max(0, Date().timeIntervalSince(started))).truncatingRemainder(dividingBy: 12)
                self.started = nil
            }
        }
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
