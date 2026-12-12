import SwiftUI

enum MuscleMapLayer: String, CaseIterable {
    case chest = "Chest", shoulders = "Shoulders", biceps = "Biceps", triceps = "Triceps"
    case forearms = "Forearms", upperBack = "UpperBack", lowerBack = "LowerBack"
    case thighs = "Thighs", posteriorLegs = "PosteriorLegs"
    case abs = "Abs", obliques = "Obliques"

    var muscle: ExerciseMuscle {
        switch self {
        case .chest: .chest
        case .abs, .obliques: .abs
        case .shoulders: .shoulders
        case .biceps, .triceps, .forearms: .arms
        case .upperBack, .lowerBack: .back
        case .thighs, .posteriorLegs: .legs
        }
    }
}

// Each value names exactly one bilateral anatomical structure in the bundled USD.
enum MuscleMapRegion: String, CaseIterable {
    case sternocostalPec = "sternocostal_part_of_pectoralis_major"
    case clavicularPec = "clavicular_part_of_pectoralis_major"
    case abdominalPec = "abdominal_part_of_pectoralis_major"
    case anteriorDeltoid = "clavicular_part_of_deltoid"
    case middleDeltoid = "acromial_part_of_deltoid"
    case posteriorDeltoid = "spinal_part_of_deltoid"
    case longBiceps = "long_head_of_biceps_brachii"
    case shortBiceps = "short_head_of_biceps_brachii"
    case brachialis = "brachialis"
    case brachioradialis = "brachioradialis"
    case lateralTriceps = "lateral_head_of_triceps_brachii"
    case longTriceps = "long_head_of_triceps_brachii"
    case medialTriceps = "medial_head_of_triceps_brachii"
    case latissimus = "latissimus_dorsi"
    case middleTrapezius = "transverse_part_of_trapezius"
    case majorRhomboid = "rhomboid_major"
    case minorRhomboid = "rhomboid_minor"
    case lumbarIliocostalis = "iliocostalis_lumborum"
    case thoracicIliocostalis = "iliocostalis_thoracis"
    case longissimus = "longissimus_thoracis"
    case spinalis = "spinalis_thoracis"
    case rectusAbdominis = "rectus_abdominis"
    case externalOblique = "external_oblique"
    case rectusFemoris = "rectus_femoris"
    case vastusLateralis = "vastus_lateralis"
    case vastusMedialis = "vastus_medialis"
    case vastusIntermedius = "vastus_intermedius"
    case gluteusMaximus = "gluteus_maximus"
    case longBicepsFemoris = "long_head_of_biceps_femoris"
    case shortBicepsFemoris = "short_head_of_biceps_femoris"
    case semitendinosus = "semitendinosus"
    case semimembranosus = "semimembranosus"

    var title: String {
        switch self {
        case .sternocostalPec: String(localized: "胸大肌胸肋部")
        case .clavicularPec: String(localized: "胸大肌锁骨部")
        case .abdominalPec: String(localized: "胸大肌腹部")
        case .anteriorDeltoid: String(localized: "三角肌前束")
        case .middleDeltoid: String(localized: "三角肌中束")
        case .posteriorDeltoid: String(localized: "三角肌后束")
        case .longBiceps: String(localized: "肱二头肌长头")
        case .shortBiceps: String(localized: "肱二头肌短头")
        case .brachialis: String(localized: "肱肌")
        case .brachioradialis: String(localized: "肱桡肌")
        case .lateralTriceps: String(localized: "肱三头肌外侧头")
        case .longTriceps: String(localized: "肱三头肌长头")
        case .medialTriceps: String(localized: "肱三头肌内侧头")
        case .latissimus: String(localized: "背阔肌")
        case .middleTrapezius: String(localized: "斜方肌中束")
        case .majorRhomboid: String(localized: "大菱形肌")
        case .minorRhomboid: String(localized: "小菱形肌")
        case .lumbarIliocostalis: String(localized: "髂肋肌腰部")
        case .thoracicIliocostalis: String(localized: "髂肋肌胸部")
        case .longissimus: String(localized: "胸最长肌")
        case .spinalis: String(localized: "胸棘肌")
        case .rectusAbdominis: String(localized: "腹直肌")
        case .externalOblique: String(localized: "腹外斜肌")
        case .rectusFemoris: String(localized: "股直肌")
        case .vastusLateralis: String(localized: "股外侧肌")
        case .vastusMedialis: String(localized: "股内侧肌")
        case .vastusIntermedius: String(localized: "股中间肌")
        case .gluteusMaximus: String(localized: "臀大肌")
        case .longBicepsFemoris: String(localized: "股二头肌长头")
        case .shortBicepsFemoris: String(localized: "股二头肌短头")
        case .semitendinosus: String(localized: "半腱肌")
        case .semimembranosus: String(localized: "半膜肌")
        }
    }

    var calloutTitle: String {
        switch self {
        case .sternocostalPec, .clavicularPec, .abdominalPec: String(localized: "胸大肌")
        case .anteriorDeltoid, .middleDeltoid, .posteriorDeltoid: String(localized: "三角肌")
        case .longBiceps, .shortBiceps: String(localized: "肱二头肌")
        case .brachialis: String(localized: "肱肌")
        case .brachioradialis: String(localized: "肱桡肌")
        case .lateralTriceps, .longTriceps, .medialTriceps: String(localized: "肱三头肌")
        case .latissimus: String(localized: "背阔肌")
        case .middleTrapezius: String(localized: "斜方肌")
        case .majorRhomboid, .minorRhomboid: String(localized: "菱形肌")
        case .lumbarIliocostalis, .thoracicIliocostalis, .longissimus, .spinalis: String(localized: "竖脊肌")
        case .rectusAbdominis: String(localized: "腹直肌")
        case .externalOblique: String(localized: "腹外斜肌")
        case .rectusFemoris: String(localized: "股直肌")
        case .vastusLateralis: String(localized: "股外侧肌")
        case .vastusMedialis: String(localized: "股内侧肌")
        case .vastusIntermedius: String(localized: "股中间肌")
        case .gluteusMaximus: String(localized: "臀大肌")
        case .longBicepsFemoris, .shortBicepsFemoris: String(localized: "股二头肌")
        case .semitendinosus: String(localized: "半腱肌")
        case .semimembranosus: String(localized: "半膜肌")
        }
    }

    var flatLayer: MuscleMapLayer {
        switch self {
        case .sternocostalPec, .clavicularPec, .abdominalPec: .chest
        case .rectusAbdominis: .abs
        case .externalOblique: .obliques
        case .anteriorDeltoid, .middleDeltoid, .posteriorDeltoid: .shoulders
        case .longBiceps, .shortBiceps, .brachialis: .biceps
        case .brachioradialis: .forearms
        case .lateralTriceps, .longTriceps, .medialTriceps: .triceps
        case .latissimus, .middleTrapezius, .majorRhomboid, .minorRhomboid: .upperBack
        case .lumbarIliocostalis, .thoracicIliocostalis, .longissimus, .spinalis: .lowerBack
        case .rectusFemoris, .vastusLateralis, .vastusMedialis, .vastusIntermedius: .thighs
        case .gluteusMaximus, .longBicepsFemoris, .shortBicepsFemoris, .semitendinosus, .semimembranosus: .posteriorLegs
        }
    }

    var muscle: ExerciseMuscle { flatLayer.muscle }

    var facesBack: Bool {
        switch self {
        case .posteriorDeltoid, .lateralTriceps, .longTriceps, .medialTriceps,
             .latissimus, .middleTrapezius, .majorRhomboid, .minorRhomboid,
             .lumbarIliocostalis, .thoracicIliocostalis, .longissimus, .spinalis,
             .gluteusMaximus, .longBicepsFemoris, .shortBicepsFemoris, .semitendinosus, .semimembranosus: true
        default: false
        }
    }

    // These structures are covered by other muscles on the cast. Only
    // the anatomical atlas has geometry for them, with its own camera.
    static let atlasOnly: Set<Self> = [
        .vastusIntermedius, .majorRhomboid, .minorRhomboid, .shortBicepsFemoris,
        .spinalis, .thoracicIliocostalis, .longissimus, .lumbarIliocostalis, .medialTriceps
    ]

    static func callouts(back: Bool, side: Bool, selection: Self?, values: [Self: Double]) -> [Self] {
        if side {
            var regions: [Self] = [.middleDeltoid, .brachioradialis, .vastusLateralis]
            if let selection, !atlasOnly.contains(selection) {
                switch selection.flatLayer {
                case .chest, .shoulders, .biceps, .triceps, .upperBack: regions[0] = selection
                case .abs, .obliques, .lowerBack, .forearms: regions[1] = selection
                case .thighs, .posteriorLegs: regions[2] = selection
                }
            }
            return regions
        }
        let bands: [[MuscleMapRegion]] = back ? [
            [.posteriorDeltoid, .middleTrapezius, .lateralTriceps, .longTriceps],
            [.latissimus],
            [.longBicepsFemoris, .semitendinosus, .semimembranosus, .gluteusMaximus]
        ] : [
            [.anteriorDeltoid, .middleDeltoid, .sternocostalPec, .clavicularPec, .abdominalPec, .longBiceps, .shortBiceps, .brachialis],
            [.rectusAbdominis, .externalOblique, .brachioradialis],
            [.vastusLateralis, .rectusFemoris, .vastusMedialis]
        ]
        return bands.compactMap { band in
            if let selection, band.contains(selection) { return selection }
            if band.contains(.sternocostalPec), let chest = values[.sternocostalPec],
               chest == band.compactMap({ values[$0] }).max() { return .sternocostalPec }
            return band.max { (values[$0] ?? -1) < (values[$1] ?? -1) }
        }
    }

    struct Involvement {
        let primary: [MuscleMapRegion]
        var assisting: [MuscleMapRegion] = []
        var stabilizing: [MuscleMapRegion] = []

        var regions: [MuscleMapRegion] { primary + assisting + stabilizing }

        func role(of region: MuscleMapRegion) -> String? {
            if primary.contains(region) { return String(localized: "主练") }
            if assisting.contains(region) { return String(localized: "辅助") }
            if stabilizing.contains(region) { return String(localized: "参与稳定") }
            return nil
        }
    }

    // Roles describe typical movement mechanics. The heat map reports linked
    // exercise totals, never a percentage of muscle activation or a load split.
    static func involvement(for exercise: ExerciseType) -> Involvement {
        let elbowExtension: [Self] = [.lateralTriceps, .longTriceps, .medialTriceps]
        let elbowFlexion: [Self] = [.longBiceps, .shortBiceps, .brachialis]
        let erectors: [Self] = [.lumbarIliocostalis, .thoracicIliocostalis, .longissimus, .spinalis]
        switch exercise {
        case .benchPress:
            return Involvement(primary: [.sternocostalPec, .clavicularPec, .abdominalPec],
                               assisting: [.anteriorDeltoid] + elbowExtension)
        case .overheadPress, .dumbbellShoulderPress:
            return Involvement(primary: [.anteriorDeltoid, .middleDeltoid], assisting: elbowExtension)
        case .frontRaise: return Involvement(primary: [.anteriorDeltoid])
        case .lateralRaise: return Involvement(primary: [.middleDeltoid])
        case .bicepCurl: return Involvement(primary: elbowFlexion, assisting: [.brachioradialis])
        case .hammerCurl:
            return Involvement(primary: [.brachialis, .brachioradialis], assisting: [.longBiceps, .shortBiceps])
        case .crunch: return Involvement(primary: [.rectusAbdominis])
        case .russianTwist: return Involvement(primary: [.externalOblique], stabilizing: [.rectusAbdominis])
        case .squat, .bulgarianSplitSquat:
            return Involvement(primary: [.vastusLateralis, .vastusMedialis, .vastusIntermedius, .gluteusMaximus],
                               assisting: [.rectusFemoris])
        case .deadlift:
            // The short head crosses the knee only. It is not a hip extensor.
            return Involvement(primary: [.gluteusMaximus, .longBicepsFemoris, .semitendinosus, .semimembranosus],
                               assisting: [.vastusLateralis, .vastusMedialis, .vastusIntermedius],
                               stabilizing: erectors + [.shortBicepsFemoris])
        case .barbellRow:
            return Involvement(primary: [.latissimus, .middleTrapezius, .majorRhomboid, .minorRhomboid],
                               assisting: [.posteriorDeltoid] + elbowFlexion, stabilizing: erectors)
        }
    }

}

struct RecordMuscleActivity {
    // A present region with no measurement still has evidence of completed reps.
    private(set) var regions: [MuscleMapRegion: Double] = [:]
    private(set) var muscles: [ExerciseMuscle: Double] = [:]
    private(set) var maximum: Double = 0

    struct Volume {
        var repetitions = 0
        var sets = 0
        var peakWeight: Double = 0
        var hasUngroupedReps = false

        mutating func add(_ other: Volume) {
            repetitions += other.repetitions
            sets += other.sets
            peakWeight = max(peakWeight, other.peakWeight)
            hasUngroupedReps = hasUngroupedReps || other.hasUngroupedReps
        }

        var directSetsLabel: String {
            if hasUngroupedReps { return String(localized: "组数不详") }
            return sets == 1 ? String(localized: "主练 1 组") : String(localized: "主练 \(sets) 组")
        }

        var summary: String {
            var parts = [RecordTrendMetric.reps.formatted(Double(repetitions))]
            if hasUngroupedReps {
                parts.append(String(localized: "组数不详"))
            } else if sets > 0 {
                parts.append(sets == 1 ? String(localized: "1 组") : String(localized: "\(sets) 组"))
            }
            if peakWeight > 0 {
                parts.append(String(localized: "最高负重") + " " + RecordTrendMetric.weight.formatted(peakWeight))
            }
            return parts.joined(separator: " · ")
        }
    }

    struct Entry: Identifiable {
        let id: UUID
        let date: Date
        let volume: Volume
    }

    struct ExerciseTotals {
        var history: [Entry] = []
        var overall = Volume()
        var recent = Volume()
        var completed = 0
        var planned = 0
        var missingPlanSets = false

        mutating func include(_ entry: Entry, inVolumeRange: Bool) {
            history.append(entry)
            overall.add(entry.volume)
            if inVolumeRange { recent.add(entry.volume) }
        }
    }

    struct Progress {
        let planned: Int
        let completed: Int
        let volume: Volume
        let missingPlanSets: Bool
        let customRange: Bool

        var reached: Bool { planned > 0 && completed == planned }
        var showsProgress: Bool { planned > 0 && (!missingPlanSets || reached) }

        var caption: String {
            if reached { return String(localized: "已达标") }
            if planned == 0 { return customRange ? String(localized: "所选时段") : String(localized: "近7天") }
            if missingPlanSets { return String(localized: "计划 \(planned) 组") }
            let remaining = planned - completed
            return remaining == 1 ? String(localized: "还差 1 组") : String(localized: "还差 \(remaining) 组")
        }
    }

    private var customRange = false

    // Add each primary movement once, even if it trains multiple heads of
    // the same muscle. A linked exercise is not necessarily a direct set.
    func progress(for region: MuscleMapRegion) -> Progress {
        progress { $0 == region }
    }

    func progress(for muscle: ExerciseMuscle) -> Progress {
        progress { $0.muscle == muscle }
    }

    private func progress(matching matches: (MuscleMapRegion) -> Bool) -> Progress {
        var planned = 0, completed = 0
        var overall = Volume(), recent = Volume()
        var missingPlanSets = false
        for (exercise, totals) in exercises where MuscleMapRegion.involvement(for: exercise).primary.contains(where: matches) {
            planned += totals.planned
            completed += totals.completed
            overall.add(totals.overall)
            recent.add(totals.recent)
            missingPlanSets = missingPlanSets || totals.missingPlanSets
        }
        return Progress(planned: planned, completed: completed, volume: planned > 0 ? overall : recent,
                        missingPlanSets: missingPlanSets, customRange: customRange)
    }

    private(set) var exercises: [ExerciseType: ExerciseTotals] = [:]

    // Count qualifying sets on each scheduled date, including days without
    // a record. Extra repetitions cannot satisfy a missed day or a later set.
    private mutating func applyPlan(_ schedule: TrainingPlanSchedule, filter: RecordFilter,
                                    days: [Int: TrainingPlanActivity.Day], unknown: [Int: Set<ExerciseType>],
                                    now: Date, calendar: Calendar) {
        guard let key = schedule.startsOn, let start = TrainingPlanCalendar.date(for: key, in: calendar),
              start <= now, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              let range = filter.intersection(with: DateInterval(start: start, end: end), now: now, calendar: calendar)
        else { return }
        var date = range.start
        while date < range.end {
            if Task.isCancelled { return }
            if let plan = schedule.day(on: date, in: calendar) {
                let key = TrainingPlanCalendar.key(date, in: calendar)
                let day = days[key]
                for item in plan.exercises where filter.matchesExercise(item.exercise) {
                    exercises[item.exercise, default: ExerciseTotals()].planned += item.sets
                    let count = day?.completed(item) ?? 0
                    exercises[item.exercise, default: ExerciseTotals()].completed += count
                    if count < item.sets, unknown[key]?.contains(item.exercise) == true {
                        exercises[item.exercise, default: ExerciseTotals()].missingPlanSets = true
                    }
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { return }
            date = next
        }
    }

    init(records: [PhoneTrainingSession], filter: RecordFilter, metric: RecordTrendMetric,
         schedule: TrainingPlanSchedule = TrainingPlanSchedule(), now: Date = .now) {
        let calendar = TrainingPlanCalendar.local
        var days: [Int: TrainingPlanActivity.Day] = [:]
        var unknown: [Int: Set<ExerciseType>] = [:]
        // A tapped chart bucket or explicit date selection has its own scope.
        // For longer rolling windows keep the fallback volume to seven local days.
        customRange = filter.period == .custom
        let recent = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        for record in records where record.startTime <= now && record.canAttributeTotalsToExercises {
            var localRegions: [MuscleMapRegion: Double] = [:]
            var localMuscles: [ExerciseMuscle: Double] = [:]
            let report = record.isSummary ? record.workoutReport : nil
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
                let groups: [Int]
                if record.isSummary {
                    if let report, report.totalReps == record.totalReps {
                        groups = report.sets.filter { $0.exercise == exercise && $0.totalReps > 0 }.map(\.totalReps)
                    } else {
                        groups = []
                    }
                } else {
                    groups = record.sets.filter { !$0.imported && $0.exercise == exercise && $0.reps > 0 }.map(\.reps)
                }
                let weight = exercise.equipment != .bodyweight && record.hasKnownWeight ? record.maximumWeight(for: exercise) : 0
                let volume = Volume(repetitions: reps, sets: groups.count, peakWeight: weight,
                                    hasUngroupedReps: groups.reduce(0, +) != reps)
                self.exercises[exercise, default: ExerciseTotals()].include(
                    Entry(id: record.id, date: record.startTime, volume: volume),
                    inVolumeRange: customRange || record.startTime >= recent
                )
                if schedule.startsOn != nil {
                    let key = TrainingPlanCalendar.key(record.startTime, in: calendar)
                    days[key, default: TrainingPlanActivity.Day()].repsPerSet[exercise, default: []] += groups
                    if volume.hasUngroupedReps { unknown[key, default: []].insert(exercise) }
                }
                let targets = MuscleMapRegion.involvement(for: exercise).regions
                for region in targets {
                    localRegions[region] = combined(localRegions[region] ?? 0)
                }
                for muscle in Set(targets.map(\.muscle)) {
                    localMuscles[muscle] = combined(localMuscles[muscle] ?? 0)
                }
            }
            // A session involving the same muscle twice still counts as one record.
            regions.merge(localRegions) { metric == .weight ? max($0, $1) : $0 + $1 }
            muscles.merge(localMuscles) { metric == .weight ? max($0, $1) : $0 + $1 }
        }
        applyPlan(schedule, filter: filter, days: days, unknown: unknown, now: now, calendar: calendar)
        maximum = max(regions.values.max() ?? 0, muscles.values.max() ?? 0)
    }
}

enum MuscleHeatPalette {
    static let focus = Studio.adaptive(0x914000, 0xFFD16B)
    static let gold = Color(uiColor: Studio.uiColor(0xFFB632))

    static func color(for amount: Double, maximum: Double) -> UInt32 {
        guard amount.isFinite, amount > 0, maximum > 0 else { return 0x9BA9C0 }
        let fraction = min(1, amount / maximum)
        switch fraction {
        case ..<0.35: return mix(0x527DEB, 0xAAA6F0, fraction / 0.35)
        case ..<0.70: return mix(0xAAA6F0, 0xF9B47A, (fraction - 0.35) / 0.35)
        default: return mix(0xF9B47A, 0xDC5350, (fraction - 0.70) / 0.30)
        }
    }

    static func mix(_ from: UInt32, _ to: UInt32, _ fraction: Double) -> UInt32 {
        func channel(_ shift: Int) -> UInt32 {
            let a = Double((from >> shift) & 255)
            let b = Double((to >> shift) & 255)
            return UInt32((a + (b - a) * fraction).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }
}

private struct MuscleSelectionCard: View {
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

struct RecordMuscleHeatmap: View {
    let activity: RecordMuscleActivity
    let metric: RecordTrendMetric
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var selection: MuscleMapRegion?
    private var showingBack: Bool { camera.back }
    private var showingSide: Bool { camera.side }
    @State private var camera = MuscleCameraTarget()
    @State private var needsFlatMap = false
    @State private var expanded = false
    @State private var isolated = false
    @State private var contextVisible = false
    @State private var projectedAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
    @State private var inspectorAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("肌群热力图").font(.headline.bold()).accessibilityAddTraits(.isHeader)
            diagram(height: typeSize.isAccessibilitySize ? 300 : 478)
            overview(inspector: false)
        }
        .foregroundStyle(Studio.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trend-muscle-heatmap")
        .accessibilityHidden(expanded)
        .sheet(isPresented: $expanded, onDismiss: {
            if let selection, MuscleMapRegion.atlasOnly.contains(selection) { self.selection = nil }
            isolated = false
            contextVisible = false
            inspectorAnchors = [:]
            camera.revision += 1
        }) {
            NavigationStack {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 12) {
                            diagram(height: min(580, max(482, geometry.size.height - 166)), inspector: true)
                            inspectorControls
                            overview(inspector: true)
                        }
                        .frame(maxWidth: 500).padding(.horizontal, Studio.inset)
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("trend-muscle-inspector")
                }
                .background(Studio.background)
                .navigationTitle(Text("肌群热力图"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { turnButton }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { expanded = false }
                            .accessibilityIdentifier("trend-muscle-close")
                    }
                }
            }
            .foregroundStyle(Studio.ink).tint(Studio.accent)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var turnButton: some View {
        Button { turn(toBack: !showingBack) } label: {
            Label(showingBack ? String(localized: "正面") : String(localized: "背面"), systemImage: "arrow.triangle.2.circlepath")
                .font(Studio.Fonts.control).foregroundStyle(Studio.accent)
                .frame(minWidth: 44, minHeight: Studio.controlHeight)
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(showingBack ? String(localized: "转到正面") : String(localized: "转到背面"))
        .accessibilityIdentifier("trend-muscle-turn")
    }

    private var heatScaleLegend: some View {
        HStack(spacing: 8) {
            if activity.maximum > 0 { Text(metric.compactFormatted(0)) }
            LinearGradient(
                colors: [0.01, 0.35, 0.70, 1].map {
                    Color(uiColor: Studio.uiColor(MuscleHeatPalette.color(for: $0, maximum: 1)))
                },
                startPoint: .leading, endPoint: .trailing
            )
            .frame(maxWidth: 252).frame(height: 9).clipShape(Capsule())
            if activity.maximum > 0 { Text(metric.compactFormatted(activity.maximum)) }
        }
        .opacity(activity.maximum > 0 ? 1 : 0)
        .font(.footnote.monospacedDigit())
        .padding(.horizontal, 26).padding(.bottom, 15)
        .accessibilityHidden(true)
    }

    private var inspectorControls: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .abs, .legs], id: \.self) { muscle in
                    Menu(muscle.title) {
                        ForEach(MuscleMapRegion.allCases.filter { $0.muscle == muscle }, id: \.self) { region in
                            Button {
                                inspect(region)
                            } label: {
                                if activity.regions[region] != nil { Label(region.title, systemImage: "circle.fill") }
                                else { Text(region.title) }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(selection?.title ?? String(localized: "选择肌肉"))
                    Image(systemName: "chevron.down").font(.caption2)
                }
            }
            .accessibilityIdentifier("trend-muscle-picker")
            if let selection {
                Spacer(minLength: 0)
                Button(isolated ? String(localized: "显示全身") : String(localized: "单看这块肌肉")) {
                    contextVisible = false
                    isolated.toggle()
                    if !isolated && MuscleMapRegion.atlasOnly.contains(selection) { self.selection = nil }
                }
                .accessibilityIdentifier("trend-muscle-isolate")
            }
        }
        .font(Studio.Fonts.control)
        .frame(minHeight: Studio.controlHeight)
    }

    private func turn(toBack back: Bool) {
        camera = MuscleCameraTarget(yaw: back ? .pi : 0, revision: camera.revision + 1)
    }

    private func inspect(_ region: MuscleMapRegion) {
        selection = region
        let deep = MuscleMapRegion.atlasOnly.contains(region)
        if deep {
            expanded = true
            isolated = true
        }
        contextVisible = deep
        if !needsFlatMap { turn(toBack: region.facesBack) }
    }

    private func select(_ region: MuscleMapRegion?) {
        selection = selection == region ? nil : region
        if selection == nil {
            isolated = false
            contextVisible = false
        }
    }

    private func focus(_ muscle: ExerciseMuscle) {
        let candidates = MuscleMapRegion.allCases.filter { $0.muscle == muscle }
        // Prefer a measured surface. Keep the front-facing default in a tie.
        guard var region = candidates.first else { return }
        for candidate in candidates.dropFirst() where (activity.regions[candidate] ?? -1) > (activity.regions[region] ?? -1) {
            region = candidate
        }
        inspect(region)
    }

    private func value(_ amount: Double?) -> String {
        guard let amount else { return String(localized: "未训练") }
        return amount > 0 ? metric.formatted(amount) : String(localized: "已训练")
    }

    private func tint(_ amount: Double?) -> Color {
        guard let amount else { return Studio.muted.opacity(0.28) }
        return Color(uiColor: Studio.uiColor(MuscleHeatPalette.color(for: amount, maximum: activity.maximum)))
    }

    private func diagram(height: CGFloat, inspector: Bool = false) -> some View {
        let outline = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 5) {
            if inspector {
                model(height: height, inspector: true)
            } else {
                Color.clear.aspectRatio(0.86, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: height)
                    .overlay {
                        GeometryReader { proxy in
                            model(height: proxy.size.height, inspector: false)
                        }
                    }
            }
            if let selection {
                MuscleSelectionCard(region: selection, activity: activity, metric: metric)
                    .accessibilityHidden(!inspector && expanded)
            } else {
                heatScaleLegend
            }
        }
        .background(
            RadialGradient(colors: [Studio.surface.opacity(colorScheme == .dark ? 0.93 : 0.38), Studio.background],
                           center: .center, startRadius: 0, endRadius: height * 0.66)
        )
        .clipShape(outline)
        .overlay { outline.strokeBorder(Studio.ink.opacity(0.17), lineWidth: Studio.hairline).allowsHitTesting(false) }
    }

    private func model(height: CGFloat, inspector: Bool) -> some View {
        anatomy(height: height, inspector: inspector)
            .overlay(alignment: inspector ? .topLeading : .topTrailing) {
                if selection != nil {
                    Button { select(nil) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Studio.ink)
                            .frame(width: 28, height: 28)
                            .background(Studio.ink.opacity(0.07), in: Circle())
                            .padding(9).contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .accessibilityLabel(Text("清除选择"))
                    .accessibilityIdentifier("trend-muscle-clear")
                    .accessibilityHidden(!inspector && expanded)
                    .padding(.trailing, inspector || needsFlatMap ? 0 : 46)
                }
            }
    }

    @ViewBuilder private func anatomy(height: CGFloat, inspector: Bool) -> some View {
        if needsFlatMap {
            ZStack {
                Image("MuscleMapBase").resizable().foregroundStyle(tint(nil))
                ForEach(MuscleMapLayer.allCases, id: \.self) { layer in
                    let amount = activity.regions.filter { $0.key.flatLayer == layer }.values.max()
                    let selected = selection?.flatLayer == layer
                    Image("MuscleMap" + layer.rawValue).resizable()
                        .foregroundStyle(selected ? MuscleHeatPalette.gold : tint(amount))
                        .opacity(selected || selection == nil ? 1 : 0.5)
                }
            }
            .aspectRatio(1340.0 / 1370.0, contentMode: .fit)
            .frame(maxWidth: .infinity).frame(height: height).accessibilityHidden(true)
        } else {
            let anchors = inspector ? inspectorAnchors : projectedAnchors
            ZStack {
                MuscleAnatomyView(
                    activity: activity,
                    selected: selection,
                    inspector: inspector,
                    isolated: inspector && isolated,
                    contextVisible: inspector && isolated && contextVisible,
                    target: camera,
                    reduceMotion: reduceMotion,
                    pick: { region in
                        if let region, MuscleMapRegion.atlasOnly.contains(region) {
                            inspect(region)
                        } else {
                            select(region)
                        }
                    },
                    didTurn: { camera = $0 },
                    onAnchorsChange: { updated in
                        if inspector { inspectorAnchors = updated }
                        else { projectedAnchors = updated }
                    },
                    unavailable: { needsFlatMap = true }
                )

                if !typeSize.isAccessibilitySize && !(inspector && isolated) {
                    MuscleCalloutOverlay(
                        anchors: anchors,
                        activity: activity,
                        selection: selection,
                        onSelect: select
                    )
                }
            }
            .frame(maxWidth: .infinity).frame(height: height)
            .clipped()
            .overlay(alignment: .topLeading) {
                if !inspector {
                    Button { turn(toBack: !showingBack) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 12, weight: .semibold))
                            Text(showingSide ? String(localized: "侧面") :
                                    showingBack ? String(localized: "背面") : String(localized: "正面"))
                                .font(.footnote.weight(.medium))
                        }
                        .foregroundStyle(Studio.accent)
                        .padding(.horizontal, 11).frame(minHeight: 28)
                        .background(Studio.accent.opacity(0.08), in: Capsule())
                        .overlay(Capsule().strokeBorder(Studio.accent.opacity(0.30), lineWidth: Studio.hairline))
                        .padding(9).contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .accessibilityLabel(showingBack ? String(localized: "转到正面") : String(localized: "转到背面"))
                    .accessibilityIdentifier("trend-muscle-flip")
                }
            }
            .overlay(alignment: .topTrailing) {
                if inspector && isolated {
                    Button {
                        contextVisible.toggle()
                    } label: {
                        Label(contextVisible ? String(localized: "单独查看") : String(localized: "解剖定位"),
                              systemImage: "square.3.layers.3d")
                            .font(Studio.Fonts.caption)
                            .foregroundStyle(Studio.accent)
                            .padding(.horizontal, 11).frame(minHeight: 28)
                            .background(Studio.accent.opacity(0.08), in: Capsule())
                            .padding(9).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("trend-muscle-context")
                } else if !inspector {
                    Button {
                        camera.revision += 1
                        expanded = true
                    } label: {
                        Image(systemName: "arrow.down.left.and.arrow.up.right")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Studio.accent)
                            .frame(width: 28, height: 28)
                            .background(Studio.accent.opacity(0.08), in: Circle())
                            .overlay(Circle().strokeBorder(Studio.accent.opacity(0.30), lineWidth: Studio.hairline))
                            .padding(9).contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .accessibilityLabel(String(localized: "放大肌群模型"))
                    .accessibilityIdentifier("trend-muscle-expand")
                }
            }
        }
    }

    @ViewBuilder private func overview(inspector: Bool) -> some View {
        if selection == nil {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { muscleButtons }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: inspector ? 145 : 112), spacing: inspector ? 24 : 12)], spacing: 0) {
                    muscleButtons
                }
            }
        }
    }

    private var muscleButtons: some View {
        ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .abs, .legs], id: \.self) { muscle in
            let amount = activity.muscles[muscle]
            let progress = activity.progress(for: muscle)
            Button { focus(muscle) } label: {
                HStack(spacing: 7) {
                    ZStack {
                        if amount != nil { Circle().fill(tint(amount)) }
                        else { Circle().strokeBorder(Studio.muted.opacity(0.6)) }
                    }.frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(muscle.title).foregroundStyle(amount != nil ? Studio.ink : Studio.muted)
                            Spacer(minLength: 2)
                            if let amount, amount > 0 {
                                Text(metric.compactFormatted(amount)).monospacedDigit()
                                    .foregroundStyle(Studio.muted)
                            }
                        }
                        if progress.planned > 0 {
                            Text(progress.caption).font(Studio.Fonts.axis.bold())
                                .foregroundStyle(progress.reached ? Studio.success : Studio.warning)
                        }
                    }
                }
                .font(Studio.Fonts.caption)
                .padding(.horizontal, 6).padding(.vertical, 4)
                .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
            }
            .buttonStyle(RecordPressStyle())
            .accessibilityLabel(muscle.title)
            .accessibilityValue(progress.planned > 0 ? value(amount) + " · " + progress.caption : value(amount))
            .accessibilityIdentifier("trend-muscle-" + muscle.rawValue)
        }
    }
}

// One label per height band keeps both sides clear of the silhouette.
private struct MuscleCalloutOverlay: View {
    let anchors: [MuscleMapRegion: ProjectedMuscleAnchor]
    let activity: RecordMuscleActivity
    let selection: MuscleMapRegion?
    let onSelect: (MuscleMapRegion?) -> Void

    private struct Callout: Identifiable {
        let id: MuscleMapRegion
        let anchor: CGPoint
        let radius: CGFloat
        var end: CGPoint
        let left: Bool
        let color: Color
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let items = callouts(in: size)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for item in items {
                        let dx = item.end.x - item.anchor.x
                        var line = Path()
                        line.move(to: item.anchor)
                        line.addLine(to: CGPoint(x: item.anchor.x + min(18, abs(dx) * 0.48) * (item.left ? -1 : 1),
                                                 y: item.end.y))
                        line.addLine(to: item.end)
                        let focused = item.id == selection
                        let ink = focused ? MuscleHeatPalette.focus : Studio.ink.opacity(selection == nil ? 0.82 : 0.42)
                        if focused {
                            context.stroke(line, with: .color(Studio.background.opacity(0.84)), lineWidth: 3.5)
                        }
                        context.stroke(line, with: .color(ink), lineWidth: focused ? 1.8 : 0.75)
                        let dot = Path(ellipseIn: CGRect(x: item.anchor.x - item.radius, y: item.anchor.y - item.radius,
                                                        width: 2 * item.radius, height: 2 * item.radius))
                        context.fill(dot, with: .color(focused ? MuscleHeatPalette.focus : item.color))
                        context.stroke(dot, with: .color(.white), lineWidth: ProjectedMuscleAnchor.stroke)
                    }
                }
                .allowsHitTesting(false)
                ForEach(items) { item in
                    let width = (item.left ? item.end.x : size.width - item.end.x) - 12
                    Button { onSelect(item.id) } label: {
                        Group {
                            if selection == item.id {
                                ViewThatFits(in: .horizontal) {
                                    Text(item.id.title).fixedSize()
                                    Text(item.id.title).font(.system(size: 11, weight: .bold)).fixedSize()
                                    Text(item.id.calloutTitle).fixedSize()
                                    Text(item.id.calloutTitle).font(.system(size: 11, weight: .bold))
                                        .lineLimit(2).multilineTextAlignment(.center)
                                }
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 4).padding(.vertical, 3)
                                .foregroundStyle(MuscleHeatPalette.focus)
                                .background(MuscleHeatPalette.gold.opacity(0.20), in: RoundedRectangle(cornerRadius: 8))
                            } else {
                                Text(item.id.calloutTitle)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Studio.ink.opacity(selection == nil ? 1 : 0.58))
                            }
                        }
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: width, height: 44, alignment: item.left ? .trailing : .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .position(x: item.end.x + (width / 2 + 5) * (item.left ? -1 : 1), y: item.end.y)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func callouts(in size: CGSize) -> [Callout] {
        guard size.width > 240, !anchors.isEmpty else { return [] }
        let regions = anchors.keys.sorted { (anchors[$0]?.point.y ?? 0) < (anchors[$1]?.point.y ?? 0) }
        var items: [Callout] = regions.enumerated().compactMap { index, region in
            guard let pair = anchors[region] else { return nil }
            let left = pair.left
            let point = pair.point
            let margin = left ? point.x : size.width - point.x
            let inset = min(size.width * 0.29, margin - 16, size.width / 2 - size.height * 0.198)
            guard inset >= 48 else { return nil }
            // Route the gluteal leader below the hand.
            let offset: CGFloat = region == .gluteusMaximus ? size.height * 0.105 : [-14, 0, 14][index]
            let end = CGPoint(x: left ? inset : size.width - inset, y: max(55, point.y + offset))
            let color = activity.regions[region].map {
                Color(uiColor: Studio.uiColor(MuscleHeatPalette.color(for: $0, maximum: activity.maximum)))
            } ?? Studio.muted
            return Callout(id: region, anchor: point, radius: pair.radius, end: end, left: left, color: color)
        }
        // Mirrored pins can put adjacent labels on one side. Stack by the
        // projected height so their leaders and 44-point targets stay apart.
        for left in [true, false] {
            let order = items.indices.filter { items[$0].left == left }.sorted { items[$0].anchor.y < items[$1].anchor.y }
            var top: CGFloat = 55
            for index in order {
                items[index].end.y = max(top, items[index].end.y)
                top = items[index].end.y + Studio.controlHeight
            }
        }
        return items
    }
}
