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
        case .anteriorDeltoid: String(localized: "三角肌前束")
        case .middleDeltoid: String(localized: "三角肌中束")
        case .posteriorDeltoid: String(localized: "三角肌后束")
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
        case .crunch:
            [.rectusAbdominis]
        case .russianTwist:
            [.externalOblique, .rectusAbdominis]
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

enum MuscleTrainingStatus {
    case sufficient, moderate, light, insufficient

    init(amount: Double?, maximum: Double) {
        guard let amount, amount.isFinite else {
            self = .insufficient
            return
        }
        guard amount > 0, maximum > 0 else {
            self = .light
            return
        }
        let ratio = amount / maximum
        if ratio >= 0.65 { self = .sufficient }
        else if ratio >= 0.28 { self = .moderate }
        else { self = .light }
    }

    var label: String {
        switch self {
        case .sufficient: String(localized: "训练充分")
        case .moderate: String(localized: "训练适中")
        case .light: String(localized: "训练偏少")
        case .insufficient: String(localized: "训练不足")
        }
    }

    var accentColor: Color {
        switch self {
        case .sufficient: Color(uiColor: Studio.uiColor(0xDE2C4A))
        case .moderate: Color(uiColor: Studio.uiColor(0xE8855E))
        case .light: Color(uiColor: Studio.uiColor(0x4E7EE0))
        case .insufficient: Studio.muted
        }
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
    @State private var projectedAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]
    @State private var inspectorAnchors: [MuscleMapRegion: ProjectedMuscleAnchor] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            diagram(height: typeSize.isAccessibilitySize ? 250 : 280)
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
        .accessibilityLabel(String(localized: "肌群热力图"))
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
                            diagram(height: min(560, max(340, geometry.size.height - 215)), inspector: true)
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
        HStack(spacing: 8) {
            if let selection {
                let status = MuscleTrainingStatus(amount: activity.regions[selection], maximum: activity.maximum)
                HStack(spacing: 6) {
                    Circle().fill(status.accentColor).frame(width: 7, height: 7)
                    Text(selection.title).font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                    Text(status.label).font(Studio.Fonts.caption).foregroundStyle(status.accentColor)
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
            Spacer(minLength: 4)
            heatScaleLegend
        }
    }

    private var heatScaleLegend: some View {
        HStack(spacing: 4) {
            Text(String(localized: "不足")).font(Studio.Fonts.axis).foregroundStyle(Studio.muted)
            LinearGradient(
                colors: [
                    Color(uiColor: Studio.uiColor(0x7D8A91)),
                    Color(uiColor: Studio.uiColor(0x3065DB)),
                    Color(uiColor: Studio.uiColor(0x9D8BE0)),
                    Color(uiColor: Studio.uiColor(0xF59A79)),
                    Color(uiColor: Studio.uiColor(0xDE2C4A))
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 44, height: 5)
            .clipShape(Capsule())
            Text(String(localized: "充分")).font(Studio.Fonts.axis).foregroundStyle(Studio.muted)
        }
        .accessibilityHidden(true)
    }

    private var inspectorControls: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach([ExerciseMuscle.chest, .back, .shoulders, .arms, .abs, .legs], id: \.self) { muscle in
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
            let anchors = inspector ? inspectorAnchors : projectedAnchors
            ZStack {
                // Subtle medical studio stage backdrop so the 3D silhouette pops cleanly.
                RoundedRectangle(cornerRadius: Studio.mediaRadius)
                    .fill(
                        RadialGradient(
                            colors: colorScheme == .dark
                                ? [Studio.surface, Studio.background.opacity(0.92)]
                                : [Studio.surface.opacity(0.85), Studio.background],
                            center: .center,
                            startRadius: 12,
                            endRadius: height * 0.72
                        )
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Studio.mediaRadius)
                            .strokeBorder(Studio.line, lineWidth: Studio.hairline)
                    }

                MuscleAnatomyView(
                    activity: activity,
                    selected: selection,
                    isolated: inspector && isolated,
                    target: camera,
                    reduceMotion: reduceMotion,
                    pick: select,
                    didTurn: { showingBack = $0 },
                    onAnchorsChange: { updated in
                        if inspector { inspectorAnchors = updated }
                        else { projectedAnchors = updated }
                    },
                    unavailable: { needsFlatMap = true }
                )

                if !typeSize.isAccessibilitySize {
                    MuscleCalloutOverlay(
                        anchors: anchors,
                        activity: activity,
                        selection: selection,
                        showingBack: showingBack,
                        isolated: inspector && isolated,
                        maxCallouts: inspector ? 6 : 4,
                        onSelect: select
                    )
                }
            }
            .frame(maxWidth: .infinity).frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: Studio.mediaRadius))
            .overlay(alignment: .topLeading) {
                if !inspector {
                    Button { turn(toBack: !showingBack) } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold))
                            Text(showingBack ? String(localized: "背面") : String(localized: "正面"))
                                .font(Studio.Fonts.axis.weight(.medium))
                        }
                        .foregroundStyle(Studio.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Studio.background.opacity(0.75), in: Capsule())
                        .overlay(Capsule().strokeBorder(Studio.line, lineWidth: Studio.hairline))
                        .padding(8)
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .accessibilityLabel(showingBack ? String(localized: "转到正面") : String(localized: "转到背面"))
                }
            }
            .overlay(alignment: .topTrailing) {
                if !inspector {
                    Button {
                        turn(toBack: showingBack)
                        expanded = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Studio.muted)
                            .frame(width: 30, height: 30)
                            .background(Studio.background.opacity(0.75), in: Circle())
                            .overlay(Circle().strokeBorder(Studio.line, lineWidth: Studio.hairline))
                            .padding(8)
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

// MARK: - 3D 肌肉引线标注层

private struct MuscleCalloutLayoutItem: Identifiable {
    var id: MuscleMapRegion { region }
    let region: MuscleMapRegion
    let anchor: CGPoint
    let isLeft: Bool
    let labelY: CGFloat
    let status: MuscleTrainingStatus
    let isSelected: Bool
}

private struct MuscleCalloutOverlay: View {
    let anchors: [MuscleMapRegion: ProjectedMuscleAnchor]
    let activity: RecordMuscleActivity
    let selection: MuscleMapRegion?
    let showingBack: Bool
    let isolated: Bool
    let maxCallouts: Int
    let onSelect: (MuscleMapRegion?) -> Void

    private static let frontCandidates: [MuscleMapRegion] = [
        .anteriorDeltoid, .sternocostalPec, .longBiceps, .brachioradialis, .rectusAbdominis, .externalOblique, .rectusFemoris, .vastusLateralis
    ]
    private static let backCandidates: [MuscleMapRegion] = [
        .middleTrapezius, .posteriorDeltoid, .latissimus, .lateralTriceps, .gluteusMaximus, .longBicepsFemoris
    ]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let items = layoutCallouts(in: size)
            let labelWidth = min(98, max(74, size.width * 0.27))
            let edgeInset: CGFloat = 10

            ZStack(alignment: .topLeading) {
                Canvas { context, canvasSize in
                    for item in items {
                        let targetX: CGFloat = item.isLeft
                            ? (edgeInset + labelWidth + 4)
                            : (canvasSize.width - edgeInset - labelWidth - 4)
                        let direction: CGFloat = item.isLeft ? -1 : 1
                        let elbowX: CGFloat = item.isLeft
                            ? min(item.anchor.x - 10, max(targetX + 10, item.anchor.x + direction * 18))
                            : max(item.anchor.x + 10, min(targetX - 10, item.anchor.x + direction * 18))

                        var path = Path()
                        path.move(to: item.anchor)
                        path.addLine(to: CGPoint(x: elbowX, y: item.labelY))
                        path.addLine(to: CGPoint(x: targetX, y: item.labelY))

                        let lineColor = item.isSelected
                            ? item.status.accentColor
                            : item.status.accentColor.opacity(item.status == .insufficient ? 0.55 : 0.78)
                        context.stroke(
                            path,
                            with: .color(lineColor),
                            style: StrokeStyle(lineWidth: item.isSelected ? 1.4 : 0.9, lineCap: .round, lineJoin: .round)
                        )

                        // Outer halo ring on muscle surface
                        let haloRect = CGRect(x: item.anchor.x - 4.5, y: item.anchor.y - 4.5, width: 9, height: 9)
                        context.fill(Path(ellipseIn: haloRect), with: .color(item.status.accentColor.opacity(0.24)))

                        // Crisp anchor dot
                        let dotRect = CGRect(x: item.anchor.x - 2.2, y: item.anchor.y - 2.2, width: 4.4, height: 4.4)
                        context.fill(Path(ellipseIn: dotRect), with: .color(item.status.accentColor))

                        // Terminal tick at label edge
                        let tickRect = CGRect(x: targetX - 1.5, y: item.labelY - 1.5, width: 3, height: 3)
                        context.fill(Path(ellipseIn: tickRect), with: .color(lineColor))
                    }
                }
                .allowsHitTesting(false)

                ForEach(items) { item in
                    Button { onSelect(item.region) } label: {
                        VStack(alignment: item.isLeft ? .leading : .trailing, spacing: 1) {
                            Text(item.region.calloutTitle)
                                .font(.system(size: 11, weight: item.isSelected ? .bold : .semibold))
                                .foregroundStyle(Studio.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            HStack(spacing: 3) {
                                if !item.isLeft {
                                    Text(item.status.label)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(item.status.accentColor)
                                        .lineLimit(1)
                                }
                                Circle()
                                    .fill(item.status.accentColor)
                                    .frame(width: 5, height: 5)
                                if item.isLeft {
                                    Text(item.status.label)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(item.status.accentColor)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .frame(width: labelWidth, alignment: item.isLeft ? .leading : .trailing)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .position(
                        x: item.isLeft ? (edgeInset + labelWidth / 2) : (size.width - edgeInset - labelWidth / 2),
                        y: item.labelY
                    )
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func layoutCallouts(in size: CGSize) -> [MuscleCalloutLayoutItem] {
        guard size.width >= 220, size.height >= 160, !anchors.isEmpty else { return [] }

        var chosen: [MuscleMapRegion] = []
        if isolated, let selection, anchors[selection] != nil {
            chosen = [selection]
        } else {
            if let selection, anchors[selection] != nil {
                chosen.append(selection)
            }
            let pool = (showingBack ? Self.backCandidates : Self.frontCandidates).filter {
                anchors[$0] != nil && !chosen.contains($0)
            }
            // Pick a balanced mix of the most trained and under-trained visible regions.
            let trained = pool
                .filter { (activity.regions[$0] ?? 0) > 0 }
                .sorted { (activity.regions[$0] ?? 0) > (activity.regions[$1] ?? 0) }
            let undertrained = pool.filter { (activity.regions[$0] ?? 0) == 0 }

            let half = max(1, maxCallouts / 2)
            for region in trained.prefix(half) where chosen.count < maxCallouts {
                if !chosen.contains(where: { $0.calloutTitle == region.calloutTitle }) {
                    chosen.append(region)
                }
            }
            for region in undertrained where chosen.count < maxCallouts {
                if !chosen.contains(where: { $0.calloutTitle == region.calloutTitle }) {
                    chosen.append(region)
                }
            }
            for region in trained.dropFirst(half) where chosen.count < maxCallouts {
                if !chosen.contains(where: { $0.calloutTitle == region.calloutTitle }) {
                    chosen.append(region)
                }
            }
        }

        // Balance left/right columns so callouts sit cleanly on both flanks of the 3D body.
        var leftRaw: [(MuscleMapRegion, ProjectedMuscleAnchor)] = []
        var rightRaw: [(MuscleMapRegion, ProjectedMuscleAnchor)] = []
        let sortedByX = chosen.compactMap { r in anchors[r].map { (r, $0) } }
            .sorted { $0.1.point.x < $1.1.point.x }

        if sortedByX.count == 1, let only = sortedByX.first {
            if only.1.side < 0 { leftRaw.append(only) } else { rightRaw.append(only) }
        } else {
            let maxPerSide = (sortedByX.count + 1) / 2
            for entry in sortedByX {
                if entry.1.side < 0 && leftRaw.count < maxPerSide {
                    leftRaw.append(entry)
                } else if entry.1.side >= 0 && rightRaw.count < maxPerSide {
                    rightRaw.append(entry)
                } else if leftRaw.count <= rightRaw.count {
                    leftRaw.append(entry)
                } else {
                    rightRaw.append(entry)
                }
            }
        }

        let topBound: CGFloat = 46
        let bottomBound: CGFloat = max(topBound + 20, size.height - 22)
        let minSpacing: CGFloat = 40

        func resolveColumn(_ entries: [(MuscleMapRegion, ProjectedMuscleAnchor)], isLeft: Bool) -> [MuscleCalloutLayoutItem] {
            let sorted = entries.sorted { $0.1.point.y < $1.1.point.y }
            var ys = sorted.map { min(bottomBound, max(topBound, $0.1.point.y)) }
            if ys.count > 1 {
                for i in 1..<ys.count {
                    if ys[i] - ys[i - 1] < minSpacing {
                        ys[i] = ys[i - 1] + minSpacing
                    }
                }
                if let last = ys.last, last > bottomBound {
                    let overflow = last - bottomBound
                    ys = ys.map { $0 - overflow }
                    for i in stride(from: ys.count - 2, through: 0, by: -1) {
                        if ys[i + 1] - ys[i] < minSpacing {
                            ys[i] = ys[i + 1] - minSpacing
                        }
                    }
                    if let first = ys.first, first < topBound {
                        let shift = topBound - first
                        ys = ys.map { min(bottomBound, $0 + shift) }
                    }
                }
            }
            return zip(sorted, ys).map { pair, y in
                let (region, anchor) = pair
                return MuscleCalloutLayoutItem(
                    region: region,
                    anchor: anchor.point,
                    isLeft: isLeft,
                    labelY: y,
                    status: MuscleTrainingStatus(amount: activity.regions[region], maximum: activity.maximum),
                    isSelected: selection == region
                )
            }
        }

        return resolveColumn(leftRaw, isLeft: true) + resolveColumn(rightRaw, isLeft: false)
    }
}
