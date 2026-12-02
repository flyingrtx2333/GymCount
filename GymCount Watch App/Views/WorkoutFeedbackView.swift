import SwiftUI

struct WorkoutFeedbackView: View {
    let workout: WorkoutHistory
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = WorkoutFeedbackStore.shared
    @State private var actual = 0
    @State private var confirmed = false
    @State private var loaded = false
    @State private var entry: WorkoutFeedbackArchive.Entry?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GymStyle.spacing) {
                HStack(spacing: 6) {
                    Image(workout.exerciseType.icon).resizable().renderingMode(.template).scaledToFit()
                        .frame(width: 22, height: 22).foregroundStyle(GymStyle.accent).accessibilityHidden(true)
                    Text(workout.exerciseType.displayName).font(GymStyle.body)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(workout.date, format: .dateTime.month().day().hour().minute())
                        .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                    Spacer(minLength: 0)
                    Text(String(localized: "\(workout.totalReps) 次"))
                        .font(GymStyle.caption).monospacedDigit().fixedSize()
                }
                Rectangle().fill(GymStyle.line).frame(height: 0.5).padding(.vertical, 6).accessibilityHidden(true)
                if !loaded {
                    ProgressView()
                } else if let entry, entry.serverID != nil {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.largeTitle)
                    Text(String(localized: "反馈已提交，谢谢！")).font(GymStyle.body)
                    Text(String(localized: "实际次数：\(entry.actualCount ?? 0) 次")).font(GymStyle.body)
                    Button(String(localized: "完成")) { dismiss() }.buttonStyle(GymActionStyle())
                } else if entry?.recording != nil {
                    Text(String(localized: "实际次数")).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                    HStack(spacing: 4) {
                        CircleButton(icon: "minus", disabled: actual == 0 || locked) { actual -= 1 }
                            .accessibilityLabel(String(localized: "减少实际次数"))
                        Text("\(actual)").font(GymStyle.counter).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("feedback.actual")
                        CircleButton(icon: "plus", disabled: actual == 500 || locked) { actual += 1 }
                            .accessibilityLabel(String(localized: "增加实际次数"))
                    }
                    if entry?.actualCount == nil {
                        Toggle(String(localized: "已核对次数"), isOn: $confirmed).font(GymStyle.body)
                            .disabled(locked)
                        Text(String(localized: "提交后，开发者会保存本组动作、负重、次数、手腕采样、设备版本和随机安装编号，用于改进计数。"))
                            .font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                    }
                    if store.errorID == workout.id, let error = store.errorMessage {
                        Text(error).font(GymStyle.caption).foregroundStyle(.orange).accessibilityIdentifier("feedback.error")
                    }
                    if store.uploadingID == workout.id {
                        ProgressView(String(localized: "正在提交…")).font(GymStyle.caption)
                    } else {
                        Button(entry?.pending == true ? String(localized: "重试上传") : String(localized: "提交反馈")) {
                            Task { await store.upload(workout.id, actual: actual) }
                        }
                        .buttonStyle(GymActionStyle(primary: true))
                        .disabled((!confirmed && entry?.pending != true) || store.uploadingID != nil)
                        .accessibilityIdentifier("feedback.submit")
                    }
                } else {
                    Text(String(localized: "此记录没有可上传的采样"))
                        .font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                }
            }.gymPageContent()
        }
        .gymPage().gymNavigationTitle(String(localized: "计数反馈"), back: { dismiss() })
        .onAppear { store.clearError() }
        .task(id: store.revision) {
            let archive = store.archive, id = workout.id
            entry = try? await WorkoutFileIO.shared.perform { try archive.load(id) }
            if !loaded { actual = entry?.actualCount ?? min(500, workout.totalReps); loaded = true }
        }
    }

    private var locked: Bool { entry?.actualCount != nil || store.uploadingID != nil }
}

struct WorkoutSavedBanner: View {
    let workout: WorkoutHistory
    let feedback: () -> Void
    let close: () -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AccessibilityFocusState private var resultFocused: Bool
    @ScaledMetric(relativeTo: .caption) private var textSize: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.green).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "已保存"))
                        .font(.system(size: textSize, weight: .semibold))
                    Text(workout.exerciseType.displayName + " · " + String(localized: "\(workout.totalReps) 次"))
                        .font(.system(size: textSize)).lineLimit(nil)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityFocused($resultFocused)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(GymStyle.muted)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(WorkoutSavedButtonStyle())
                .accessibilityLabel(String(localized: "关闭"))
                .accessibilityIdentifier("workout.saved.close")
            }
            .padding(.leading, 10).padding(.trailing, 2).frame(minHeight: 44)
            Rectangle().fill(GymStyle.line).frame(height: 0.5).accessibilityHidden(true)
            Button(action: feedback) {
                HStack {
                    Text(String(localized: "计数反馈")).font(.system(size: textSize))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(GymStyle.accent)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(WorkoutSavedButtonStyle())
            .accessibilityIdentifier("workout.saved.feedback")
        }
        .foregroundStyle(GymStyle.ink)
        .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 14))
        .clipShape(RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 8)
        .onAppear { if voiceOver { resultFocused = true } }
    }
}

enum WorkoutSavedMotion {
    static func animation(isPresented: Bool, reduced: Bool) -> Animation {
        if reduced { return .easeOut(duration: 0.12) }
        return isPresented ? .spring(response: 0.28, dampingFraction: 0.92) : .easeInOut(duration: 0.16)
    }

    static func transition(reduced: Bool) -> AnyTransition {
        guard !reduced else { return .opacity }
        return .asymmetric(
            insertion: .offset(y: 8).combined(with: .opacity).combined(with: .scale(scale: 0.98)),
            removal: .offset(y: -3).combined(with: .opacity))
    }
}

private struct WorkoutSavedButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.1), value: configuration.isPressed)
    }
}
