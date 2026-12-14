import SwiftUI
import simd
@preconcurrency import SceneKit

struct MuscleAnatomyView: UIViewRepresentable {
    let activity: RecordMuscleActivity
    let selected: MuscleMapRegion?
    let inspector: Bool
    let isolated: Bool
    let contextVisible: Bool
    let target: MuscleCameraTarget
    let reduceMotion: Bool
    let pick: (MuscleMapRegion?) -> Void
    let didTurn: (MuscleCameraTarget) -> Void
    let onAnchorsChange: ([MuscleMapRegion: ProjectedMuscleAnchor]) -> Void
    let unavailable: () -> Void
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> MuscleSceneView {
        let view = MuscleSceneView(frame: .zero, options: nil)
        view.loadModel(inspector: inspector, onFailure: unavailable)
        return view
    }

    func updateUIView(_ view: MuscleSceneView, context: Context) {
        view.pick = pick
        view.didTurn = didTurn
        view.onAnchorsChange = onAnchorsChange
        view.update(regions: activity.regions, maximum: activity.maximum, selection: selected, isolated: isolated,
                    contextVisible: contextVisible, dark: scheme == .dark)
        view.apply(target, animated: !reduceMotion)
    }
}
