import SwiftUI

struct WorkoutExerciseFilterSheet: View {
    @Binding var selection: ExerciseTagFilter
    let openSettings: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .caption) private var choiceWidth: CGFloat = 68

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GymStyle.spacing) {
                    Button(action: openSettings) {
                        Label(String(localized: "设置"), systemImage: "gearshape")
                    }
                    .buttonStyle(GymActionStyle())
                    .accessibilityIdentifier("workout.filter.settings")
                    choices(String(localized: "器械")) {
                        let equipment = Set(ExerciseType.trainingOptions.map(\.equipment))
                        ForEach(ExerciseEquipment.allCases.filter(equipment.contains), id: \.self) { item in
                            choice(item.title, selected: selection.equipment == item) {
                                selection.equipment = selection.equipment == item ? nil : item
                            }
                            .accessibilityIdentifier("workout.filter.equipment." + item.rawValue)
                        }
                    }
                    choices(String(localized: "肌群")) {
                        ForEach(ExerciseMuscle.allCases, id: \.self) { muscle in
                            choice(muscle.title, selected: selection.muscles.contains(muscle)) {
                                if !selection.muscles.insert(muscle).inserted {
                                    selection.muscles.remove(muscle)
                                }
                            }
                            .accessibilityIdentifier("workout.filter.muscle." + muscle.rawValue)
                        }
                    }
                    if !selection.isEmpty {
                        Button(String(localized: "清除筛选")) { selection = ExerciseTagFilter() }
                            .buttonStyle(GymActionStyle())
                            .accessibilityIdentifier("workout.filter.reset")
                    }
                }
                .gymPageContent()
            }
            .gymPage()
            .gymNavigationTitle(String(localized: "筛选"), back: { dismiss() })
        }
    }

    private func choices<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: choiceWidth), spacing: GymStyle.spacing)],
                      spacing: 0, content: content)
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                if selected {
                    Image(systemName: "checkmark").font(.caption2.bold()).accessibilityHidden(true)
                }
                Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 34)
            .foregroundStyle(selected ? GymStyle.onAccent : GymStyle.ink)
            .background(selected ? GymStyle.accent : GymStyle.surface, in: Capsule())
            .frame(minHeight: GymStyle.buttonHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
