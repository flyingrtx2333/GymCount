import MetalKit
import SwiftUI

/// Standalone preview. It never subscribes to motion, speaks, or writes a workout.
struct CompanionShowcase: View {
    let character: CompanionCharacter
    let mode: CompanionPose.Preview
    let orbit: Float
    let replay: Int
    let social: CompanionScene?
    let hitMap: CompanionTouchMap
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var renderer: CompanionRenderer?
    @State private var unavailable: CompanionCharacter?
    @State private var visible = true
    @State private var onScreen = true

    private var demoDial: CompanionWatchFace? {
        guard case let .workout(move) = mode else { return nil }
        let bodyweight = move == .crunch || move == .twist
        return CompanionWatchFace(exercise: move.rawValue, weight: bodyweight ? nil : 10, manual: move == .twist)
    }

    var body: some View {
        Group {
            if let renderer, renderer.character == character {
                let active = visible && onScreen && phase == .active
                let stage = CompanionViewport(renderer: renderer,
                                              playing: active && !reduced,
                                              content: .showcase(orbit: orbit, mode: mode), visible: active, watchFace: demoDial,
                                              social: social, hitMap: hitMap)
                    .id(character)
                    .id(mode)
                    .id(replay)
                if #available(iOS 18, *) {
                    stage.onScrollVisibilityChange(threshold: 0.1) { onScreen = $0 }
                } else {
                    stage
                }
            } else if case .workout = mode, unavailable != character {
                // A standing poster would briefly show the wrong exercise during a model switch.
                ProgressView().tint(.white)
            } else {
                Image(character.assetPrefix + (mode == .closeup ? "-portrait" : "-idle")).resizable().scaledToFit()
            }
        }
        .task(id: character) {
            let selected = await CompanionAssets.load(character)
            guard !Task.isCancelled else { return }
            unavailable = selected == nil ? character : nil
            renderer = selected
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}
