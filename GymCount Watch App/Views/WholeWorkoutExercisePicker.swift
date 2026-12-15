import SwiftUI
import WatchKit

struct WholeWorkoutExercisePicker: View {
    let selected: ExerciseType?
    let choose: (ExerciseType) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
        ScrollView {
            VStack(spacing: GymStyle.spacing) {
                ForEach(ExerciseType.liveOptions, id: \.self) { exercise in
                    ExerciseCard(exercise: exercise, isSelected: exercise == selected) {
                        dismiss()
                        choose(exercise)
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("whole.switch." + exercise.rawValue)
                }
            }.gymPageContent()
        }.gymPage().gymNavigationTitle(String(localized: "切换动作"), back: { dismiss() }, fullHeightScroll: true)
        }
    }
}
