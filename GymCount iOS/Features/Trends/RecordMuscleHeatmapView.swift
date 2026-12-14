import SwiftUI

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
