//
//  HistoryView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import WatchKit

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingHistory: Bool
    @State private var selectedExercise: ExerciseType?
    @State private var range: HistoryRange = .week
    @State private var feedbackWorkout: WorkoutHistory?
    @State private var summary = WatchHistorySummary()
    @State private var showingExercisePicker = false
    @State private var showingRangePicker = false

    private var exerciseTitle: String {
        selectedExercise?.displayName ?? String(localized: "全部动作")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                historyFilters
                trendOverviewCard
                recordsSection
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .navigationBarBackButtonHidden(true)
        .tint(GymStyle.accent)
        .gymPage()
        .gymNavigationTitle(String(localized: "历史"), back: { showingHistory = false }, fullHeightScroll: true)
        .onChange(of: selectedExercise) { _, _ in refresh(dataManager.workoutHistory) }
        .onChange(of: range) { _, _ in refresh(dataManager.workoutHistory) }
        .onReceive(dataManager.$workoutHistory) { refresh($0) }
        .sheet(item: $feedbackWorkout) { workout in
            if let report = workout.workoutReport {
                NavigationStack { WholeWorkoutSummaryView(report: report, close: { feedbackWorkout = nil }, isNewlySaved: false) }
            } else {
                NavigationStack { WorkoutFeedbackView(workout: workout) }
            }
        }
        .sheet(isPresented: $showingExercisePicker) {
            NavigationStack {
                List {
                    Button {
                        selectedExercise = nil
                        showingExercisePicker = false
                    } label: {
                        HStack {
                            Text("全部动作")
                            Spacer()
                            if selectedExercise == nil {
                                Image(systemName: "checkmark").foregroundStyle(GymStyle.accent)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("history.exercise.all")
                    ForEach(ExerciseType.allCases, id: \.self) { exercise in
                        Button {
                            selectedExercise = exercise
                            showingExercisePicker = false
                        } label: {
                            HStack(spacing: 8) {
                                Image(exercise.icon)
                                    .renderingMode(.original)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 28, height: 28)
                                    .accessibilityHidden(true)
                                Text(exercise.displayName)
                                Spacer(minLength: 0)
                                if selectedExercise == exercise {
                                    Image(systemName: "checkmark").foregroundStyle(GymStyle.accent)
                                }
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("history.exercise." + exercise.rawValue)
                    }
                }
                .safeAreaPadding(.bottom, 6)
                .gymPage()
                .gymNavigationTitle(String(localized: "选择动作"), back: { showingExercisePicker = false }, fullHeightScroll: true)
            }
        }
        .sheet(isPresented: $showingRangePicker) {
            NavigationStack {
                List(HistoryRange.allCases, id: \.self) { option in
                    Button {
                        range = option
                        showingRangePicker = false
                    } label: {
                        HStack {
                            Text(option.title)
                            Spacer()
                            if range == option {
                                Image(systemName: "checkmark").foregroundStyle(GymStyle.accent)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("history.range." + option.rawValue)
                }
                .safeAreaPadding(.bottom, 6)
                .gymPage()
                .gymNavigationTitle(String(localized: "时间范围"), back: { showingRangePicker = false },
                                    fullHeightScroll: true)
            }
        }
    }

    // MARK: - 顶部紧凑筛选栏

    private var historyFilters: some View {
        HStack(spacing: 4) {
            Button { showingExercisePicker = true } label: {
                HStack(spacing: 4) {
                    if let selectedExercise {
                        Image(selectedExercise.icon)
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 15, height: 15)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(GymStyle.detail)
                            .accessibilityHidden(true)
                    }
                    Text(exerciseTitle)
                        .font(GymStyle.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(GymStyle.muted)
                }
                .foregroundStyle(GymStyle.ink)
                .padding(.horizontal, 7)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .modifier(HistoryGlass(cornerRadius: 16, interactive: true))
                .contentShape(Rectangle())
            }
            .accessibilityLabel(exerciseTitle)
            .accessibilityIdentifier("history.exercise-filter")

            Button { showingRangePicker = true } label: {
                HStack(spacing: 2) {
                    Text(range.title)
                        .font(GymStyle.detail.weight(.medium).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(GymStyle.muted)
                }
                .foregroundStyle(GymStyle.ink)
                .padding(.horizontal, 7)
                .frame(minWidth: 44, minHeight: 44)
                .modifier(HistoryGlass(cornerRadius: 16, interactive: true))
                .contentShape(Rectangle())
            }
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(String(localized: "时间范围"))
            .accessibilityValue(range.title)
            .accessibilityIdentifier("history.week-filter")
        }
        .buttonStyle(.plain)
    }

    // MARK: - 紧凑趋势概览卡片

    private var trendOverviewCard: some View {
        let total = summary.trend.reduce(0) { $0 + $1.reps }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(total.formatted())
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(GymStyle.ink)
                    Text(NSLocalizedString("times", comment: "次"))
                        .font(GymStyle.detail)
                        .foregroundStyle(GymStyle.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                streakBadge
            }

            if let previousReps = summary.previousReps {
                trendDeltaBadge(delta: total - previousReps, total: total)
            }

            HistoryTrendChart(points: summary.trend)
            .frame(height: 62)
            .accessibilityIdentifier("history.trend.chart")

            if (summary.volume ?? 0) > 0 || !summary.workouts.isEmpty {
                Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)
                HStack(spacing: 6) {
                    if let weight = summary.volume, weight > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(weight.formatted(.number.precision(.fractionLength(0...1))))
                                .font(GymStyle.detail.weight(.semibold).monospacedDigit())
                                .foregroundStyle(GymStyle.ink)
                            Text(NSLocalizedString("kg", comment: "kg"))
                                .font(.system(size: 9))
                                .foregroundStyle(GymStyle.muted)
                        }
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(String(localized: "\(summary.workouts.count) 次训练"))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(GymStyle.muted)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .modifier(HistoryGlass(cornerRadius: 16))
    }

    private var streakBadge: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let days = TrainingStreak(dates: dataManager.trainingDates, now: context.date).current
            HStack(spacing: 2) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 9))
                Text(String(localized: "连续 \(days) 天"))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(days > 0 ? GymStyle.accent : GymStyle.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background((days > 0 ? GymStyle.accent.opacity(0.16) : Color.black.opacity(0.3)), in: Capsule())
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "连续 \(days) 天"))
            .accessibilityIdentifier("workout.streak")
        }
    }

    @ViewBuilder
    private func trendDeltaBadge(delta: Int, total: Int) -> some View {
        if total == 0 && delta == 0 {
            Text(String(localized: "暂无变化"))
                .font(.system(size: 10))
                .foregroundStyle(GymStyle.muted)
                .lineLimit(1)
        } else {
            let positive = delta > 0
            let symbol = delta > 0 ? "arrow.up.right" : (delta < 0 ? "arrow.down.right" : "minus")
            let tint: Color = positive ? Color(red: 0.45, green: 0.85, blue: 0.56) : GymStyle.muted
            HStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 8, weight: .bold))
                Text(String(localized: "较上期 \(delta >= 0 ? "+" : "−")\(abs(delta))"))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
            }
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
    }

    // MARK: - 紧凑卡片记录列表

    private var recordsSection: some View {
        LazyVStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(String(localized: "训练记录"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(GymStyle.muted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)

            if summary.workouts.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 14))
                        .foregroundStyle(GymStyle.muted.opacity(0.6))
                    Text(NSLocalizedString("noData", comment: "暂无数据"))
                        .font(GymStyle.caption)
                        .foregroundStyle(GymStyle.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(summary.workouts) { workout in
                    workoutRowCard(workout)
                }
            }
        }
    }

    private func workoutRowCard(_ workout: WorkoutHistory) -> some View {
        let reps = WatchHistorySummary.repetitions(in: workout, selectedExercise: selectedExercise)
        let meta = rowMetadata(for: workout)
        return Button { feedbackWorkout = workout } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(workout.date, format: .dateTime.month(.defaultDigits).day().hour().minute())
                        .font(GymStyle.caption.monospacedDigit())
                        .foregroundStyle(GymStyle.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let meta {
                        Text(meta)
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(GymStyle.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(reps.formatted())
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(GymStyle.accent)
                    Text(NSLocalizedString("times", comment: "次"))
                        .font(.system(size: 10))
                        .foregroundStyle(GymStyle.muted)
                }
                .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(GymStyle.muted)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .modifier(HistoryGlass(cornerRadius: 14, interactive: true))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(workout.date.formatted(date: .abbreviated, time: .shortened))
        .accessibilityValue(String(localized: "\(reps) 次"))
        .accessibilityHint(workout.workoutReport == nil ? String(localized: "计数反馈") : String(localized: "训练报告"))
        .accessibilityIdentifier("feedback.history." + workout.id.uuidString)
    }

    private func rowMetadata(for workout: WorkoutHistory) -> String? {
        var parts: [String] = []
        if let report = workout.workoutReport {
            let sets = report.sets.filter { selectedExercise == nil || $0.exercise == selectedExercise }
            if !sets.isEmpty {
                parts.append(String(localized: "\(sets.count) 组"))
            }
            if report.hasKnownWeights, let maxWeight = sets.map(\.maxWeight).max(), maxWeight > 0 {
                parts.append("\(maxWeight.formatted(.number.precision(.fractionLength(0...1)))) \(NSLocalizedString("kg", comment: "kg"))")
            }
        } else if workout.maxWeight > 0 {
            parts.append("\(workout.maxWeight.formatted(.number.precision(.fractionLength(0...1)))) \(NSLocalizedString("kg", comment: "kg"))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - 数据聚合

    private func refresh(_ history: [WorkoutHistory]) {
        if let result = WatchHistorySummary.make(history, exercise: selectedExercise, range: range) {
            summary = result
        }
    }
}

private struct HistoryGlass: ViewModifier {
    let cornerRadius: CGFloat
    var interactive = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(watchOS 26, *) {
            content.glassEffect(.regular.interactive(interactive), in: shape)
        } else {
            content.background(GymStyle.surface, in: shape)
        }
    }
}
