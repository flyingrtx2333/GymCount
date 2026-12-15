import SwiftUI
import WatchKit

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
