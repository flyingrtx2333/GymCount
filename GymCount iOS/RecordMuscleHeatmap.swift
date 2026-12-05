import SwiftUI

enum MuscleMapLayer: String, CaseIterable {
    case chest = "Chest", shoulders = "Shoulders", biceps = "Biceps", triceps = "Triceps"
    case forearms = "Forearms", upperBack = "UpperBack", lowerBack = "LowerBack"
    case thighs = "Thighs", posteriorLegs = "PosteriorLegs"

    var muscle: ExerciseMuscle {
        switch self {
        case .chest: .chest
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

    var flatLayer: MuscleMapLayer {
        switch self {
        case .sternocostalPec, .clavicularPec, .abdominalPec: .chest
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

    static func regions(for exercise: ExerciseType) -> [Self] {
        switch exercise {
        case .benchPress:
            [.sternocostalPec, .clavicularPec, .abdominalPec, .anteriorDeltoid, .lateralTriceps, .longTriceps, .medialTriceps]
        case .overheadPress, .dumbbellShoulderPress:
            [.anteriorDeltoid, .middleDeltoid, .lateralTriceps, .longTriceps, .medialTriceps]
        case .frontRaise: [.anteriorDeltoid]
        case .lateralRaise:
            [.middleDeltoid]
        case .bicepCurl:
            [.longBiceps, .shortBiceps, .brachialis]
        case .hammerCurl:
            [.brachialis, .brachioradialis, .longBiceps, .shortBiceps]
        case .squat, .bulgarianSplitSquat:
            [.rectusFemoris, .vastusLateralis, .vastusMedialis, .vastusIntermedius, .gluteusMaximus]
        case .deadlift:
            [.gluteusMaximus, .longBicepsFemoris, .semitendinosus, .semimembranosus,
             .lumbarIliocostalis, .thoracicIliocostalis, .longissimus, .spinalis]
        case .barbellRow:
            [.latissimus, .middleTrapezius, .posteriorDeltoid, .majorRhomboid, .minorRhomboid, .longBiceps, .shortBiceps, .brachialis]
        }
    }
}

struct RecordMuscleActivity {
    // A present region with no measurement still has evidence of completed reps.
    private(set) var regions: [MuscleMapRegion: Double] = [:]
    private(set) var muscles: [ExerciseMuscle: Double] = [:]
    private(set) var maximum: Double = 0

    init(records: [PhoneTrainingSession], filter: RecordFilter, metric: RecordTrendMetric) {
        for record in records where record.canAttributeTotalsToExercises {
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
                let targets = MuscleMapRegion.regions(for: exercise)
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
        maximum = max(regions.values.max() ?? 0, muscles.values.max() ?? 0)
    }
}

enum MuscleHeatPalette {
    static func color(for amount: Double, maximum: Double) -> UInt32 {
        guard amount.isFinite, amount > 0, maximum > 0 else { return 0x9BA9C0 }
        let fraction = min(1, amount / maximum)
        switch fraction {
        case ..<0.35: return mix(0x3065DB, 0x9D8BE0, fraction / 0.35)
        case ..<0.70: return mix(0x9D8BE0, 0xF59A79, (fraction - 0.35) / 0.35)
        default: return mix(0xF59A79, 0xDE2C4A, (fraction - 0.70) / 0.30)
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
    @State private var selection: MuscleMapRegion?
    @State private var showingBack = false
    @State private var camera = MuscleCameraTarget()
    @State private var needsFlatMap = false
    @State private var expanded = false
    @State private var isolated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("肌群热力图").font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if !needsFlatMap {
                    turnButton
                    Button {
                        turn(toBack: showingBack)
                        expanded = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(Studio.Fonts.control).foregroundStyle(Studio.accent)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }
                    .buttonStyle(RecordPressStyle())
                    .accessibilityLabel(String(localized: "放大肌群模型"))
                    .accessibilityIdentifier("trend-muscle-expand")
                }
            }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { diagram(height: 234); legend }
            } else {
                HStack(spacing: 16) {
                    diagram(height: 234)
                    legend.frame(minWidth: 100, alignment: .leading)
                }
                .frame(maxWidth: 510).frame(maxWidth: .infinity)
            }
            detail
        }
        .foregroundStyle(Studio.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trend-muscle-heatmap")
        .accessibilityHidden(expanded)
        .sheet(isPresented: $expanded, onDismiss: {
            isolated = false
            turn(toBack: showingBack)
        }) {
            NavigationStack {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 12) {
                            diagram(height: min(600, max(340, geometry.size.height - 215)), inspector: true)
                            inspectorControls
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
            HStack(spacing: 8) {
                Text(selection.title).font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                Text(value(activity.regions[selection])).font(Studio.Fonts.caption)
                    .monospacedDigit().foregroundStyle(Studio.muted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("trend-muscle-detail")
        } else if !needsFlatMap {
            Label("拖动旋转，双指缩放", systemImage: "arrow.left.and.right")
                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                .accessibilityHidden(true)
        }
    }

    private var inspectorControls: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .legs], id: \.self) { muscle in
                    Menu(muscle.title) {
                        ForEach(MuscleMapRegion.allCases.filter { $0.muscle == muscle }, id: \.self) { region in
                            Button {
                                selection = region
                                turn(toBack: region.facesBack)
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
                Text(value(activity.regions[selection])).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                Spacer(minLength: 0)
                Button(isolated ? String(localized: "显示全身") : String(localized: "单看这块肌肉")) { isolated.toggle() }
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
        selection = region
        if !needsFlatMap { turn(toBack: region.facesBack) }
    }

    private func value(_ amount: Double?) -> String {
        guard let amount else { return String(localized: "未训练") }
        return amount > 0 ? metric.formatted(amount) : String(localized: "已训练")
    }

    private func tint(_ amount: Double?) -> Color {
        guard let amount else { return Studio.muted.opacity(0.28) }
        return Color(uiColor: Studio.uiColor(MuscleHeatPalette.color(for: amount, maximum: activity.maximum)))
    }

    @ViewBuilder private func diagram(height: CGFloat, inspector: Bool = false) -> some View {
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
            MuscleAnatomyView(activity: activity, selected: selection, isolated: inspector && isolated, target: camera,
                              reduceMotion: reduceMotion, pick: select, didTurn: { showingBack = $0 },
                              unavailable: { needsFlatMap = true })
                .frame(maxWidth: .infinity).frame(height: height)
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 0) { muscleButtons }
    }

    private var muscleButtons: some View {
        ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .legs], id: \.self) { muscle in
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
