import SwiftUI

enum MuscleMapRegion: String, CaseIterable {
    case chest = "Chest", shoulders = "Shoulders", biceps = "Biceps", triceps = "Triceps"
    case forearms = "Forearms", upperBack = "UpperBack", lowerBack = "LowerBack"
    case thighs = "Thighs", posteriorLegs = "PosteriorLegs"

    static func regions(for exercise: ExerciseType, muscle: ExerciseMuscle) -> [Self] {
        switch muscle {
        case .chest: [.chest]
        case .shoulders: [.shoulders]
        case .legs: [.thighs, .posteriorLegs]
        case .back: exercise == .deadlift ? [.upperBack, .lowerBack] : [.upperBack]
        case .arms:
            switch exercise {
            case .bicepCurl, .barbellRow: [.biceps]
            case .hammerCurl: [.biceps, .forearms]
            default: [.triceps]
            }
        }
    }
}

struct RecordMuscleActivity {
    // A present region with no measurement still has evidence of completed reps.
    private(set) var regions: [MuscleMapRegion: Double] = [:]
    private(set) var muscles: [ExerciseMuscle: Double] = [:]
    private(set) var maximum: Double = 0

    init(records: [PhoneTrainingSession], filter: RecordFilter, metric: RecordTrendMetric) {
        for record in records where record.sourceWorkoutReport == nil || record.reportMatchesCorrection {
            var localRegions: [MuscleMapRegion: Double] = [:]
            var localMuscles: [ExerciseMuscle: Double] = [:]
            let exercises = record.exercises
            for exercise in exercises where filter.matchesExercise(exercise) {
                let reps = record.repetitions(for: exercise)
                guard reps > 0 else { continue }
                let amount: Double
                switch metric {
                case .records: amount = 1
                case .reps: amount = Double(reps)
                case .weight: amount = record.hasKnownWeight ? record.maximumWeight(for: exercise) : 0
                case .active:
                    // Manual mixed sessions do not contain per-exercise times.
                    amount = exercises.count == 1 || record.sourceWorkoutReport != nil
                        ? record.measuredActiveDuration(for: exercise) ?? 0 : 0
                }
                func combined(_ previous: Double) -> Double {
                    metric == .weight || metric == .records ? max(previous, amount) : previous + amount
                }
                for muscle in exercise.muscles {
                    localMuscles[muscle] = combined(localMuscles[muscle] ?? 0)
                    for region in MuscleMapRegion.regions(for: exercise, muscle: muscle) {
                        localRegions[region] = combined(localRegions[region] ?? 0)
                    }
                }
            }
            // A session involving the same muscle twice still counts as one record.
            regions.merge(localRegions) { metric == .weight ? max($0, $1) : $0 + $1 }
            muscles.merge(localMuscles) { metric == .weight ? max($0, $1) : $0 + $1 }
        }
        maximum = regions.values.max() ?? 0
    }
}

struct RecordMuscleHeatmap: View {
    let activity: RecordMuscleActivity
    let metric: RecordTrendMetric
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("肌群热力图").font(Studio.Fonts.section)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) { diagram; legend }
            } else {
                HStack(spacing: 16) {
                    diagram
                    legend.frame(minWidth: 94, alignment: .leading)
                }.frame(maxWidth: 440).frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(Studio.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trend-muscle-heatmap")
    }

    private func tint(_ amount: Double?) -> Color {
        guard let amount else { return Studio.muted.opacity(0.28) }
        let ratio = activity.maximum > 0 ? min(1, amount / activity.maximum) : 0.45
        return Studio.accent.opacity(0.52 + 0.48 * ratio.squareRoot())
    }

    private var diagram: some View {
        ZStack {
            Image("MuscleMapBase").resizable().foregroundStyle(tint(nil))
            ForEach(MuscleMapRegion.allCases, id: \.self) { region in
                Image("MuscleMap" + region.rawValue).resizable().foregroundStyle(tint(activity.regions[region]))
            }
        }
        .aspectRatio(1340.0 / 1370.0, contentMode: .fit)
        .frame(maxWidth: .infinity).frame(height: 198)
        .accessibilityHidden(true)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .legs], id: \.self) { muscle in
                let amount = activity.muscles[muscle]
                HStack(spacing: 7) {
                    if amount != nil {
                        Circle().fill(tint(amount)).frame(width: 8, height: 8)
                    } else {
                        Circle().strokeBorder(Studio.muted.opacity(0.6)).frame(width: 8, height: 8)
                    }
                    Text(muscle.title).foregroundStyle(amount == nil ? Studio.muted : Studio.ink)
                    if let amount, amount > 0 {
                        Text(metric.compactFormatted(amount)).monospacedDigit().foregroundStyle(Studio.muted)
                    }
                }
                .font(Studio.Fonts.caption)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(muscle.title)
                .accessibilityValue(amount.map { $0 > 0 ? metric.formatted($0) : String(localized: "已训练") }
                    ?? String(localized: "未训练"))
                .accessibilityIdentifier("trend-muscle-" + muscle.rawValue)
            }
        }
    }
}
