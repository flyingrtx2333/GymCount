import SwiftUI
import WatchKit

struct WholeWorkoutView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingWeight = false
    @State private var showingExercise = false
    @State private var changingSet = false
    @State private var showingActions = false
    @State private var showingDiscard = false
    @State private var confirmingEmptyWorkout = false

    private var session: WorkoutSession? { dataManager.currentSession }
    private var locked: Bool { dataManager.isSavingWorkout || changingSet }
    private var canEditWorkout: Bool { session?.isActive == true && !dataManager.wholeWorkoutEndedAfterIdle }
    private var canEditRepetitions: Bool { canEditWorkout && !dataManager.isWholeWorkoutPaused }

    var body: some View {
        VStack(spacing: 0) {
            workoutHeader

            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    Spacer(minLength: 2)
                    workoutReadout(countSize: 65, countHeight: 70)
                    Spacer(minLength: 4)
                }

                ScrollView {
                    workoutReadout(countSize: 56, countHeight: 58)
                        .padding(.top, 2)
                        .padding(.bottom, 4)
                }
                .gymScrollEdge(fullHeight: true)
            }
            .frame(maxHeight: .infinity)

            workoutActions
                .disabled(locked)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
        }
        .ignoresSafeArea(.container, edges: [.top, .bottom])
        .gymPage()
        .navigationTitle("")
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden)
        .overlay { if locked { ProgressView() } }
        .sheet(isPresented: $showingWeight) {
            if let session {
                WeightInputView(equipment: session.exerciseType.equipment, value: session.weight) { value in
                    perform { await dataManager.switchWholeWorkoutExercise(exerciseType: session.exerciseType, weight: value) }
                }
            }
        }
        .sheet(isPresented: $showingExercise) {
            WholeWorkoutExercisePicker(selected: session?.exerciseType) { exercise in
                perform { await dataManager.switchWholeWorkoutExercise(exerciseType: exercise) }
            }
        }
        .alert(String(localized: "还没有计到次数"), isPresented: $confirmingEmptyWorkout) {
            Button(String(localized: "返回训练"), role: .cancel) { }
            Button(String(localized: "结束本次")) { perform { await dataManager.finishWholeWorkout() } }
        }
        .alert(String(localized: "还在训练吗？"), isPresented: $dataManager.wholeWorkoutIdlePrompt) {
            Button(String(localized: "继续训练"), role: .cancel) { dataManager.continueWholeWorkoutAfterIdle() }
            Button(String(localized: "结束训练")) { perform { await dataManager.finishWholeWorkout() } }
        } message: {
            Text(String(localized: "连续 10 分钟没有新次数将自动结束。"))
        }
    }

    private func workoutReadout(countSize: CGFloat, countHeight: CGFloat) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                compactStepperButton(
                    icon: "minus",
                    disabled: locked || !canEditRepetitions || dataManager.currentGroupReps == 0
                ) {
                    dataManager.removeRep()
                    WKInterfaceDevice.current().play(.click)
                }
                .accessibilityLabel(String(localized: "减少次数"))

                Text("\(dataManager.currentGroupReps)")
                    .font(.system(size: countSize, weight: .medium, design: .rounded))
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: dataManager.currentGroupReps)
                    .monospacedDigit()
                    .foregroundStyle(dataManager.isWholeWorkoutPaused ? GymStyle.muted : GymStyle.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("whole.count")
                    .frame(maxWidth: .infinity, minHeight: countHeight)

                compactStepperButton(
                    icon: "plus",
                    disabled: locked || !canEditRepetitions
                ) {
                    dataManager.addRep()
                    WKInterfaceDevice.current().play(.click)
                }
                .accessibilityLabel(String(localized: "增加次数"))
            }
            .padding(.horizontal, 6)

            workoutStatus

            if dataManager.currentGroupNumber > 1 || dataManager.wholeTotalReps > dataManager.currentGroupReps {
                Text(String(localized: "合计 \(dataManager.wholeTotalReps) 次"))
                    .font(GymStyle.detail.monospacedDigit())
                    .foregroundStyle(GymStyle.muted)
                    .accessibilityIdentifier("whole.total")
            }

            if let error = liveError {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(error)
                    .accessibilityIdentifier("whole.error")
            }
        }
        .disabled(locked)
    }

    private var workoutHeader: some View {
        HStack(spacing: 6) {
            exerciseTitle
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = session?.exerciseType, action.equipment == .bodyweight {
                Text(action.usesManualCounting ? String(localized: "手动计数") : action.equipment.title)
                    .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                    .lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: 44)
            } else {
                weightButton
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 28)
        .overlay(alignment: .topLeading) {
            Text(String(localized: "第 \(dataManager.currentGroupNumber) 组"))
                .font(GymStyle.detail.monospacedDigit())
                .foregroundStyle(GymStyle.muted)
                .lineLimit(1)
                .frame(maxWidth: 76, alignment: .leading)
                .padding(.leading, 13)
                .padding(.top, 13)
                .accessibilityIdentifier("whole.group")
        }
    }

    private var exerciseTitle: some View {
        Text(session?.exerciseType.displayName ?? "")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(GymStyle.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("whole.exercise")
    }

    private var weightButton: some View {
        Button { showingWeight = true } label: {
            HStack(spacing: 3) {
                Text(weightText)
                    .font(GymStyle.caption.monospacedDigit())
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(GymStyle.muted)
            .fixedSize()
            .padding(.horizontal, 4)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "修改器械重量"))
        .accessibilityValue(weightText)
        .accessibilityIdentifier("whole.weight")
        .disabled(!canEditWorkout || locked)
    }

    private func compactStepperButton(icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(disabled ? GymStyle.muted.opacity(0.45) : GymStyle.ink)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private var workoutActions: some View {
        let paused = dataManager.isWholeWorkoutPaused
        return HStack(spacing: 0) {
            Button {
                changingSet = true
                Task { @MainActor in
                    if paused { await dataManager.resumeWholeWorkout() }
                    else { await dataManager.pauseWholeWorkout() }
                    changingSet = false
                }
            } label: {
                Image(systemName: paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(paused ? GymStyle.accent : GymStyle.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(paused ? String(localized: "继续") : String(localized: "暂停"))
            .accessibilityIdentifier("whole.pause")
            .disabled(!canEditWorkout)

            Spacer(minLength: 8)

            Button {
                if canEditWorkout && dataManager.wholeTotalReps == 0 {
                    confirmingEmptyWorkout = true
                } else {
                    perform { await dataManager.finishWholeWorkout() }
                }
            } label: {
                Image(systemName: canEditWorkout ? "stop.fill" : "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.36, blue: 0.36))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(canEditWorkout ? String(localized: "结束") : String(localized: "重试保存"))
            .accessibilityIdentifier("workout.end")

            Spacer(minLength: 8)

            moreActions
        }
        .padding(.horizontal, 4)
        .modifier(WorkoutActionMaterial())
    }

    private var moreActions: some View {
        Button { showingActions = true } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(GymStyle.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "更多操作"))
        .accessibilityIdentifier("whole.actions")
        .confirmationDialog(String(localized: "更多操作"), isPresented: $showingActions, titleVisibility: .hidden) {
            Button(String(localized: "切换动作")) { showingExercise = true }
                .disabled(!canEditWorkout)
                .accessibilityIdentifier("whole.choose-exercise")
            Button(String(localized: "手动分组")) {
                perform { await dataManager.nextWholeWorkoutSet() }
            }
            .disabled(locked || !canEditRepetitions || dataManager.currentGroupReps == 0)
            .accessibilityIdentifier("whole.next-set")
            Button(String(localized: "放弃训练"), role: .destructive) { showingDiscard = true }
                .accessibilityIdentifier("whole.discard")
            Button(String(localized: "取消"), role: .cancel) {}
        } message: {
            if dataManager.countingFailed { Text(dataManager.countingMessage) }
        }
        .alert(String(localized: "放弃这次训练？"), isPresented: $showingDiscard) {
            Button(String(localized: "取消"), role: .cancel) {}
            Button(String(localized: "放弃训练"), role: .destructive) { dataManager.resetCurrentWorkout() }
                .accessibilityIdentifier("whole.discard.confirm")
        } message: {
            Text(String(localized: "未保存的训练将被删除"))
        }
    }

    private var liveError: String? {
        let message = dataManager.saveError ?? dataManager.wholeWorkoutError
        guard message != (dataManager.countingFailed ? dataManager.countingMessage : nil) else { return nil }
        return message
    }

    private var weightText: String {
        guard let session else { return "—" }
        return session.weight
            .formatted(.number.grouping(.never).precision(.significantDigits(1...15))) + String(localized: " 公斤")
    }

    @ViewBuilder private var workoutStatus: some View {
        if dataManager.isWholeWorkoutPaused {
            Text(String(localized: "已暂停")).font(GymStyle.detail).foregroundStyle(GymStyle.accent)
        } else if dataManager.countingFailed {
            Text(String(localized: "手动计数")).font(GymStyle.detail).foregroundStyle(.orange)
                .accessibilityLabel(dataManager.countingMessage)
        } else if let start = dataManager.restStartedAt {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 4) {
                    Text(String(localized: "间隔"))
                    Text(Duration.seconds(max(0, context.date.timeIntervalSince(start))).formatted(.time(pattern: .minuteSecond)))
                        .monospacedDigit()
                }
                .font(GymStyle.detail).foregroundStyle(GymStyle.accent)
                .accessibilityIdentifier("whole.interval")
            }
        }
    }

    private func perform(_ action: @escaping @MainActor () async -> Bool) {
        guard !locked else { return }
        changingSet = true
        Task { @MainActor in
            _ = await action()
            changingSet = false
        }
    }
}

private struct WholeWorkoutExercisePicker: View {
    let selected: ExerciseType?
    let choose: (ExerciseType) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
        ScrollView {
            VStack(spacing: GymStyle.spacing) {
                ForEach(ExerciseType.liveOptions, id: \.self) { exercise in
                    ExerciseCard(exercise: exercise, isSelected: exercise == selected) {
                        dismiss()
                        choose(exercise)
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("whole.switch." + exercise.rawValue)
                }
            }.gymPageContent()
        }.gymPage().gymNavigationTitle(String(localized: "切换动作"), back: { dismiss() }, fullHeightScroll: true)
        }
    }
}

struct WholeWorkoutSummaryView: View {
    let report: WorkoutReport
    let close: () -> Void
    var warning: String? = nil
    var isNewlySaved = true
    var isAutomaticallySaved = false
    @State private var showingSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: GymStyle.spacing) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(report.totalReps)").font(GymStyle.counter).monospacedDigit()
                    Text(String(localized: "次")).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                    Spacer(minLength: 0)
                    Text(String(localized: "\(report.sets.count) 组")).font(GymStyle.caption)
                }.accessibilityIdentifier("whole.summary.reps")
                if let active = report.measuredDuration {
                    metric(report.activeDuration == nil ? String(localized: "已测时长") : String(localized: "训练时长"), value: time(active))
                        .accessibilityIdentifier("whole.summary.duration")
                }
                if let interval = report.intervalDuration { metric(String(localized: "组间间隔"), value: time(interval)) }
                if report.pauseDuration > 0 { metric(String(localized: "暂停"), value: time(report.pauseDuration)) }
                if let energy = report.estimatedMovementEnergyKcal {
                    metric(String(localized: "动作热量（估计）"), value: energy.formatted(.number.precision(.fractionLength(0...1))) + " kcal")
                }
                Divider().overlay(GymStyle.line).padding(.vertical, 4)
                ForEach(ExerciseType.allCases, id: \.self) { exercise in
                    let sets = report.sets.filter { $0.exercise == exercise }
                    if !sets.isEmpty {
                        HStack(spacing: 6) {
                            Image(exercise.icon).renderingMode(.original).resizable()
                                .scaledToFit().frame(width: 28, height: 28)
                                .accessibilityHidden(true)
                            Text(exercise.displayName).font(GymStyle.body).lineLimit(2).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            Text(String(localized: "\(sets.reduce(0) { $0 + $1.totalReps }) 次"))
                                .font(GymStyle.caption).monospacedDigit()
                        }.frame(minHeight: 34).accessibilityElement(children: .combine)
                    }
                }
                if let warning {
                    Label(warning, systemImage: "exclamationmark.circle")
                        .font(GymStyle.detail).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("whole.summary.warning")
                    Button(String(localized: "设置")) { showingSettings = true }
                        .buttonStyle(GymActionStyle())
                }
                if isNewlySaved {
                    Button(String(localized: "完成"), action: close)
                        .buttonStyle(GymActionStyle(primary: true))
                        .accessibilityIdentifier("whole.summary.done")
                }
            }.gymPageContent()
        }
        .gymPage().navigationBarBackButtonHidden(true)
        .gymNavigationTitle(reportTitle, back: isNewlySaved ? nil : close, fullHeightScroll: true)
        .accessibilityIdentifier("whole.summary")
        .sheet(isPresented: $showingSettings) { SettingsView() }
    }

    private var reportTitle: String {
        if !isNewlySaved { return String(localized: "训练报告") }
        return isAutomaticallySaved ? String(localized: "已自动保存") : String(localized: "训练已保存")
    }

    private func metric(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(title).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(value).font(GymStyle.caption).monospacedDigit()
        }.frame(minHeight: 24).accessibilityElement(children: .combine)
    }

    private func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(0, seconds)).formatted(.time(pattern: .minuteSecond))
    }
}


private struct WorkoutActionMaterial: ViewModifier {
    func body(content: Content) -> some View {
        if #available(watchOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(GymStyle.surface, in: Capsule())
        }
    }
}
