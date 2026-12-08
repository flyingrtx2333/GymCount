//
//  HistoryView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import Charts
import WatchKit

private enum HistoryChartMode: String, CaseIterable {
    case week, fourWeeks

    var title: String {
        switch self {
        case .week: String(localized: "本周")
        case .fourWeeks: String(localized: "4周")
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingHistory: Bool
    @State private var selectedExercise: ExerciseType = .benchPress
    @State private var currentWeekDate: Date = Date()
    @State private var chartMode: HistoryChartMode = .week
    @State private var feedbackWorkout: WorkoutHistory?
    @State private var weeklyWorkouts: [WorkoutHistory] = []
    @State private var weekCounts = Array(repeating: 0, count: 7)
    @State private var fourWeekTrend: [WeeklyTrendPoint] = []
    @State private var weekWeight: Double?
    @State private var previousReps = 0
    @State private var previousWeight: Double?
    @State private var showingExercisePicker = false
    @State private var showingWeekPicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .gymNavigationTitle(String(localized: "历史"), back: { showingHistory = false })
        .onChange(of: selectedExercise) { _, _ in refreshWeek(dataManager.workoutHistory) }
        .onChange(of: currentWeekDate) { _, _ in refreshWeek(dataManager.workoutHistory) }
        .onReceive(dataManager.$workoutHistory) { refreshWeek($0) }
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
                .gymPage()
                .gymNavigationTitle(String(localized: "选择动作"), back: { showingExercisePicker = false })
            }
        }
        .sheet(isPresented: $showingWeekPicker) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 6) {
                        WeekNavigatorRow(
                            title: getWeekTitle(),
                            accessibilityTitle: dataManager.getWeekInfo(for: currentWeekDate).title,
                            onPrev: switchToPreviousWeek,
                            onNext: switchToNextWeek,
                            isCurrentWeek: isCurrentWeek
                        )
                        Button(String(localized: "本周")) { currentWeekDate = Date(); showingWeekPicker = false }
                            .buttonStyle(GymActionStyle())
                            .opacity(isCurrentWeek ? 0.7 : 1)
                            .accessibilityIdentifier("history.week.current")
                        if !weeklyWorkouts.isEmpty {
                            VStack(spacing: 6) {
                                StatsRow(reps: getCurrentWeekTotal(), weight: getCurrentWeekTotalWeight(),
                                         repChange: getRepChangeFromLastWeek(), weightChange: getWeightChangeFromLastWeek())
                                    .accessibilityIdentifier("history.week.summary")
                                SimpleBarChart(counts: weekCounts, todayIndex: todayWeekdayIndex)
                                    .frame(height: 68)
                                    .accessibilityIdentifier("history.week.chart")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: "chart.bar")
                                    .font(.system(size: 16))
                                    .foregroundStyle(GymStyle.muted.opacity(0.6))
                                Text(NSLocalizedString("noData", comment: "暂无数据"))
                                    .font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 8)
                }
                .gymPage()
                .gymNavigationTitle(String(localized: "周统计"), back: { showingWeekPicker = false }, backIdentifier: "history.week-back")
            }
        }
    }

    // MARK: - 顶部紧凑筛选栏

    private var historyFilters: some View {
        HStack(spacing: 4) {
            Button { showingExercisePicker = true } label: {
                HStack(spacing: 4) {
                    Image(selectedExercise.icon)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 15, height: 15)
                        .accessibilityHidden(true)
                    Text(selectedExercise.displayName)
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
                .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
            }
            .accessibilityLabel(selectedExercise.displayName)
            .accessibilityIdentifier("history.exercise-filter")

            Button { showingWeekPicker = true } label: {
                HStack(spacing: 2) {
                    Text(getWeekTitle())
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
                .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
            }
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(String(localized: "周统计"))
            .accessibilityValue(dataManager.getWeekInfo(for: currentWeekDate).title)
            .accessibilityIdentifier("history.week-filter")
        }
        .buttonStyle(.plain)
    }

    // MARK: - 紧凑趋势概览卡片

    private var trendOverviewCard: some View {
        let total = getCurrentWeekTotal()
        let delta = getRepChangeFromLastWeek()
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

            HStack(alignment: .center, spacing: 4) {
                trendDeltaBadge(delta: delta, total: total)
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    ForEach(HistoryChartMode.allCases, id: \.self) { mode in
                        let active = chartMode == mode
                        Button {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                chartMode = mode
                            }
                        } label: {
                            Text(mode.title)
                                .font(.system(size: 10, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? GymStyle.onAccent : GymStyle.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(active ? GymStyle.accent : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("history.chart-mode." + mode.rawValue)
                    }
                }
                .padding(2)
                .background(Color.black.opacity(0.35), in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }

            Group {
                if chartMode == .week {
                    SimpleBarChart(counts: weekCounts, todayIndex: todayWeekdayIndex)
                } else {
                    FourWeekTrendChart(points: fourWeekTrend)
                }
            }
            .frame(height: 62)
            .accessibilityIdentifier("history.trend.chart")

            if (getCurrentWeekTotalWeight() ?? 0) > 0 || !weeklyWorkouts.isEmpty {
                Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)
                HStack(spacing: 6) {
                    if let weight = getCurrentWeekTotalWeight(), weight > 0 {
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
                    Text(String(localized: "\(weeklyWorkouts.count) 次训练"))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(GymStyle.muted)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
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
        if total == 0 && previousReps == 0 {
            Text(String(localized: "本周暂无"))
                .font(.system(size: 10))
                .foregroundStyle(GymStyle.muted)
                .lineLimit(1)
        } else {
            let positive = delta > 0
            let symbol = delta > 0 ? "arrow.up.right" : (delta < 0 ? "arrow.down.right" : "minus")
            let tint: Color = positive ? Color(red: 0.45, green: 0.85, blue: 0.56) : GymStyle.muted
            HStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 8, weight: .bold))
                Text(String(localized: "较上周 \(delta >= 0 ? "+" : "−")\(abs(delta))"))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
            }
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
    }

    // MARK: - 紧凑卡片记录列表

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(String(localized: "训练记录"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(GymStyle.muted)
                Spacer(minLength: 0)
                if !isCurrentWeek {
                    Button(String(localized: "回本周")) {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                            currentWeekDate = Date()
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(GymStyle.accent)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)

            if weeklyWorkouts.isEmpty {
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
                ForEach(weeklyWorkouts) { workout in
                    workoutRowCard(workout)
                }
            }
        }
    }

    private func workoutRowCard(_ workout: WorkoutHistory) -> some View {
        let reps = repetitions(in: workout)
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
            .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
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
            let sets = report.sets.filter { $0.exercise == selectedExercise }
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

    private func refreshWeek(_ history: [WorkoutHistory]) {
        let calendar = Calendar.current
        let week = WatchWorkoutWeek.interval(containing: currentWeekDate)
        let previous = WatchWorkoutWeek.interval(containing: week.start.addingTimeInterval(-1))
        let trendWeeks: [DateInterval] = (0..<4).reversed().compactMap { offset in
            guard let anchor = calendar.date(byAdding: .weekOfYear, value: -offset, to: week.start) else { return nil }
            return WatchWorkoutWeek.interval(containing: anchor)
        }

        var rows: [WorkoutHistory] = []
        var counts = Array(repeating: 0, count: 7)
        var trendTotals = Array(repeating: 0, count: trendWeeks.count)
        var currentVolume: Double? = 0, priorVolume: Double? = 0, priorCount = 0

        for item in history where item.totalReps > 0 {
            let matching = item.workoutReport.map { report in report.sets.contains { $0.exercise == selectedExercise } }
                ?? (item.exerciseType == selectedExercise)
            guard matching else { continue }
            let reps = repetitions(in: item), volume = trainingWeight(in: item)
            if WatchWorkoutWeek.contains(item.date, in: week) {
                rows.append(item)
                counts[(calendar.component(.weekday, from: item.date) + 5) % 7] += reps
                currentVolume = currentVolume.flatMap { sum in volume.map { sum + $0 } }
            } else if WatchWorkoutWeek.contains(item.date, in: previous) {
                priorCount += reps
                priorVolume = priorVolume.flatMap { sum in volume.map { sum + $0 } }
            }
            for (index, interval) in trendWeeks.enumerated() where WatchWorkoutWeek.contains(item.date, in: interval) {
                trendTotals[index] += reps
            }
        }

        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")
        weeklyWorkouts = rows.sorted { $0.date > $1.date }
        weekCounts = counts
        weekWeight = currentVolume
        previousReps = priorCount
        previousWeight = priorVolume
        fourWeekTrend = trendWeeks.enumerated().map { index, interval in
            WeeklyTrendPoint(
                index: index,
                label: formatter.string(from: interval.start),
                reps: trendTotals[index],
                isSelected: index == trendWeeks.count - 1
            )
        }
    }

    private func repetitions(in workout: WorkoutHistory) -> Int {
        guard let report = workout.workoutReport else { return workout.totalReps }
        return report.sets.filter { $0.exercise == selectedExercise }.reduce(0) { $0 + $1.totalReps }
    }

    private func trainingWeight(in workout: WorkoutHistory) -> Double? {
        guard let report = workout.workoutReport else { return workout.totalWeight }
        guard report.hasKnownWeights else { return nil }
        return report.sets.filter { $0.exercise == selectedExercise }.reduce(0) { $0 + $1.totalWeight }
    }

    // MARK: - Helpers

    private var isCurrentWeek: Bool {
        WatchWorkoutWeek.interval(containing: currentWeekDate).start == WatchWorkoutWeek.interval(containing: Date()).start
    }

    private var todayWeekdayIndex: Int? {
        guard isCurrentWeek else { return nil }
        return (Calendar.current.component(.weekday, from: Date()) + 5) % 7
    }

    private func getWeekTitle() -> String {
        let week = WatchWorkoutWeek.interval(containing: currentWeekDate)
        let lastDay = week.end.addingTimeInterval(-1)
        let calendar = Calendar.current
        let formatter = DateFormatter()
        if calendar.isDate(week.start, equalTo: Date(), toGranularity: .year),
           calendar.isDate(lastDay, equalTo: Date(), toGranularity: .year) {
            formatter.setLocalizedDateFormatFromTemplate("Md")
            if calendar.isDate(week.start, equalTo: lastDay, toGranularity: .month) {
                return formatter.string(from: week.start) + "–" + calendar.component(.day, from: lastDay).formatted()
            }
            return formatter.string(from: week.start) + "–" + formatter.string(from: lastDay)
        }
        formatter.setLocalizedDateFormatFromTemplate("yyMd")
        return formatter.string(from: week.start) + "–" + formatter.string(from: lastDay)
    }

    private func getCurrentWeekTotal() -> Int { weekCounts.reduce(0, +) }
    private func getCurrentWeekTotalWeight() -> Double? { weekWeight }
    private func getRepChangeFromLastWeek() -> Int { getCurrentWeekTotal() - previousReps }
    private func getWeightChangeFromLastWeek() -> Double? {
        guard let current = weekWeight, let previous = previousWeight else { return nil }
        return current - previous
    }

    private func switchToNextWeek() {
        if let next = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: currentWeekDate) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { currentWeekDate = next }
        }
    }

    private func switchToPreviousWeek() {
        if let prev = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: currentWeekDate) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { currentWeekDate = prev }
        }
    }
}

// MARK: - 周导航行

struct WeekNavigatorRow: View {
    let title: String
    let accessibilityTitle: String
    let onPrev: () -> Void
    let onNext: () -> Void
    let isCurrentWeek: Bool

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onPrev) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(GymStyle.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "上一周"))
            .accessibilityIdentifier("history.week.previous")

            Text(title)
                .font(GymStyle.caption.monospacedDigit())
                .foregroundColor(GymStyle.ink)
                .frame(maxWidth: .infinity)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .accessibilityLabel(accessibilityTitle)

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isCurrentWeek ? GymStyle.ink.opacity(0.2) : GymStyle.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isCurrentWeek)
            .accessibilityLabel(String(localized: "下一周"))
            .accessibilityIdentifier("history.week.next")
        }
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - 数据统计行

struct StatsRow: View {
    let reps: Int
    let weight: Double?
    let repChange: Int?
    let weightChange: Double?

    var body: some View {
        HStack(spacing: 8) {
            StatCard(
                title: String(localized: "累计次数"),
                value: "\(reps)",
                unit: NSLocalizedString("times", comment: "次"),
                change: repChange.map(Double.init)
            )
            if let weight {
                StatCard(title: String(localized: "训练量"),
                         value: weight.formatted(.number.precision(.fractionLength(0...1))),
                         unit: NSLocalizedString("kg", comment: "kg"), change: weightChange)
            }
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let unit: String
    let change: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundStyle(GymStyle.muted)
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(unit).font(.system(size: 10)).foregroundStyle(GymStyle.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if let change {
                let positive = change > 0
                Text(String(localized: "上周 \(change >= 0 ? "+" : "−")\(abs(change).formatted(.number.precision(.fractionLength(0...1))))"))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(positive ? Color(red: 0.45, green: 0.85, blue: 0.56) : GymStyle.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 本周每日柱状图（含日均参考线与今日高亮）

struct SimpleBarChart: View {
    let counts: [Int]
    var todayIndex: Int? = nil

    private var chartData: [WeeklyChartData] {
        let labels = NSLocalizedString("week_days", comment: "一,二,三,四,五,六,日").components(separatedBy: ",")
        return counts.enumerated().map {
            WeeklyChartData(
                day: $0.offset,
                dayLabel: labels.indices.contains($0.offset) ? labels[$0.offset] : String($0.offset + 1),
                count: $0.element
            )
        }
    }

    private var activeAverage: Double? {
        let active = counts.filter { $0 > 0 }
        guard active.count >= 2 else { return nil }
        return Double(active.reduce(0, +)) / Double(active.count)
    }

    var body: some View {
        Group {
            if chartData.allSatisfy({ $0.count == 0 }) {
                HStack(spacing: 4) {
                    Image(systemName: "chart.bar")
                        .font(.system(size: 13))
                        .foregroundStyle(GymStyle.muted.opacity(0.45))
                    Text(NSLocalizedString("noData", comment: "暂无数据"))
                        .font(.system(size: 10))
                        .foregroundStyle(GymStyle.muted.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    if let avg = activeAverage {
                        RuleMark(y: .value("Avg", avg))
                            .lineStyle(StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                            .foregroundStyle(GymStyle.muted.opacity(0.5))
                    }
                    ForEach(chartData) { d in
                        let isToday = todayIndex == d.day
                        BarMark(
                            x: .value("Day", d.dayLabel),
                            y: .value("Count", d.count)
                        )
                        .foregroundStyle(
                            d.count > 0
                                ? LinearGradient(
                                    colors: isToday
                                        ? [GymStyle.accent, GymStyle.accent.opacity(0.85)]
                                        : [GymStyle.accent.opacity(0.82), GymStyle.accent.opacity(0.45)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                : LinearGradient(
                                    colors: [GymStyle.ink.opacity(0.08), GymStyle.ink.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                        )
                        .cornerRadius(3)
                    }
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.system(size: 10))
                            .foregroundStyle(GymStyle.muted)
                    }
                }
            }
        }
    }
}

// MARK: - 近 4 周趋势折线面积图

struct FourWeekTrendChart: View {
    let points: [WeeklyTrendPoint]

    var body: some View {
        if points.allSatisfy({ $0.reps == 0 }) {
            HStack(spacing: 4) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 13))
                    .foregroundStyle(GymStyle.muted.opacity(0.45))
                Text(NSLocalizedString("noData", comment: "暂无数据"))
                    .font(.system(size: 10))
                    .foregroundStyle(GymStyle.muted.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Chart(points) { point in
                AreaMark(
                    x: .value("Week", point.label),
                    y: .value("Reps", point.reps)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [GymStyle.accent.opacity(0.32), GymStyle.accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Week", point.label),
                    y: .value("Reps", point.reps)
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(GymStyle.accent)

                PointMark(
                    x: .value("Week", point.label),
                    y: .value("Reps", point.reps)
                )
                .symbolSize(point.isSelected ? 30 : 16)
                .foregroundStyle(point.isSelected ? GymStyle.ink : GymStyle.accent)
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.system(size: 9))
                        .foregroundStyle(GymStyle.muted)
                }
            }
            .padding(.top, 2)
        }
    }
}

// MARK: - 数据模型

struct WeeklyChartData: Identifiable {
    var id: Int { day }
    let day: Int
    let dayLabel: String
    let count: Int
}

struct WeeklyTrendPoint: Identifiable {
    var id: Int { index }
    let index: Int
    let label: String
    let reps: Int
    let isSelected: Bool
}
