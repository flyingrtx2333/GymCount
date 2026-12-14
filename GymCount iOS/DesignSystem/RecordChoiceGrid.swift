import SwiftUI

struct RecordChoiceGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var minimumWidth: CGFloat = 104
    @ViewBuilder var content: () -> Content

    var body: some View {
        let size: GridItem.Size = typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: minimumWidth)
        LazyVGrid(columns: [GridItem(size, spacing: 6)],
                  alignment: .leading, spacing: 6, content: content)
    }
}

struct RecordChoiceButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let selected: Bool
    let exercise: ExerciseType?
    let purpose: ExerciseSelectionSheet.Purpose?
    let action: () -> Void

    init(_ title: String, selected: Bool, exercise: ExerciseType? = nil, purpose: ExerciseSelectionSheet.Purpose? = nil, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.exercise = exercise
        self.purpose = purpose
        self.action = action
    }

    var body: some View {
        let selectable = exercise.map { purpose?.allows($0) ?? true } ?? true
        let manual = purpose == .training && exercise?.usesManualCounting == true
        let tint = selectable ? Studio.accent : Studio.muted
        Button(action: action) {
            HStack(spacing: 5) {
                if let exercise {
                    RecordExerciseIcon(exercise: exercise, size: 44)
                        .saturation(selectable ? 1 : 0)
                        .opacity(selectable ? 1 : 0.6)
                }
                VStack(spacing: 2) {
                    Text(title).fixedSize(horizontal: false, vertical: true)
                    if manual {
                        Text(String(localized: "手动计数")).font(.caption).foregroundStyle(Studio.muted)
                    }
                }
            }
            .font(Studio.Fonts.control)
            .foregroundStyle(selected ? tint : selectable ? Studio.ink : Studio.muted)
            .padding(.horizontal, typeSize.isAccessibilitySize ? 12 : 5)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            .background(selected ? tint.opacity(0.13) : Studio.surface,
                        in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Studio.controlRadius)
                    .strokeBorder(selected ? tint : Studio.line, lineWidth: selected ? 1 : Studio.hairline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(manual ? String(localized: "手动计数") : selectable ? "" : String(localized: "手表计数仍在校准"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
