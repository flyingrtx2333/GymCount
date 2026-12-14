import SwiftUI

struct RecordExerciseIcon: View {
    let exercise: ExerciseType
    var size: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    private var dimension: CGFloat { max(26, size) * min(1.3, max(1, textScale)) }
    var body: some View {
        ExerciseMotionImage(exercise: exercise, dimension: dimension)
            .frame(width: dimension, height: dimension)
            .accessibilityHidden(true)
    }
}

struct RecordExerciseLabel: View {
    let exercise: ExerciseType
    var size: CGFloat = 24
    var body: some View {
        HStack(spacing: 8) {
            RecordExerciseIcon(exercise: exercise, size: size)
            Text(exercise.recordName).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}

struct RecordFilterLabel: View {
    let title: String
    var exercise: ExerciseType? = nil
    var font: Font = Studio.Fonts.control
    var body: some View {
        HStack(spacing: 4) {
            if let exercise {
                RecordExerciseIcon(exercise: exercise, size: 20)
            }
            Text(title).font(font).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Studio.muted)
        }.foregroundStyle(Studio.ink).frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight).contentShape(Rectangle())
    }
}

extension RecordFilter {
    var exerciseSelectionTitle: String {
        let titles = [exercise?.recordName].compactMap { $0 } + (tags?.titles ?? [])
        return titles.isEmpty ? String(localized: "全部动作") : titles.joined(separator: " · ")
    }
}

struct RecordExerciseFilterButton: View {
    @Binding var filter: RecordFilter
    var expand = false
    var showRange = false
    @State private var presented = false

    private var title: String {
        let tags = filter.tags?.titles ?? []
        let titles = [filter.exercise?.recordName].compactMap { $0 } + tags
        guard !titles.isEmpty else { return String(localized: "筛选") }
        let summary = titles.prefix(2).joined(separator: " · ")
        return titles.count > 2 ? summary + " +\((titles.count - 2).formatted())" : summary
    }

    var body: some View {
        Button { presented = true } label: {
            Group {
                if showRange { RecordFilterLabel(title: filter.exerciseSelectionTitle, font: .subheadline.weight(.medium)) }
                else { Label(title, systemImage: "line.3.horizontal.decrease") }
            }
                .font(Studio.Fonts.control)
                .foregroundStyle(filter.hasExerciseSelection ? Studio.accent : Studio.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: Studio.controlHeight)
                .frame(maxWidth: expand ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(String(localized: "筛选") + (filter.hasExerciseSelection ? " · " + title : ""))
        .accessibilityValue(filter.exerciseSelectionTitle)
        .sheet(isPresented: $presented) {
            ExerciseSelectionSheet(filter: $filter)
        }
    }
}
