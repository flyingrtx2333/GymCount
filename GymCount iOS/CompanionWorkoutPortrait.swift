import MetalKit
import SwiftUI

#if GYMCOUNT_SYNC
struct CompanionPortrait: View {
    let exercise: ExerciseType
    let training: Bool
    let resting: Bool
    let motion: PhoneLiveMotion?
    let repetition: UUID?
    @Binding var request: Int
    let animating: Bool
    let strings: Bundle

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

    var body: some View {
        Button {
            angle = .zero
            expanded = true
        } label: {
            model(playing: animating && !expanded, angle: .zero)
                .frame(width: 120, height: 120)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("预览栗栗", bundle: strings))
        .accessibilityIdentifier("companion-3d-open")
        .task {
            if renderer == nil { renderer = await CompanionAssets.prepared.value }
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
                        .onTapGesture { request += 1 }
                        .accessibilityElement()
                        .accessibilityLabel(Text("栗栗", bundle: strings))
                        .accessibilityValue(Text(verbatim: "\(Int((offset.width * 180 / .pi).rounded()))°"))
                        .accessibilityIdentifier("companion-3d-model")
                        .accessibilityAdjustableAction { direction in
                            angle.width += direction == .increment ? .pi/6 : -.pi/6
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .navigationTitle(Text("栗栗", bundle: strings))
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

    @ViewBuilder private func model(playing: Bool, angle: CGSize) -> some View {
        if let renderer {
            let input = WorkoutFrame(move: move, exercise: exercise, motion: motion, repetition: repetition,
                                     request: request, playing: playing, orbit: Float(angle.width),
                                     tilt: Float(max(-0.21,min(0.32,angle.height))))
            CompanionViewport(renderer: renderer, playing: playing, content: .workout(playback, input))
        } else {
            // Also covers devices without an available Metal device.
            Image("TrainingCompanion-idle").resizable().scaledToFit()
        }
    }
}
#endif

private enum CompanionAssets {
    static let prepared = Task.detached(priority: .userInitiated) { () -> CompanionRenderer? in
        guard let device = MTLCreateSystemDefaultDevice(),
              let face = NSDataAsset(name: "CompanionStudio-expressions")?.data else { return nil }
        do { return try CompanionRenderer(device: device, faceData: face) }
        catch {
            NSLog("Companion 3D initialization failed: %@", error.localizedDescription)
            return nil
        }
    }
}

/// The training, records and settings pages have short animations independent of the
/// workout clock and Watch motion.
struct CompanionGreetingModel: View {
    let resting: Bool
    let request: Int
    let active: Bool
    var activity: CompanionPose.Portrait = .standard
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = true
    @State private var renderer: CompanionRenderer?

    private var canPlay: Bool { active && visible && scenePhase == .active && !reduceMotion }

    var body: some View {
        Group {
            if #available(iOS 18, *) {
                portrait.onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
            } else {
                portrait
            }
        }
        .task {
            if renderer == nil { renderer = await CompanionAssets.prepared.value }
        }
    }

    @ViewBuilder private var portrait: some View {
        if let renderer {
            CompanionViewport(renderer: renderer, playing: canPlay,
                              content: .greeting(resting: resting, request: request, portrait: activity))
        } else {
            let poster = switch activity {
            case .goal: "TrainingCompanion-goal"
            case .writing: "TrainingCompanion-writing"
            case .standard: resting ? "TrainingCompanion-rest" : "TrainingCompanion-idle"
            }
            Image(poster).resizable().scaledToFit()
        }
    }
}

#if GYMCOUNT_SYNC
private struct WorkoutFrame {
    let move: CompanionPose.Move
    let exercise: ExerciseType
    let motion: PhoneLiveMotion?
    let repetition: UUID?
    let request: Int
    let playing: Bool
    let orbit: Float
    let tilt: Float
}

// The card and enlarged view share one clock. Neither the animation nor the
// camera gesture writes to the live workout, even when there is no sensor.
@MainActor private final class CompanionPlayback {
    private var move: CompanionPose.Move?
    private var started = Date()
    private var tapped: Date?
    private var counted: Date?
    private var lastRep: UUID?
    private var lastRequest = 0
    private var previous: (date: Date, progress: Float)?
    private var angle: Float = 0
    private var velocity: Float = 0

    func accept(_ input: WorkoutFrame) {
        let now = Date.now
        if move != input.move {
            move = input.move
            started = now
            previous = nil
            tapped = nil
            counted = nil
        } else {
            let cooldown: TimeInterval = input.move == .idle || input.move == .rest ? 2.18 : 1.88
            if input.request != lastRequest && (tapped.map { now.timeIntervalSince($0) > cooldown } ?? true) {
                tapped = now
            }
            if input.repetition != lastRep { counted = input.repetition == nil ? nil : now }
        }
        lastRep = input.repetition
        lastRequest = input.request
    }

    func sample(_ input: WorkoutFrame) -> CompanionPose {
        let date = Date.now
        let t = input.playing ? Float(date.timeIntervalSince(started)) : 0
        let tap = input.playing ? tapped.map { Float(date.timeIntervalSince($0)) } ?? 12 : 12
        let rep = input.playing ? counted.map { Float(date.timeIntervalSince($0)) } ?? 12 : 12
        var p: Float = 0
        if input.playing && input.move != .rest && input.move != .idle {
            if input.exercise.usesManualCounting {
                let period: Float = input.exercise == .crunch ? 2.8 : 3.6
                p = 0.5 - 0.5*cos(2 * .pi * t / period)
            } else if let motion = input.motion {
                p = Float(motion.companionProgress(for: input.exercise, at: date))
            } else if rep >= 0 && rep < 1.75 {
                // The developer preview can simulate one rep without a Watch.
                p = 0.5 - 0.5*cos(2 * .pi * rep / 1.75)
            }
        }
        let dt = Float(previous.map { date.timeIntervalSince($0.date) } ?? 1)
        if let previous, dt > 0 && dt < 0.12 {
            let rate = max(-1, min(1, (p - previous.progress) / max(dt,0.005)))
            let drive = rate * (input.move == .squat || input.move == .split ? 0.34 : 0.11)
            for _ in 0..<5 {
                velocity += ((drive-angle)*140-velocity*14) * dt/5
                angle += velocity * dt/5
            }
        } else {
            angle = 0
            velocity = 0
        }
        previous = input.playing ? (date,p) : nil
        return CompanionPose(input.move, progress:p, time:t, tap:tap, rep:rep, sway:angle,
                             orbit:input.orbit, tilt:input.tilt)
    }
}
#endif

private struct CompanionViewport: UIViewRepresentable {
    enum Content {
        case greeting(resting: Bool, request: Int, portrait: CompanionPose.Portrait)
        #if GYMCOUNT_SYNC
        case workout(CompanionPlayback, WorkoutFrame)
        #endif
    }

    let renderer: CompanionRenderer
    let playing: Bool
    let content: Content

    func makeUIView(context: Context) -> Surface {
        let view = Surface(frame: .zero, device: renderer.device)
        view.isPaused = true
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0,0,0,0)
        view.sampleCount = renderer.samples
        view.colorPixelFormat = CompanionRenderer.format
        view.depthStencilPixelFormat = .depth32Float
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        switch content {
        case .greeting(_, let request, _):
            view.greeting.update(playing: playing, request: request)
        #if GYMCOUNT_SYNC
        case .workout(let playback, let frame):
            playback.accept(frame)
        #endif
        }
        view.input = self
        view.refresh()
    }

    static func dismantleUIView(_ view: Surface, coordinator: ()) {
        view.isPaused = true
        view.input = nil
    }

    final class Surface: MTKView {
        var input: CompanionViewport?
        var greeting = CompanionGreetingClock()
        private let slots = DispatchSemaphore(value: 2)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { greeting = CompanionGreetingClock() }
            refresh()
        }

        func refresh() {
            isPaused = window == nil || input?.playing != true || greeting.finished
            enableSetNeedsDisplay = isPaused
            if isPaused && window != nil { setNeedsDisplay() }
        }

        override func draw(_ rect: CGRect) {
            guard let input, window != nil, !bounds.isEmpty,
                  slots.wait(timeout: .now()) == .success else { return }
            guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
                  let buffer = input.renderer.queue.makeCommandBuffer() else {
                slots.signal()
                return
            }
            buffer.addCompletedHandler { [slots] _ in slots.signal() }
            let pose: CompanionPose
            switch input.content {
            case .greeting(let resting, _, let activity):
                pose = greeting.sample(resting: resting, at: input.playing ? CACurrentMediaTime() : nil, portrait: activity)
            #if GYMCOUNT_SYNC
            case .workout(let playback, let frame):
                pose = playback.sample(frame)
            #endif
            }
            input.renderer.encode(pose, into: buffer, pass: pass)
            buffer.present(drawable)
            buffer.commit()
            if greeting.finished { isPaused = true }
        }
    }
}
