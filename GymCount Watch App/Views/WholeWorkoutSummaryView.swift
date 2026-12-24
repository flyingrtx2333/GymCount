import SwiftUI
import WatchKit

struct WholeWorkoutSummaryView: View {
    let report: WorkoutReport
    let close: () -> Void
    var warning: String? = nil
    var isNewlySaved = true
    var isAutomaticallySaved = false
    var repeatWorkout: (() -> Void)?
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
                    HStack(spacing: 6) {
                        Button(String(localized: "完成"), action: close)
                            .buttonStyle(GymActionStyle(primary: true))
                            .accessibilityIdentifier("whole.summary.done")
                        if let repeatWorkout {
                            Button(String(localized: "再来一次"), action: repeatWorkout)
                                .buttonStyle(GymActionStyle())
                                .accessibilityIdentifier("whole.summary.again")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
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
