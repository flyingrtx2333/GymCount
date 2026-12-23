import MetalKit
import SwiftUI

#if GYMCOUNT_SYNC
struct CompanionPortrait: View {
    let character: CompanionCharacter
    let exercise: ExerciseType
    let dial: CompanionWatchFace
    let training: Bool
    let resting: Bool
    let motion: PhoneLiveMotion?
    let repetition: UUID?
    let request: Int
    let visible: Bool
    let strings: Bundle
    let side: CGFloat
    let rest: CompanionRest?
    let contact: Date?
    let inviting: Bool
    var beat: CompanionTraining.Beat?
    let touch: CompanionTouch?
    let respond: (CompanionTouch?) -> Void

    @State private var cardMap = CompanionTouchMap()

    @State private var renderer: CompanionRenderer?
    @State private var playback = CompanionPlayback()
    @State private var angle = 0.0
    private var animating: Bool { visible && !reduceMotion }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var move: CompanionPose.Move {
        let current = exercise.preferredForNewWorkout
        if training && current.canStartWorkout, let clip = CompanionPose.Move(rawValue: current.rawValue) {
            return clip
        }
        return resting ? .rest : .idle
    }

    private func previewRotation(_ angle: Double?) {
        playback.dragOrbit = angle.map { Float($0) }
    }

    var body: some View {
        model
            .frame(width: side, height: side)
            .overlay {
                CompanionRotation(angle: $angle, preview: animating ? previewRotation : nil) { point, size in
                    if inviting {
                        if cardMap.hitsRaisedPalm(at: point, side: size.width) { respond(.palm) }
                    } else if let target = cardMap.touch(at: point, side: size.width) {
                        respond(target)
                    }
                }
            }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { respond(nil) }
            .accessibilityLabel(Text(inviting ? character.highFiveTitle(in: strings) : character.name(in: strings)))
            .accessibilityIdentifier("companion-3d-model")
            .accessibilityValue(Text(verbatim: "\(Int((angle * 180 / .pi).rounded()))°"))
            .accessibilityAdjustableAction { direction in
                angle = (angle + (direction == .increment ? .pi/6 : -.pi/6))
                    .truncatingRemainder(dividingBy: 2 * .pi)
            }
            .accessibilityAction(named: Text("重置预览", bundle: strings)) { angle = 0 }
            .task(id: character) {
                let selected = await CompanionAssets.load(character)
                if !Task.isCancelled { renderer = selected }
            }
    }

    @ViewBuilder private var model: some View {
        let playing = animating
        if let renderer, renderer.character == character {
            let input = CompanionWorkoutFrame(move: move, exercise: exercise, motion: motion, repetition: repetition,
                                     request: request, playing: playing, orbit: Float(angle),
                                     tilt: 0, rest: rest, contact: contact, beat: beat, touch: touch)
            CompanionViewport(renderer: renderer, playing: playing, content: .workout(playback, input),
                              visible: visible, watchFace: dial,
                              hitMap: cardMap)
        } else {
            // Also covers devices without an available Metal device.
            Image(character.assetPrefix + (resting ? "-rest" : "-idle")).resizable().scaledToFit()
        }
    }
}
#endif
