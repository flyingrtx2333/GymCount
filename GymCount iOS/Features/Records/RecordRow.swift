import SwiftUI

private struct RecordRowValues {
    let exercises: [ExerciseType]
    let count: String
    let hasNote: Bool
    let metadata: [String]
    let spokenLabel: String

    init(item: PhoneTrainingSession, filter: RecordFilter) {
        exercises = item.exercises.filter(filter.matchesExercise)
        let reps = filter.reps(item)
        let repetitions = String(localized: "\(reps) 次")
        let time = item.startTime.formatted(date: .omitted, time: .shortened)
        let load = item.hasKnownWeight && exercises.contains { $0.equipment != .bodyweight } ? filter.weight(item) : nil
        let weight = load.map { String(localized: "\($0.formatted()) 公斤") }
        let duration = filter.activeDuration(item).map(RecordTrendMetric.clock)
        hasNote = !(item.note ?? "").isEmpty
        // A session maximum is not necessarily the load of every repetition.
        let sets = weight != nil && exercises.count == 1 ? item.measuredSets.filter { filter.matchesExercise($0.exercise) } : []
        if let weight, sets.count == 1, let set = sets.first, set.reps == reps, set.weight == load {
            count = weight + " × " + repetitions
            metadata = [time, duration].compactMap { $0 }
        } else {
            count = repetitions
            metadata = [time, weight, duration].compactMap { $0 }
        }
        let spoken = exercises.map(\.recordName) + [repetitions, time, weight,
            duration.map { String(localized: "训练时长") + " " + $0 },
            hasNote ? String(localized: "有备注") : nil].compactMap { $0 }
        spokenLabel = spoken.joined(separator: ", ")
    }
}

struct RecordRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: PhoneTrainingSession
    let filter: RecordFilter

    var body: some View {
        let values = RecordRowValues(item: item, filter: filter)
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(values.exercises, id: \.self) { exercise in
                    HStack(alignment: .center, spacing: 8) {
                        RecordExerciseIcon(exercise: exercise, size: typeSize.isAccessibilitySize ? 44 : 68)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(exercise.recordName)
                                .font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            if exercise == values.exercises.last { metadata(values) }
                        }
                    }
                }
                if values.exercises.isEmpty { metadata(values) }
            }
            if !stacked { Spacer(minLength: 0) }
            RecordNumberText(value: values.count, numberFont: .body.weight(.semibold), unitFont: .subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }.padding(.vertical, 5).frame(minHeight: 78).foregroundStyle(Studio.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(values.spokenLabel)
    }

    private func metadata(_ values: RecordRowValues) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: values.metadata.joined(separator: typeSize.isAccessibilitySize ? "\n" : " · "))
                .monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if values.hasNote { Image(systemName: "text.alignleft") }
        }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
    }
}
