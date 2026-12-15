import SwiftUI
import WatchKit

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
