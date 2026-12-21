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
    let animating: Bool
    let strings: Bundle
    let side: CGFloat
    let rest: CompanionRest?
    let contact: Date?
    let inviting: Bool
    var beat: CompanionTraining.Beat?
    let respond: () -> Void

    @State private var cardMap = CompanionTouchMap()

    @State private var renderer: CompanionRenderer?
    @State private var playback = CompanionPlayback()
    @State private var expanded = false
    @State private var angle = CGSize.zero
    @GestureState private var drag = CGSize.zero
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var move: CompanionPose.Move {
        let current = exercise.preferredForNewWorkout
        if training && current.canStartWorkout, let clip = CompanionPose.Move(rawValue: current.rawValue) {
            return clip
        }
        return resting ? .rest : .idle
    }

    private func open() {
        angle = .zero
        expanded = true
    }

    var body: some View {
        model(playing: animating && !expanded, angle: .zero, map: cardMap)
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .onTapGesture { point in
                if inviting {
                    if cardMap.hitsRaisedPalm(at: point, side: side) { respond() }
                } else if contact.map({ -$0.timeIntervalSinceNow >= 1.5 }) ?? true {
                    open()
                }
            }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if inviting { respond() } else { open() } }
            .accessibilityLabel(Text(inviting ? character.highFiveTitle(in: strings) : character.previewTitle(in: strings)))
            .accessibilityIdentifier("companion-3d-open")
        .task(id: character) {
            let selected = await CompanionAssets.load(character)
            if !Task.isCancelled { renderer = selected }
        }
        .sheet(isPresented: $expanded) {
            NavigationStack {
                GeometryReader { proxy in
                    let width = min(proxy.size.width, proxy.size.height, 620)
                    let scale = 2 * CGFloat.pi / max(width,1)
                    let offset = CGSize(width: angle.width + scale * drag.width,
                                        height: angle.height - scale * drag.height * 0.32)
                    model(playing: scenePhase == .active && !reduceMotion, angle: offset)
                        .frame(width: width, height: width)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4)
                            .updating($drag) { gesture, state, _ in state = gesture.translation }
                            .onEnded { gesture in
                                angle.width = (angle.width + gesture.translation.width * scale)
                                    .truncatingRemainder(dividingBy: 2 * .pi)
                                angle.height = max(-0.21, min(0.32, angle.height - gesture.translation.height * scale * 0.32))
                            })
                        .onTapGesture { respond() }
                        .accessibilityElement()
                        .accessibilityLabel(Text(character.name(in: strings)))
                        .accessibilityValue(Text(verbatim: "\(Int((offset.width * 180 / .pi).rounded()))°"))
                        .accessibilityIdentifier("companion-3d-model")
                        .accessibilityAdjustableAction { direction in
                            angle.width += direction == .increment ? .pi/6 : -.pi/6
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .navigationTitle(Text(character.name(in: strings)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { angle = .zero } label: { Image(systemName: "arrow.counterclockwise") }
                            .accessibilityLabel(Text("重置预览", bundle: strings))
                            .accessibilityIdentifier("companion-3d-reset")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button { expanded = false } label: { Image(systemName: "xmark") }
                            .accessibilityLabel(Text("关闭", bundle: strings))
                            .accessibilityIdentifier("companion-3d-close")
                    }
                }
            }
            .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder private func model(playing: Bool, angle: CGSize, map: CompanionTouchMap? = nil) -> some View {
        if let renderer, renderer.character == character {
            let input = CompanionWorkoutFrame(move: move, exercise: exercise, motion: motion, repetition: repetition,
                                     request: request, playing: playing, orbit: Float(angle.width),
                                     tilt: Float(max(-0.21,min(0.32,angle.height))), rest: rest, contact: contact, beat: beat,
                                     expanded: map == nil)
            // Dissolve only the model, never the live count.
            ZStack {
                CompanionViewport(renderer: renderer, playing: playing, content: .workout(playback, input),
                                  watchFace: dial, redrawStaticDial: reduceMotion && scenePhase == .active,
                                  hitMap: inviting && playing ? map : nil)
                    .id(move)
                    .transition(.opacity)
            }
            .animation(playing && !reduceMotion ? .easeInOut(duration: training ? 0.16 : 0.26) : nil,
                       value: move)
        } else {
            // Also covers devices without an available Metal device.
            Image(character.assetPrefix + (resting ? "-rest" : "-idle")).resizable().scaledToFit()
        }
    }
}
#endif
