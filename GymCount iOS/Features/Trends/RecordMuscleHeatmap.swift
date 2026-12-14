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
