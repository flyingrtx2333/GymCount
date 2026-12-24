//
//  ContentView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI
import WatchKit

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
                   isAutomaticallySaved: dataManager.wholeWorkoutEndedAfterIdle,
                   repeatWorkout: {
                    guard let set = report.sets.last, let weight = set.repetitions.last?.weight else { return }
                    Task { @MainActor in
                        guard dataManager.completedWholeWorkout == report else { return }
                        selectedExercise = set.exercise
                        _ = await dataManager.startWholeWorkout(exerciseType: set.exercise, weight: weight)
                    }
                })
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

#Preview {
    ContentView()
        .environmentObject(DataManager.shared)
}
