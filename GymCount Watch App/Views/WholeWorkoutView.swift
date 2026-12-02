import SwiftUI
import WatchKit

struct WholeWorkoutView: View {
    @EnvironmentObject private var dataManager: DataManager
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
        ScrollView {
            VStack(spacing: 4) {
                HStack(spacing: 2) {
                    Button { showingExercise = true } label: {
                        HStack(spacing: 3) {
                            Text(session?.exerciseType.displayName ?? "")
                                .font(GymStyle.body).lineLimit(2).minimumScaleFactor(0.75)
                            Image(systemName: "chevron.down").font(GymStyle.detail)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "切换动作"))
                    .accessibilityValue(session?.exerciseType.displayName ?? "")
                    .accessibilityIdentifier("whole.exercise")
                    .disabled(!canEditWorkout)
                    Spacer(minLength: 0)
                    Button { showingWeight = true } label: {
                        Text(weightText).font(GymStyle.caption).foregroundStyle(GymStyle.accent)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "修改器械重量"))
                    .accessibilityValue(weightText)
                    .accessibilityIdentifier("whole.weight")
                    .disabled(!canEditWorkout)
                }

                VStack(spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { groupStatus }
                        VStack(spacing: 1) { groupStatus }
                    }
                    HStack(spacing: 2) {
                        CircleButton(icon: "minus", disabled: locked || !canEditRepetitions || dataManager.currentGroupReps == 0) {
                            dataManager.removeRep()
                            WKInterfaceDevice.current().play(.click)
                        }.accessibilityLabel(String(localized: "减少次数"))
                        Text("\(dataManager.currentGroupReps)")
                            .font(GymStyle.trainingCounter).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("whole.count")
                        CircleButton(icon: "plus", disabled: locked || !canEditRepetitions) {
                            dataManager.addRep()
                            WKInterfaceDevice.current().play(.click)
                        }.accessibilityLabel(String(localized: "增加次数"))
                    }
                    Text(String(localized: "合计 \(dataManager.wholeTotalReps) 次"))
                        .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                        .accessibilityIdentifier("whole.total")
                }

                if let error = liveError {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(GymStyle.detail).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(error)
                        .accessibilityIdentifier("whole.error")
                }


            }
            .gymPageContent()
            .disabled(locked)
        }
        .gymPage().navigationBarBackButtonHidden(true)
        .gymNavigationTitle(String(localized: "训练"))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            workoutActions.disabled(locked)
                .padding(.horizontal, GymStyle.inset).padding(.bottom, 4).background(Color.black)
        }
        .ignoresSafeArea(.container, edges: .bottom)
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

    private var workoutActions: some View {
    HStack(spacing: GymStyle.spacing) {
        Button(dataManager.isWholeWorkoutPaused ? String(localized: "继续") : String(localized: "暂停")) {
            changingSet = true
            Task { @MainActor in
                if dataManager.isWholeWorkoutPaused { await dataManager.resumeWholeWorkout() }
                else { await dataManager.pauseWholeWorkout() }
                changingSet = false
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .buttonStyle(GymActionStyle())
        .accessibilityIdentifier("whole.pause")
        .disabled(!canEditWorkout)
        Button(canEditWorkout ? String(localized: "结束") : String(localized: "重试保存")) {
            if canEditWorkout && dataManager.wholeTotalReps == 0 {
                confirmingEmptyWorkout = true
            } else {
                perform { await dataManager.finishWholeWorkout() }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .buttonStyle(GymActionStyle(primary: true))
        .accessibilityIdentifier("workout.end")
        moreActions
    }
    }

    private var moreActions: some View {
        Button { showingActions = true } label: {
            Image(systemName: "ellipsis")
                .font(GymStyle.button)
                .foregroundStyle(GymStyle.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(GymStyle.surface, in: Capsule())
        .accessibilityLabel(String(localized: "更多操作"))
        .accessibilityIdentifier("whole.actions")
        .confirmationDialog(String(localized: "更多操作"), isPresented: $showingActions, titleVisibility: .hidden) {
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

    @ViewBuilder private var groupStatus: some View {
        Text(String(localized: "第 \(dataManager.currentGroupNumber) 组"))
            .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
            .accessibilityIdentifier("whole.group")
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
                ForEach(ExerciseType.trainingOptions, id: \.self) { exercise in
                    ExerciseCard(exercise: exercise, isSelected: exercise == selected) {
                        dismiss()
                        choose(exercise)
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("whole.switch." + exercise.rawValue)
                }
            }.gymPageContent()
        }.gymPage().gymNavigationTitle(String(localized: "切换动作"), back: { dismiss() })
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
                if let active = report.activeDuration {
                    metric(String(localized: "训练时长"), value: time(active))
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
                            Image(exercise.icon).resizable().renderingMode(.template)
                                .scaledToFit().frame(width: 28, height: 28)
                                .foregroundStyle(GymStyle.accent).accessibilityHidden(true)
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
        .gymNavigationTitle(reportTitle,
                            back: isNewlySaved ? nil : close)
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
