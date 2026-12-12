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

    static func callouts(back: Bool, selection: Self?, values: [Self: Double]) -> [Self] {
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

    struct ExerciseTotals {
        var repetitions = 0
        var sets = 0
        var peakWeight: Double = 0
        var hasUngroupedReps = false
        var completed = 0
        var planned = 0

        mutating func include(_ record: PhoneTrainingSession, exercise: ExerciseType, reps: Int,
                              grouped: [Int]) {
            repetitions += reps
            sets += grouped.count
            if grouped.reduce(0, +) != reps { hasUngroupedReps = true }
            if exercise.equipment != .bodyweight, record.hasKnownWeight {
                peakWeight = max(peakWeight, record.maximumWeight(for: exercise))
            }
        }

        var summary: String {
            var parts = [RecordTrendMetric.reps.formatted(Double(repetitions))]
            if sets > 0 && !hasUngroupedReps {
                parts.append(sets == 1 ? String(localized: "1 组") : String(localized: "\(sets) 组"))
            }
            if peakWeight > 0 {
                parts.append(String(localized: "最高负重") + " " + RecordTrendMetric.weight.formatted(peakWeight))
            }
            if planned > 0 {
                if hasUngroupedReps && completed < planned {
                    parts.append(String(localized: "计划 \(planned) 组"))
                } else {
                    parts.append(String(localized: "计划完成 \(completed)/\(planned) 组"))
                }
            }
            return parts.joined(separator: " · ")
        }
    }

    private(set) var exercises: [ExerciseType: ExerciseTotals] = [:]

    // Count qualifying sets on each scheduled date, including days without
    // a record. Extra repetitions cannot satisfy a missed day or a later set.
    private mutating func applyPlan(_ schedule: TrainingPlanSchedule, filter: RecordFilter,
                                    days: [Int: TrainingPlanActivity.Day], now: Date, calendar: Calendar) {
        guard let key = schedule.startsOn, let start = TrainingPlanCalendar.date(for: key, in: calendar),
              start <= now, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              let range = filter.intersection(with: DateInterval(start: start, end: end), now: now, calendar: calendar)
        else { return }
        var date = range.start
        while date < range.end {
            if Task.isCancelled { return }
            if let plan = schedule.day(on: date, in: calendar) {
                let day = days[TrainingPlanCalendar.key(date, in: calendar)]
                for item in plan.exercises where filter.matchesExercise(item.exercise) {
                    exercises[item.exercise, default: ExerciseTotals()].planned += item.sets
                    exercises[item.exercise, default: ExerciseTotals()].completed += day?.completed(item) ?? 0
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
        for record in records where record.canAttributeTotalsToExercises {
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
                self.exercises[exercise, default: ExerciseTotals()].include(record, exercise: exercise, reps: reps, grouped: groups)
                if schedule.startsOn != nil, !groups.isEmpty {
                    let key = TrainingPlanCalendar.key(record.startTime, in: calendar)
                    days[key, default: TrainingPlanActivity.Day()].repsPerSet[exercise, default: []] += groups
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
        applyPlan(schedule, filter: filter, days: days, now: now, calendar: calendar)
        maximum = max(regions.values.max() ?? 0, muscles.values.max() ?? 0)
    }
}

enum MuscleHeatPalette {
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

struct RecordMuscleHeatmap: View {
    let activity: RecordMuscleActivity
    let metric: RecordTrendMetric
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var selection: MuscleMapRegion?
    @State private var showingBack = false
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
            detail
            if typeSize.isAccessibilitySize {
                legend
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12)], spacing: 0) {
                    muscleButtons
                }
            }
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
            turn(toBack: showingBack)
        }) {
            NavigationStack {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 12) {
                            diagram(height: min(580, max(482, geometry.size.height - 166)), inspector: true)
                            inspectorControls
                            detail
                            if typeSize.isAccessibilitySize { legend }
                            else {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 24)], spacing: 0) {
                                    muscleButtons
                                }
                            }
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

    @ViewBuilder private var detail: some View {
        if let selection {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(tint(activity.regions[selection])).frame(width: 7, height: 7)
                    Text(selection.title).font(Studio.Fonts.control)
                    Spacer(minLength: 0)
                    Text(value(activity.regions[selection])).font(Studio.Fonts.caption)
                        .monospacedDigit().foregroundStyle(Studio.muted)
                }
                ForEach(ExerciseType.allCases, id: \.self) { exercise in
                    if let totals = activity.exercises[exercise],
                       let role = MuscleMapRegion.involvement(for: exercise).role(of: selection) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                Text(exercise.displayName)
                                Text(role).foregroundStyle(Studio.accent)
                                Text(totals.summary).foregroundStyle(Studio.muted)
                            }.fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(exercise.displayName)
                                    Text(role).foregroundStyle(Studio.accent)
                                }
                                Text(totals.summary).foregroundStyle(Studio.muted)
                            }
                        }
                        .font(Studio.Fonts.caption).monospacedDigit()
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("trend-muscle-detail")
        }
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
        showingBack = back
        camera = MuscleCameraTarget(back: back, revision: camera.revision + 1)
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
        if selection == nil { isolated = false }
    }

    private func focus(_ muscle: ExerciseMuscle) {
        guard selection?.muscle != muscle else { selection = nil; isolated = false; return }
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
            heatScaleLegend
        }
        .background(
            RadialGradient(colors: [Studio.surface.opacity(colorScheme == .dark ? 0.93 : 0.38), Studio.background],
                           center: .center, startRadius: 0, endRadius: height * 0.66)
        )
        .clipShape(outline)
        .overlay { outline.strokeBorder(Studio.ink.opacity(0.17), lineWidth: Studio.hairline).allowsHitTesting(false) }
    }

    @ViewBuilder private func model(height: CGFloat, inspector: Bool) -> some View {
        if needsFlatMap {
            ZStack {
                Image("MuscleMapBase").resizable().foregroundStyle(tint(nil))
                ForEach(MuscleMapLayer.allCases, id: \.self) { layer in
                    let amount = activity.regions.filter { $0.key.flatLayer == layer }.values.max()
                    Image("MuscleMap" + layer.rawValue).resizable().foregroundStyle(tint(amount))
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
                    didTurn: { showingBack = $0 },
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
                        showingBack: showingBack,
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
                            Text(showingBack ? String(localized: "背面") : String(localized: "正面"))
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
                        turn(toBack: showingBack)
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

    private var legend: some View {
        VStack(alignment: .leading, spacing: 0) { muscleButtons }
    }

    private var muscleButtons: some View {
        ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .abs, .legs], id: \.self) { muscle in
            let amount = activity.muscles[muscle]
            let focused = selection?.muscle == muscle
            Button { focus(muscle) } label: {
                HStack(spacing: 7) {
                    ZStack {
                        if amount != nil { Circle().fill(tint(amount)) }
                        else { Circle().strokeBorder(Studio.muted.opacity(0.6)) }
                    }.frame(width: 8, height: 8)
                    Text(muscle.title).fontWeight(focused ? .semibold : .regular)
                        .foregroundStyle(focused || amount != nil ? Studio.ink : Studio.muted)
                    Spacer(minLength: 2)
                    if let amount, amount > 0 {
                        Text(metric.compactFormatted(amount)).monospacedDigit().foregroundStyle(Studio.muted)
                    }
                }
                .font(Studio.Fonts.caption)
                .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
            }
            .buttonStyle(RecordPressStyle())
            .accessibilityLabel(muscle.title)
            .accessibilityValue(value(amount))
            .accessibilityAddTraits(focused ? .isSelected : [])
            .accessibilityIdentifier("trend-muscle-" + muscle.rawValue)
        }
    }
}

// One label per height band keeps both sides clear of the silhouette.
private struct MuscleCalloutOverlay: View {
    let anchors: [MuscleMapRegion: ProjectedMuscleAnchor]
    let activity: RecordMuscleActivity
    let selection: MuscleMapRegion?
    let showingBack: Bool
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
                        context.stroke(line, with: .color(Studio.ink.opacity(0.82)), lineWidth: 0.75)
                        let dot = Path(ellipseIn: CGRect(x: item.anchor.x - item.radius, y: item.anchor.y - item.radius,
                                                        width: 2 * item.radius, height: 2 * item.radius))
                        context.fill(dot, with: .color(item.color))
                        context.stroke(dot, with: .color(.white), lineWidth: ProjectedMuscleAnchor.stroke)
                    }
                }
                .allowsHitTesting(false)
                ForEach(items) { item in
                    let width = (item.left ? item.end.x : size.width - item.end.x) - 12
                    Button { onSelect(item.id) } label: {
                        Text(item.id.calloutTitle)
                            .font(.system(size: 13, weight: selection == item.id ? .bold : .medium))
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
        let regions = MuscleMapRegion.callouts(back: showingBack, selection: selection, values: activity.regions)
        var items: [Callout] = regions.enumerated().compactMap { index, region in
            guard let pair = anchors[region] else { return nil }
            let left = pair.left
            let point = pair.point
            let margin = left ? point.x : size.width - point.x
            let inset = min(size.width * 0.26, margin - 25, size.width / 2 - size.height * 0.205)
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
