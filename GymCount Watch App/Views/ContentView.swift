//
//  ContentView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import WatchKit

// One type scale for labels, controls and supporting text across watch screens.
enum GymStyle {
    static let title = Font.system(size: 19, weight: .semibold)
    static let section = Font.system(size: 17, weight: .medium)
    static let caption = Font.system(size: 12, weight: .medium)
    static let inset: CGFloat = 10
    static let spacing: CGFloat = 6
    static let buttonHeight: CGFloat = 44
    static let body = Font.system(size: 14)
    static let button = Font.system(size: 14, weight: .semibold)
    static let detail = Font.system(size: 11)
    static let trainingCounter = Font.system(size: 40, weight: .semibold, design: .rounded)
    static let counter = Font.system(size: 38, design: .rounded).weight(.semibold)
    static let accent = Color("AccentColor")
    static let ink = Color(red: 244 / 255, green: 241 / 255, blue: 232 / 255)
    static let surface = Color(red: 35 / 255, green: 35 / 255, blue: 32 / 255)
    static let muted = Color(red: 171 / 255, green: 169 / 255, blue: 159 / 255)
    static let line = Color(red: 59 / 255, green: 59 / 255, blue: 53 / 255)
    static let onAccent = Color(red: 34 / 255, green: 32 / 255, blue: 25 / 255)
}

// One compact title row reserves the system clock and keeps content stable across states.
extension View {
    func gymPageContent() -> some View {
        padding(.horizontal, GymStyle.inset)
            .padding(.bottom, 6)
    }

    func gymNavigationTitle(_ title: String, back: (() -> Void)? = nil,
                            backIdentifier: String = "watch.back", titleFont: Font = .body,
                            fullHeightScroll: Bool = false) -> some View {
        gymScrollEdge(fullHeight: fullHeightScroll)
            .frame(maxWidth: .infinity)
            .clipped()
            .padding(.top, back == nil ? 32 : GymStyle.buttonHeight)
            .overlay(alignment: .topLeading) {
                Group {
                    if let back {
                        Button(action: back) {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left").font(.caption.weight(.semibold))
                                ViewThatFits(in: .horizontal) {
                                    Text(title).font(titleFont).fixedSize()
                                    Text(title).font(.footnote).lineLimit(2)
                                        .minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                                }
                            }
                            .frame(width: max(60, WKInterfaceDevice.current().screenBounds.width - 76),
                                   height: GymStyle.buttonHeight, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "返回"))
                        .accessibilityValue(title)
                        .accessibilityIdentifier(backIdentifier)
                    } else {
                        Text(title).font(titleFont).lineLimit(1).minimumScaleFactor(0.75)
                            .frame(width: max(60, WKInterfaceDevice.current().screenBounds.width - 76),
                                   height: GymStyle.buttonHeight, alignment: .leading)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("watch.title")
                            .allowsHitTesting(false)
                    }
                }
                .foregroundStyle(GymStyle.ink)
                .padding(.leading, 12)
            }
            .ignoresSafeArea(.container, edges: fullHeightScroll ? [.top, .bottom] : .top)
            .navigationTitle("")
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden)
    }

    @ViewBuilder
    func gymScrollEdge(fullHeight: Bool) -> some View {
        if #available(watchOS 26, *), fullHeight {
            scrollEdgeEffectHidden(true, for: .bottom)
        } else {
            self
        }
    }

    func gymPage() -> some View {
        font(GymStyle.body)
            .foregroundStyle(GymStyle.ink)
            .background(Color.black)
            .tint(GymStyle.accent)
    }
}

// Shared native controls; exercise illustrations remain vector assets.
struct GymActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(GymStyle.button)
            .foregroundStyle(configuration.role == .destructive ? Color.red : primary ? GymStyle.onAccent : GymStyle.ink)
            .frame(maxWidth: .infinity, minHeight: GymStyle.buttonHeight)
            .background(primary ? GymStyle.accent : GymStyle.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(primary ? Color.clear : GymStyle.accent.opacity(0.25), lineWidth: 0.5))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.65 : 1)
    }
}

struct ContentView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var selectedExercise: ExerciseType = .benchPress
    @State private var showingHistory = false
    @State private var showingSettings = false
    @State private var showingLeaderboard = false
    @State private var feedbackWorkout: WorkoutHistory?

    var body: some View {
        NavigationStack {
            if dataManager.requiresDraftRecovery {
                WorkoutDraftRecoveryView()
            } else if let report = dataManager.completedWholeWorkout {
                WholeWorkoutSummaryView(report: report, close: {
                    dataManager.completedWholeWorkout = nil
                    dataManager.wholeWorkoutError = nil
                }, warning: dataManager.saveError ?? dataManager.wholeWorkoutError,
                   isAutomaticallySaved: dataManager.wholeWorkoutEndedAfterIdle)
            } else if dataManager.currentSession != nil {
                if dataManager.requiresWorkoutRecovery {
                    WorkoutRecoveryView()
                } else if dataManager.isWholeWorkout {
                    WholeWorkoutView()
                } else {
                    CounterView()
                }
            } else {
                MainMenuView(
                    selectedExercise: $selectedExercise,
                    showingHistory: $showingHistory,
                    showingSettings: $showingSettings,
                    showingLeaderboard: $showingLeaderboard
                )
            }
        }
        .sheet(isPresented: $showingHistory) {
            NavigationStack { HistoryView(showingHistory: $showingHistory) }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingLeaderboard) {
            NavigationStack { LeaderboardView(showingLeaderboard: $showingLeaderboard) }
        }
        .sheet(item: $feedbackWorkout) { workout in NavigationStack { WorkoutFeedbackView(workout: workout) } }
        .overlay(alignment: .center) {
            ZStack {
                if dataManager.currentSession == nil, dataManager.completedWholeWorkout == nil, let workout = dataManager.completedWorkout {
                    WorkoutSavedBanner(workout: workout, feedback: {
                        dataManager.completedWorkout = nil
                        feedbackWorkout = workout
                    }, close: { dataManager.completedWorkout = nil })
                    .id(workout.id)
                    .transition(WorkoutSavedMotion.transition(reduced: reduceMotion))
                    .task(id: voiceOver) {
                        guard !voiceOver else { return }
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        if dataManager.completedWorkout?.id == workout.id {
                            dataManager.completedWorkout = nil
                        }
                    }
                }
            }
            .animation(WorkoutSavedMotion.animation(isPresented: dataManager.completedWorkout != nil, reduced: reduceMotion),
                       value: dataManager.completedWorkout?.id)
        }
        .alert(String(localized: "保存提示"), isPresented: Binding(
            get: { dataManager.saveError != nil || dataManager.wholeWorkoutError != nil }, set: { presented in
                guard !presented else { return }
                let dismissedError = dataManager.saveError
                let dismissedWholeError = dataManager.wholeWorkoutError
                DispatchQueue.main.async {
                    if dataManager.saveError == dismissedError { dataManager.saveError = nil }
                    if dataManager.wholeWorkoutError == dismissedWholeError { dataManager.wholeWorkoutError = nil }
                }
            })) {
            Button(String(localized: "知道了"), role: .cancel) {}
        } message: { Text(dataManager.saveError ?? dataManager.wholeWorkoutError ?? "") }
        .tint(GymStyle.accent)
    }
}

struct WorkoutDraftRecoveryView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var confirmingReset = false

    var body: some View {
        ScrollView {
            VStack(spacing: GymStyle.spacing) {
                Text(String(localized: "未完成训练读取失败"))
                    .font(GymStyle.title)
                    .fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "重新读取")) { dataManager.retryWorkoutDraft() }
                    .buttonStyle(GymActionStyle(primary: true))
                    .accessibilityIdentifier("workout.draft.retry")
                Button(String(localized: "保留并重置")) { confirmingReset = true }
                    .buttonStyle(GymActionStyle())
                    .accessibilityIdentifier("workout.draft.reset")
            }.gymPageContent()
        }
        .gymPage().gymNavigationTitle(String(localized: "未完成训练"), fullHeightScroll: true)
        .alert(String(localized: "重置未完成训练？"), isPresented: $confirmingReset) {
            Button(String(localized: "取消"), role: .cancel) {}
            Button(String(localized: "保留并重置")) { dataManager.resetUnreadableWorkoutDraft() }
        } message: {
            Text(String(localized: "原文件将保留，已保存的训练不受影响"))
        }
    }
}

struct WorkoutRecoveryView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var confirmingDiscard = false

    var body: some View {
        ScrollView {
            VStack(spacing: GymStyle.spacing) {
                if let session = dataManager.currentSession {
                    HStack(spacing: 6) {
                        Image(session.exerciseType.icon).renderingMode(.original).resizable().scaledToFit()
                            .frame(width: 22, height: 22).accessibilityHidden(true)
                        Text(session.exerciseType.displayName).font(GymStyle.body)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text((dataManager.isWholeWorkout ? dataManager.wholeTotalReps : session.totalReps).formatted())
                                .font(GymStyle.counter).monospacedDigit()
                            Text(String(localized: "次")).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                        }
                    }
                    Text(String(localized: "自动计数已暂停"))
                        .font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if dataManager.canResumeRecoveredWorkout {
                        Button(String(localized: "继续训练")) { dataManager.resumeRecoveredWorkout() }
                            .buttonStyle(GymActionStyle(primary: true))
                            .accessibilityIdentifier("workout.recovery.resume")
                    }
                    HStack(spacing: GymStyle.spacing) {
                        Button(String(localized: "保存")) { Task { await dataManager.endWorkout() } }
                            .buttonStyle(GymActionStyle())
                            .accessibilityLabel(String(localized: "保存训练"))
                            .accessibilityIdentifier("workout.recovery.save")
                        Button(String(localized: "放弃"), role: .destructive) { confirmingDiscard = true }
                            .buttonStyle(GymActionStyle())
                            .accessibilityLabel(String(localized: "放弃训练"))
                            .accessibilityIdentifier("workout.recovery.discard")
                    }
                }
            }.gymPageContent()
        }
        .gymPage().gymNavigationTitle(String(localized: "未完成训练"), fullHeightScroll: true)
        .alert(String(localized: "放弃这次训练？"), isPresented: $confirmingDiscard) {
            Button(String(localized: "取消"), role: .cancel) {}
            Button(String(localized: "放弃训练"), role: .destructive) { dataManager.discardRecoveredWorkout() }
        } message: {
            Text(String(localized: "已恢复的次数将被删除"))
        }
    }
}

// MARK: - 主菜单（Apple 体能训练风格）

struct MainMenuView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selectedExercise: ExerciseType
    @Binding var showingHistory: Bool
    @Binding var showingSettings: Bool
    @Binding var showingLeaderboard: Bool
    @State private var startingWorkout = false
    @State private var showingFilter = false
    @AppStorage("watch.home.exerciseFilter") private var savedFilter: Data?
    @State private var scrolledExercise: ExerciseType?

    private var exerciseFilter: ExerciseTagFilter {
        var filter = savedFilter.flatMap { try? JSONDecoder().decode(ExerciseTagFilter.self, from: $0) } ?? ExerciseTagFilter()
        let catalog = ExerciseType.liveOptions
        filter.muscles.formIntersection(catalog.flatMap(\.muscles))
        return filter
    }

    private func applyFilter(_ filter: ExerciseTagFilter) {
        savedFilter = filter.isEmpty ? nil : try? JSONEncoder().encode(filter)
    }

    private func start(_ exercise: ExerciseType) {
        guard exercise.canStartWorkout, !startingWorkout else { return }
        selectedExercise = exercise
        startingWorkout = true
        Task { @MainActor in
            _ = await dataManager.startWholeWorkout(exerciseType: exercise)
            startingWorkout = false
        }
    }

    var body: some View {
        let filter = exerciseFilter
        let exercises = ExerciseType.liveOptions.filter(filter.matches)
        let activeExercise = scrolledExercise.flatMap { current in
            exercises.contains(current) ? current : nil
        } ?? (exercises.contains(selectedExercise) ? selectedExercise : exercises.first)

        ZStack {
            // 全屏柔和品牌金氛围渐变（由下至上平滑融入 OLED 纯黑）
            LinearGradient(
                stops: [
                    .init(color: Color.black, location: 0.0),
                    .init(color: GymStyle.accent.opacity(0.08), location: 0.45),
                    .init(color: GymStyle.accent.opacity(0.24), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                // 激活筛选时的轻量顶部清除胶囊
                if !filter.isEmpty && !exercises.isEmpty {
                    Button { applyFilter(ExerciseTagFilter()) } label: {
                        HStack(spacing: 3) {
                            Text(filter.titles.joined(separator: " · "))
                                .lineLimit(1)
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(GymStyle.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GymStyle.surface.opacity(0.9), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .offset(y: -12)
                    .accessibilityLabel(String(localized: "清除筛选"))
                    .accessibilityValue(filter.titles.joined(separator: " · "))
                    .accessibilityIdentifier("workout.filter.clear")
                }

                // 中央整页分页动作选择器（静置只居中显示当前 1 项，绝不与底部按钮重叠）
                if exercises.isEmpty {
                    VStack(spacing: 8) {
                        Text(String(localized: "没有匹配的动作"))
                            .font(GymStyle.body)
                            .foregroundStyle(GymStyle.muted)
                        if !filter.isEmpty {
                            Button(String(localized: "清除筛选")) { applyFilter(ExerciseTagFilter()) }
                                .buttonStyle(GymActionStyle())
                                .accessibilityIdentifier("workout.filter.clear")
                        }
                    }
                    .padding(.horizontal, GymStyle.inset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    GeometryReader { geometry in
                        let pageHeight = max(80, geometry.size.height)
                        ScrollView(.vertical) {
                            LazyVStack(spacing: 0) {
                                ForEach(exercises, id: \.self) { exercise in
                                    WorkoutPickerItem(
                                        exercise: exercise,
                                        reducedMotion: reduceMotion
                                    ) {
                                        start(exercise)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: pageHeight)
                                    .id(exercise)
                                    .disabled(startingWorkout || !exercise.canStartWorkout)
                                    .accessibilityIdentifier("workout.start." + exercise.rawValue)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .scrollTargetBehavior(.paging)
                        .scrollPosition(id: $scrolledExercise)
                        .onAppear {
                            if scrolledExercise == nil {
                                scrolledExercise = activeExercise
                            }
                        }
                        .onChange(of: scrolledExercise) { _, newValue in
                            if let newValue {
                                selectedExercise = newValue
                            }
                        }
                        .onChange(of: exercises) { _, updated in
                            if let current = scrolledExercise, updated.contains(current) { return }
                            scrolledExercise = updated.first
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // 底部三按钮 Dock（紧贴底边，对齐 Apple 原生体能训练比例）
                bottomDock(activeExercise: activeExercise)
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .navigationBarBackButtonHidden(true)
        .gymPage()
        .tint(.primary)
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showingFilter = true } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .foregroundStyle(filter.isEmpty ? GymStyle.ink : GymStyle.accent)
                }
                .tint(GymStyle.surface)
                .accessibilityLabel(String(localized: "筛选"))
                .accessibilityValue(filter.isEmpty ? String(localized: "全部动作") : filter.titles.joined(separator: " · "))
                .accessibilityAddTraits(filter.isEmpty ? [] : .isSelected)
                .accessibilityIdentifier("workout.filter")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingHistory = true } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(GymStyle.ink)
                }
                .tint(GymStyle.surface)
                .accessibilityLabel(String(localized: "历史"))
            }
        }
        .sheet(isPresented: $showingFilter) {
            WorkoutExerciseFilterSheet(selection: Binding(get: { exerciseFilter }, set: applyFilter))
        }
    }

    private func bottomDock(activeExercise: ExerciseType?) -> some View {
        let canStart = activeExercise?.canStartWorkout == true && !startingWorkout
        return HStack(spacing: 0) {
            // 左：设置快捷圆钮
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(GymStyle.ink)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "设置"))
            .accessibilityIdentifier("workout.home.settings")

            Spacer(minLength: 8)

            // 中：品牌色圆形播放主按钮
            Button {
                if let activeExercise { start(activeExercise) }
            } label: {
                Group {
                    if startingWorkout {
                        ProgressView()
                            .tint(GymStyle.onAccent)
                    } else {
                        Image(systemName: canStart ? "play.fill" : "lock.fill")
                            .font(.system(size: canStart ? 18 : 15, weight: .bold))
                            .foregroundStyle(canStart ? GymStyle.onAccent : GymStyle.muted)
                            .offset(x: canStart ? 1.5 : 0)
                    }
                }
                .frame(width: 46, height: 46)
                .background(canStart ? GymStyle.accent : GymStyle.surface, in: Circle())
                .overlay {
                    if !canStart {
                        Circle().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                    }
                }
                .shadow(color: canStart ? GymStyle.accent.opacity(0.28) : .clear, radius: 6, y: 1)
            }
            .buttonStyle(.plain)
            .disabled(!canStart)
            .accessibilityLabel(activeExercise.map { String(localized: "开始 \($0.displayName)") } ?? String(localized: "开始训练"))
            .accessibilityIdentifier("workout.home.play")

            Spacer(minLength: 8)

            // 右：排行榜快捷圆钮
            Button { showingLeaderboard = true } label: {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(GymStyle.accent)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.12), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "排行榜"))
            .accessibilityIdentifier("workout.home.leaderboard")
        }
    }
}

// MARK: - 居中动作滚轮项

private struct WorkoutPickerItem: View {
    let exercise: ExerciseType
    let reducedMotion: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: exercise.usesManualCounting ? 2 : 6) {
                Image(exercise.icon)
                    .renderingMode(.original)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 56, height: 56)
                    // Both floor poses have transparent margins above and below the figure.
                    .frame(height: exercise.usesManualCounting ? 42 : 56)
                    .saturation(exercise.canStartWorkout ? 1 : 0)
                    .opacity(exercise.canStartWorkout ? 1 : 0.55)
                    .accessibilityHidden(true)

                Text(exercise.displayName)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(exercise.canStartWorkout ? GymStyle.ink : GymStyle.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if !exercise.hasCalibratedCounting {
                    Text(exercise.usesManualCounting ? String(localized: "手动计数") : String(localized: "校准中"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(GymStyle.muted)
                }
            }
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .visualEffect { content, proxy in
            let frame = proxy.frame(in: .scrollView(axis: .vertical))
            let bounds = proxy.bounds(of: .scrollView(axis: .vertical)) ?? .zero
            let distance = abs(frame.midY - bounds.midY)
            let normalized = min(1, distance / max(1, bounds.height * 0.7))
            let scale = reducedMotion ? 1.0 : (1.0 - normalized * 0.24)
            let opacity = 1.0 - normalized * 0.72
            return content
                .scaleEffect(scale)
                .opacity(opacity)
        }
        .accessibilityHint(exercise.canStartWorkout ? "" : String(localized: "手表计数仍在校准"))
    }
}

// MARK: - 运动卡片（供训练中切换动作复用）

struct ExerciseCard: View {
    let exercise: ExerciseType
    let isSelected: Bool
    let onTap: () -> Void

    private var tint: Color { exercise.canStartWorkout ? GymStyle.accent : GymStyle.muted }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(exercise.icon)
                    .renderingMode(.original)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
                    .saturation(exercise.canStartWorkout ? 1 : 0)
                    .opacity(exercise.canStartWorkout ? 1 : 0.6)
                    .accessibilityHidden(true)

                Text(exercise.displayName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(exercise.canStartWorkout ? GymStyle.ink : GymStyle.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)

                Spacer()

                Image(systemName: exercise.canStartWorkout ? "play.fill" : "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(0.10), in: Circle())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? tint.opacity(0.07) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!exercise.canStartWorkout)
        .accessibilityHint(exercise.canStartWorkout ? "" : String(localized: "手表计数仍在校准"))
    }
}

#Preview {
    ContentView()
        .environmentObject(DataManager.shared)
}
