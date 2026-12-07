//
//  HistoryView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import Charts
import WatchKit

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingHistory: Bool
    @State private var selectedExercise: ExerciseType = .benchPress
    @State private var currentWeekDate: Date = Date()
    @State private var feedbackWorkout: WorkoutHistory?
    @State private var weeklyWorkouts: [WorkoutHistory] = []
    @State private var weekCounts = Array(repeating: 0, count: 7)
    @State private var weekWeight: Double?
    @State private var previousReps = 0
    @State private var previousWeight: Double?
    @State private var showingExercisePicker = false
    @State private var showingWeekPicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let days = TrainingStreak(dates: dataManager.trainingDates, now: context.date).current
                    Label(String(localized: "连续 \(days) 天"), systemImage: "flame.fill")
                        .font(GymStyle.caption.weight(.semibold))
                        .foregroundStyle(days > 0 ? GymStyle.accent : GymStyle.muted)
                        .accessibilityIdentifier("workout.streak")
                }
                historyFilters
                Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)

                if weeklyWorkouts.isEmpty {
                    Text(NSLocalizedString("noData", comment: "暂无数据"))
                        .font(GymStyle.caption)
                        .foregroundStyle(GymStyle.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                    ForEach(weeklyWorkouts) { workout in
                        Button { feedbackWorkout = workout } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                ViewThatFits(in: .horizontal) {
                                    Text(workout.date, format: .dateTime.month().day().hour().minute()).fixedSize()
                                    HStack(spacing: 4) {
                                        Text(workout.date, format: .dateTime.month(.defaultDigits).day())
                                        Text(workout.date, style: .time)
                                    }.lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .font(GymStyle.caption).monospacedDigit()
                                .foregroundStyle(GymStyle.ink)
                                Spacer(minLength: 0)
                                HStack(alignment: .firstTextBaseline, spacing: 2) {
                                    Text(repetitions(in: workout).formatted()).font(GymStyle.body.weight(.semibold))
                                    Text(NSLocalizedString("times", comment: "次")).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                                }.monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(GymStyle.muted)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(workout.date.formatted(date: .abbreviated, time: .shortened))
                        .accessibilityValue(String(localized: "\(repetitions(in: workout)) 次"))
                        .accessibilityHint(workout.workoutReport == nil ? String(localized: "计数反馈") : String(localized: "训练报告"))
                        .accessibilityIdentifier("feedback.history." + workout.id.uuidString)
                        Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)
                    }
                }
            }
            .gymPageContent()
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
                    VStack(spacing: GymStyle.spacing) {
                        WeekNavigatorRow(
                            title: getWeekTitle(),
                            accessibilityTitle: dataManager.getWeekInfo(for: currentWeekDate).title,
                            onPrev: switchToPreviousWeek,
                            onNext: switchToNextWeek,
                            isCurrentWeek: isCurrentWeek
                        )
                        Button(String(localized: "本周")) { currentWeekDate = Date(); showingWeekPicker = false }
                            .buttonStyle(GymActionStyle())
                            .accessibilityIdentifier("history.week.current")
                        if !weeklyWorkouts.isEmpty {
                            StatsRow(reps: getCurrentWeekTotal(), weight: getCurrentWeekTotalWeight(),
                                     repChange: getRepChangeFromLastWeek(), weightChange: getWeightChangeFromLastWeek())
                                .padding(.vertical, 4)
                                .accessibilityIdentifier("history.week.summary")
                            SimpleBarChart(counts: weekCounts).frame(height: 72)
                                .accessibilityIdentifier("history.week.chart")
                        } else {
                            Text(NSLocalizedString("noData", comment: "暂无数据"))
                                .font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                        }
                    }.gymPageContent()
                }
                .gymPage()
                .gymNavigationTitle(String(localized: "周统计"), back: { showingWeekPicker = false }, backIdentifier: "history.week-back")
            }
        }
    }

    private var historyFilters: some View {
        HStack(spacing: 6) {
            Button { showingExercisePicker = true } label: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 3) {
                        Image(selectedExercise.icon).renderingMode(.original).resizable().scaledToFit()
                            .frame(width: 16, height: 16).accessibilityHidden(true)
                        Text(selectedExercise.displayName).font(GymStyle.caption)
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                    }.fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: 3) {
                        Text(selectedExercise.displayName).font(GymStyle.caption).lineLimit(2).minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                    }
                }
                .foregroundStyle(GymStyle.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(selectedExercise.displayName)
            .accessibilityIdentifier("history.exercise-filter")
            Button { showingWeekPicker = true } label: {
                HStack(spacing: 3) {
                    Text(getWeekTitle()).font(GymStyle.detail.monospacedDigit())
                        .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(String(localized: "周统计"))
            .accessibilityValue(dataManager.getWeekInfo(for: currentWeekDate).title)
            .accessibilityIdentifier("history.week-filter")
        }
        .buttonStyle(.plain)
    }

    private func refreshWeek(_ history: [WorkoutHistory]) {
        let week = WatchWorkoutWeek.interval(containing: currentWeekDate)
        let previous = WatchWorkoutWeek.interval(containing: week.start.addingTimeInterval(-1))
        var rows: [WorkoutHistory] = [], counts = Array(repeating: 0, count: 7)
        var currentVolume: Double? = 0, priorVolume: Double? = 0, priorCount = 0
        let calendar = Calendar.current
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
        }
        weeklyWorkouts = rows.sorted { $0.date > $1.date }
        weekCounts = counts; weekWeight = currentVolume
        previousReps = priorCount; previousWeight = priorVolume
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
        return formatter.string(from: week.start) + "\n" + formatter.string(from: lastDay)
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
                    .foregroundColor(GymStyle.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "上一周"))
            .accessibilityIdentifier("history.week.previous")

            Text(title)
                .font(GymStyle.detail)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .accessibilityLabel(accessibilityTitle)

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isCurrentWeek ? GymStyle.ink.opacity(0.2) : .secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isCurrentWeek)
            .accessibilityLabel(String(localized: "下一周"))
            .accessibilityIdentifier("history.week.next")
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - 数据统计行

struct StatsRow: View {
    let reps: Int
    let weight: Double?
    let repChange: Int?
    let weightChange: Double?

    var body: some View {
        HStack(spacing: 6) {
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
        VStack(alignment: .leading, spacing: 1) {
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
                Text(String(localized: "上周 \(change >= 0 ? "+" : "−")\(abs(change).formatted(.number.precision(.fractionLength(0...1))))"))
                    .font(GymStyle.detail)
                    .foregroundStyle(GymStyle.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 简洁柱状图（仅次数，清晰易读）

struct SimpleBarChart: View {
    let counts: [Int]
    private var chartData: [WeeklyChartData] {
        let labels = NSLocalizedString("week_days", comment: "一,二,三,四,五,六,日").components(separatedBy: ",")
        return counts.enumerated().map { WeeklyChartData(day: $0.offset, dayLabel: labels.indices.contains($0.offset) ? labels[$0.offset] : String($0.offset + 1), count: $0.element) }
    }

    var body: some View {
        Group {
            if chartData.allSatisfy({ $0.count == 0 }) {
                // 无数据空状态
                VStack(spacing: GymStyle.spacing) {
                    Image(systemName: "chart.bar")
                        .font(.title3)
                        .foregroundColor(GymStyle.ink.opacity(0.2))
                    Text(NSLocalizedString("noData", comment: "暂无数据"))
                        .font(GymStyle.detail)
                        .foregroundColor(GymStyle.ink.opacity(0.3))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.clear)
                )
            } else {
                Chart {
                    ForEach(chartData) { d in
                        BarMark(
                            x: .value("Day", d.dayLabel),
                            y: .value("Count", d.count)
                        )
                        .foregroundStyle(
                            d.count > 0
                                ? LinearGradient(
                                    colors: [GymStyle.accent, GymStyle.accent],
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
                            .font(GymStyle.detail)
                            .foregroundStyle(Color.secondary)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.clear)
                )
            }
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

// MARK: - Preview

#Preview {
    HistoryView(showingHistory: .constant(true))
        .environmentObject(DataManager.shared)
}
