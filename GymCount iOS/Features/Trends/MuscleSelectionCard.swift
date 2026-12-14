import SwiftUI

struct MuscleSelectionCard: View {
    let region: MuscleMapRegion
    let activity: RecordMuscleActivity
    let metric: RecordTrendMetric
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingRecords = false

    var body: some View {
        let goal = activity.progress(for: region)
        let tint = goal.reached ? Studio.success : MuscleHeatPalette.focus
        let volume = goal.volume
        let large = typeSize.isAccessibilitySize
        let title = Text(region.title).font(large ? .subheadline.bold() : .headline).foregroundStyle(Studio.ink)
        let status = HStack(spacing: 5) {
            if goal.showsProgress {
                Image(systemName: goal.reached ? "checkmark.circle.fill" : "circle.fill")
                    .font(goal.reached ? .footnote : .system(size: 7))
            }
            Text(goal.caption)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(goal.showsProgress ? tint : Studio.muted)

        return Button { showingRecords = true } label: {
            VStack(alignment: .leading, spacing: large ? 5 : 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { title.fixedSize(); Spacer(minLength: 0); status.fixedSize() }
                    VStack(alignment: .leading, spacing: 4) { title; status }
                }
                if goal.showsProgress {
                    HStack(spacing: 12) {
                        ProgressView(value: Double(goal.completed), total: Double(goal.planned))
                            .progressViewStyle(.linear).tint(tint).accessibilityHidden(true)
                        Text("\(goal.completed)/\(goal.planned) 组")
                            .font(.footnote.weight(.medium)).foregroundStyle(tint).layoutPriority(1)
                    }
                }
                HStack(spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) {
                            Text(volume.directSetsLabel)
                            measurements(volume)
                        }.fixedSize()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(volume.directSetsLabel)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 12) { measurements(volume) }.fixedSize()
                                VStack(alignment: .leading, spacing: 4) { measurements(volume) }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .font(large ? .caption : .subheadline).foregroundStyle(Studio.ink.opacity(0.75))
            }
            .monospacedDigit()
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(Studio.surface)
            .overlay(alignment: .top) { Divider() }
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioRowPressStyle())
        .accessibilityLabel(accessibilitySummary(goal))
        .accessibilityHint(Text("详情"))
        .accessibilityIdentifier("trend-muscle-detail")
        .sheet(isPresented: $showingRecords) {
            MuscleTrainingRecords(region: region, activity: activity, metric: metric)
        }
    }

    @ViewBuilder private func measurements(_ volume: RecordMuscleActivity.Volume) -> some View {
        if volume.repetitions > 0 { Text(RecordTrendMetric.reps.formatted(Double(volume.repetitions))) }
        if volume.peakWeight > 0 { Text(verbatim: volume.peakWeight.formatted() + " kg") }
    }

    private func accessibilitySummary(_ goal: RecordMuscleActivity.Progress) -> String {
        var parts = [region.title, goal.caption]
        if goal.showsProgress { parts.append(String(localized: "计划完成 \(goal.completed)/\(goal.planned) 组")) }
        let volume = goal.volume
        parts.append(volume.directSetsLabel)
        if volume.repetitions > 0 { parts.append(RecordTrendMetric.reps.formatted(Double(volume.repetitions))) }
        if volume.peakWeight > 0 {
            parts.append(String(localized: "最高负重") + " " + RecordTrendMetric.weight.formatted(volume.peakWeight))
        }
        return parts.joined(separator: " · ")
    }
}

private struct MuscleTrainingRecords: View {
    let region: MuscleMapRegion
    let activity: RecordMuscleActivity
    let metric: RecordTrendMetric
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let amount = activity.regions[region] {
                    if amount > 0 { LabeledContent(metric.title, value: metric.formatted(amount)) }
                } else {
                    Text("暂无训练记录").foregroundStyle(Studio.muted)
                }
                ForEach(ExerciseType.allCases, id: \.self) { exercise in
                    if let totals = activity.exercises[exercise],
                       let role = MuscleMapRegion.involvement(for: exercise).role(of: region) {
                        Section {
                            HStack(spacing: 10) {
                                RecordExerciseIcon(exercise: exercise, size: 36)
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 8) {
                                        Text(exercise.displayName).font(.headline)
                                        Text(role).font(.footnote.bold()).foregroundStyle(Studio.accent)
                                    }
                                    if totals.history.count > 1 { Text(totals.overall.summary).font(.subheadline) }
                                    if totals.planned > 0 {
                                        if totals.missingPlanSets && totals.completed < totals.planned {
                                            Text("计划 \(totals.planned) 组")
                                        } else {
                                            Text("计划完成 \(totals.completed)/\(totals.planned) 组")
                                        }
                                    }
                                }
                            }
                            .accessibilityElement(children: .combine)
                            ForEach(totals.history.sorted { $0.date > $1.date }) { entry in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.footnote).foregroundStyle(Studio.muted)
                                    Text(entry.volume.summary).font(.subheadline)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("trend-muscle-entry")
                            }
                        }
                    }
                }
            }
            .font(.subheadline).monospacedDigit()
            .accessibilityIdentifier("trend-muscle-records")
            .navigationTitle(region.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("trend-muscle-records-close")
                }
            }
        }
        .tint(Studio.accent)
        .presentationDragIndicator(.visible)
    }
}
