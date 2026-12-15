import MetalKit
import SwiftUI

/// Standalone preview. It never subscribes to motion, speaks, or writes a workout.
struct CompanionShowcase: View {
    let character: CompanionCharacter
    let mode: CompanionPose.Preview
    let orbit: Float
    let replay: Int
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var renderer: CompanionRenderer?
    @State private var unavailable: CompanionCharacter?
    @State private var visible = true

    var body: some View {
        Group {
            if let renderer, renderer.character == character {
                CompanionViewport(renderer: renderer, playing: visible && phase == .active && !reduced,
                                  content: .showcase(orbit: orbit, mode: mode))
                    .id(mode)
                    .id(replay)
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
