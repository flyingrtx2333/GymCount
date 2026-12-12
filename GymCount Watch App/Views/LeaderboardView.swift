//
//  LeaderboardView.swift
//  GymCount Watch App
//

import SwiftUI

private enum LeaderboardScope: String, CaseIterable {
    case week, allTime

    var title: String {
        switch self {
        case .week: String(localized: "本周")
        case .allTime: String(localized: "全部")
        }
    }
}

private struct ExerciseRankItem: Identifiable {
    var id: ExerciseType { exercise }
    let exercise: ExerciseType
    let reps: Int
    let sessions: Int
    let maxWeight: Double
    let totalVolume: Double
}

struct LeaderboardView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingLeaderboard: Bool
    @State private var scope: LeaderboardScope = .week
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var rankings: [ExerciseRankItem] {
        let week = WatchWorkoutWeek.interval(containing: Date())
        var repsByExercise: [ExerciseType: Int] = [:]
        var sessionsByExercise: [ExerciseType: Int] = [:]
        var maxWeightByExercise: [ExerciseType: Double] = [:]
        var volumeByExercise: [ExerciseType: Double] = [:]

        for item in dataManager.workoutHistory where item.totalReps > 0 {
            if scope == .week && !WatchWorkoutWeek.contains(item.date, in: week) { continue }
            if let report = item.workoutReport {
                let grouped = Dictionary(grouping: report.sets, by: \.exercise)
                for (exercise, sets) in grouped {
                    let reps = sets.reduce(0) { $0 + $1.totalReps }
                    guard reps > 0 else { continue }
                    repsByExercise[exercise, default: 0] += reps
                    sessionsByExercise[exercise, default: 0] += 1
                    if report.hasKnownWeights {
                        let peak = sets.map(\.maxWeight).max() ?? 0
                        maxWeightByExercise[exercise] = max(maxWeightByExercise[exercise] ?? 0, peak)
                        volumeByExercise[exercise, default: 0] += sets.reduce(0) { $0 + $1.totalWeight }
                    }
                }
            } else {
                let exercise = item.exerciseType
                repsByExercise[exercise, default: 0] += item.totalReps
                sessionsByExercise[exercise, default: 0] += 1
                if item.maxWeight > 0 {
                    maxWeightByExercise[exercise] = max(maxWeightByExercise[exercise] ?? 0, item.maxWeight)
                }
                if let volume = item.totalWeight, volume > 0 {
                    volumeByExercise[exercise, default: 0] += volume
                }
            }
        }

        return repsByExercise.map { exercise, reps in
            ExerciseRankItem(
                exercise: exercise,
                reps: reps,
                sessions: sessionsByExercise[exercise] ?? 0,
                maxWeight: maxWeightByExercise[exercise] ?? 0,
                totalVolume: volumeByExercise[exercise] ?? 0
            )
        }
        .sorted { lhs, rhs in
            if lhs.reps != rhs.reps { return lhs.reps > rhs.reps }
            return lhs.totalVolume > rhs.totalVolume
        }
    }

    var body: some View {
        let items = rankings
        let topReps = max(1, items.first?.reps ?? 1)
        let totalReps = items.reduce(0) { $0 + $1.reps }

        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                scopePicker

                if items.isEmpty {
                    emptyState
                } else {
                    summaryCard(champion: items[0], totalReps: totalReps)

                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        rankRow(item, rank: index + 1, topReps: topReps)
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
        .navigationBarBackButtonHidden(true)
        .tint(GymStyle.accent)
        .gymPage()
        .gymNavigationTitle(String(localized: "排行榜"), back: { showingLeaderboard = false }, fullHeightScroll: true)
    }

    private var scopePicker: some View {
        HStack(spacing: 4) {
            ForEach(LeaderboardScope.allCases, id: \.self) { option in
                let active = scope == option
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                        scope = option
                    }
                } label: {
                    Text(option.title)
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? GymStyle.onAccent : GymStyle.muted)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(active ? GymStyle.accent : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("leaderboard.scope." + option.rawValue)
            }
        }
        .padding(3)
        .background(GymStyle.surface, in: Capsule())
    }

    private func summaryCard(champion: ExerciseRankItem, totalReps: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 18))
                .foregroundStyle(GymStyle.accent)
                .frame(width: 30, height: 30)
                .background(GymStyle.accent.opacity(0.16), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(String(localized: "榜首 · \(champion.exercise.displayName)"))
                    .font(GymStyle.caption.weight(.semibold))
                    .foregroundStyle(GymStyle.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(String(localized: "总计 \(totalReps) 次"))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(GymStyle.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
    }

    private func rankRow(_ item: ExerciseRankItem, rank: Int, topReps: Int) -> some View {
        let ratio = min(1, max(0.08, CGFloat(item.reps) / CGFloat(topReps)))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("\(rank)")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(rank == 1 ? GymStyle.onAccent : GymStyle.ink)
                    .frame(width: 18, height: 18)
                    .background(rankColor(rank), in: Circle())

                Image(item.exercise.icon)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.exercise.displayName)
                        .font(GymStyle.caption.weight(.medium))
                        .foregroundStyle(GymStyle.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    if item.maxWeight > 0 {
                        Text(String(localized: "最重 \(item.maxWeight.formatted(.number.precision(.fractionLength(0...1)))) kg"))
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(GymStyle.muted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(item.reps.formatted())
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(rank == 1 ? GymStyle.accent : GymStyle.ink)
                    Text(NSLocalizedString("times", comment: "次"))
                        .font(.system(size: 9))
                        .foregroundStyle(GymStyle.muted)
                }
                .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.35))
                    Capsule().fill(rank == 1 ? GymStyle.accent : GymStyle.accent.opacity(0.55))
                        .frame(width: proxy.size.width * ratio)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("leaderboard.row." + item.exercise.rawValue)
    }

    private func rankColor(_ rank: Int) -> Color {
        switch rank {
        case 1: GymStyle.accent
        case 2: Color.white.opacity(0.24)
        case 3: Color.orange.opacity(0.35)
        default: Color.black.opacity(0.35)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "trophy")
                .font(.system(size: 20))
                .foregroundStyle(GymStyle.muted.opacity(0.6))
            Text(scope == .week ? String(localized: "本周暂无训练上榜") : NSLocalizedString("noData", comment: "暂无数据"))
                .font(GymStyle.caption)
                .foregroundStyle(GymStyle.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 10))
    }
}
