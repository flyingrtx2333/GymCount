import SwiftUI
import WatchKit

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
