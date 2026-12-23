import MetalKit
import SwiftUI

struct CompanionViewport: UIViewRepresentable {
    enum Content {
        case greeting(resting: Bool, request: Int, portrait: CompanionPose.Portrait)
        case showcase(orbit: Float, mode: CompanionPose.Preview)
        #if GYMCOUNT_SYNC
        case workout(CompanionPlayback, CompanionWorkoutFrame)
        #endif

        func staticPoseChanged(from prior: Content?) -> Bool {
            switch (self,prior) {
            case let (.greeting(rest,_,portrait), .greeting(wasRest,_,oldPortrait)):
                return rest != wasRest || portrait != oldPortrait
            case let (.showcase(orbit,mode), .showcase(wasOrbit,oldMode)):
                return orbit != wasOrbit || mode != oldMode
            #if GYMCOUNT_SYNC
            case let (.workout(_,frame), .workout(_,old)):
                return frame.move != old.move || frame.orbit != old.orbit || frame.tilt != old.tilt
            #endif
            default: return true
            }
        }
    }

    let renderer: CompanionRenderer
    let playing: Bool
    let content: Content
    let visible: Bool
    var watchFace: CompanionWatchFace?
    var social: CompanionScene?
    var hitMap: CompanionTouchMap?

    // The Metal projection uses one span for both axes. Fit a square inside
    // rectangular parents so the live mesh matches the aspect-fit poster.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Surface, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        let side = min(width, height)
        guard side.isFinite else { return nil }
        return CGSize(width: side, height: side)
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface(frame: .zero, device: renderer.device)
        view.isPaused = true
        view.isOpaque = false
        view.backgroundColor = .clear
        // MTKView supplies only the drawable. CompanionRenderTargets owns MSAA and depth.
        view.colorPixelFormat = CompanionRenderer.format
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        switch content {
        case .showcase:
            if !playing { view.showcaseStart = nil }
        case .greeting(_, let request, let portrait):
            view.greeting.update(playing: playing, request: request, portrait: portrait)
        #if GYMCOUNT_SYNC
        case .workout(let playback, let frame):
            playback.accept(frame)
        #endif
        }
        view.speaker = context.environment.companionSpeaker
        view.refresh(with: self)
    }

    static func dismantleUIView(_ view: Surface, coordinator: ()) {
        view.isPaused = true
        view.input = nil
    }

    final class Surface: MTKView {
        var input: CompanionViewport?
        weak var speaker: CompanionSpeaker?
        var greeting = CompanionGreetingClock()
        var socialClock = CompanionSocialClock()
        var showcaseStart: CFTimeInterval?
        private var dynamics = CompanionDynamics()
        private var performance = CompanionSpeech.Performance()
        #if GYMCOUNT_SYNC
        private var displayedMove: CompanionPose.Move?
        private var palmLight: CompanionPalmLight?
        #endif
        private var targets = CompanionRenderTargets()
        private var watch = CompanionWatchFace.Cache()
        // Match the three drawable slots. Completion callbacks may arrive two
        // refreshes after GPU work ends, even when a drawable is already free.
        // All frames still reuse one set of targets on the serial Metal queue.
        private let slots = DispatchSemaphore(value: 3)

        private var cadence: CompanionCadence = .moving

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let center = NotificationCenter.default
            for event in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
                center.removeObserver(self, name: event, object: nil)
                if window != nil {
                    center.addObserver(self, selector: #selector(powerChanged(_:)), name: event, object: nil)
                }
            }
            if window == nil {
                greeting = CompanionGreetingClock()
                socialClock = CompanionSocialClock()
                dynamics = CompanionDynamics()
            }
            refresh(with: input, attached: true)
        }

        @objc private nonisolated func powerChanged(_ notification: Notification) {
            Task { @MainActor [weak self] in self?.updateRate() }
        }

        private func updateRate() {
            let process = ProcessInfo.processInfo
            let fps = cadence.fps(lowPower: process.isLowPowerModeEnabled, thermal: process.thermalState)
            if preferredFramesPerSecond != fps { preferredFramesPerSecond = fps }
        }

        func refresh(with next: CompanionViewport?, attached: Bool = false) {
            let previous = input
            if previous?.renderer !== next?.renderer || next?.playing != true {
                performance = CompanionSpeech.Performance()
            }
            input = next
            let pause = window == nil || next?.playing != true
            #if GYMCOUNT_SYNC
            if pause || previous?.renderer !== next?.renderer {
                displayedMove = nil
                palmLight?.remove()
                palmLight = nil
            }
            #endif
            if isPaused != pause { isPaused = pause }
            if enableSetNeedsDisplay != pause { enableSetNeedsDisplay = pause }
            guard let next, next.visible, window != nil else {
                // Background and offscreen views need no final static frame.
                targets = CompanionRenderTargets()
                watch = CompanionWatchFace.Cache()
                dynamics = CompanionDynamics()
                return
            }
            if let social = next.social { socialClock.update(social, playing: !pause) }
            if pause {
                // Reduced motion still needs camera and dial changes.
                dynamics = CompanionDynamics()
                if attached || previous?.visible != true || previous?.playing != false || previous?.renderer !== next.renderer ||
                    next.content.staticPoseChanged(from: previous?.content) ||
                    next.watchFace != previous?.watchFace {
                    setNeedsDisplay()
                }
                return
            }
            let previousCadence = cadence
            switch next.content {
            case .showcase: cadence = .moving
            case .greeting: cadence = greeting.cadence
            #if GYMCOUNT_SYNC
            case .workout(_, let frame):
                cadence = frame.cadence
            #endif
            }
            if next.social != nil { cadence = socialClock.cadence }
            if attached || previous?.playing != true || previousCadence != cadence { updateRate() }
        }

        override func draw(_ rect: CGRect) {
            guard let input, input.visible, window != nil, !bounds.isEmpty,
                  slots.wait(timeout: .now()) == .success else { return }
            guard let drawable = currentDrawable,
                  let pass = targets.pass(for: drawable.texture, samples: input.renderer.samples),
                  let buffer = input.renderer.queue.makeCommandBuffer() else {
                slots.signal()
                return
            }
            buffer.addCompletedHandler { [slots] _ in slots.signal() }
            var pose: CompanionPose
            let now = CACurrentMediaTime()
            let workout: Bool
            switch input.content {
            #if GYMCOUNT_SYNC
            case .workout: workout = true
            #endif
            default: workout = false
            }
            let speech = input.playing && (input.social != nil || workout)
                ? speaker?.frame(for: input.renderer.character, workout: workout) : nil
            if let scene = input.social {
                var orbit: Float = 0
                var closeup = false
                if case let .showcase(angle,mode) = input.content {
                    orbit = angle
                    closeup = mode == .closeup
                }
                pose = input.playing
                    ? socialClock.sample(at: now, orbit: orbit, speech: speech)
                    : CompanionPose(scene.seated ? .rest : .idle, character: scene.character, progress: 0, orbit: orbit)
                if closeup { pose.frameCloseup() }
                let target = speech == nil ? socialClock.cadence : .moving
                if cadence != target {
                    cadence = target
                    updateRate()
                }
            } else {
                switch input.content {
                case .showcase(let orbit, let mode):
                    if input.playing && showcaseStart == nil { showcaseStart = now }
                    let t = showcaseStart.map { Float(now - $0) } ?? 0.96
                    pose = mode.sample(character: input.renderer.character, time: t, orbit: orbit)
                case .greeting(let resting, _, let activity):
                    pose = greeting.sample(character: input.renderer.character, resting: resting, at: input.playing ? now : nil, portrait: activity)
                #if GYMCOUNT_SYNC
                case .workout(let playback, let frame):
                    pose = playback.sample(frame, character: input.renderer.character)
                #endif
                }
            }
            if input.playing, case .showcase(let orbit, _) = input.content {
                pose.followViewer(orbit: orbit)
            }
            #if GYMCOUNT_SYNC
            // The visible pose can still be standing up after the Watch
            // changes phase. Dissolve only when the skeleton actually changes.
            if input.playing, case .workout = input.content {
                if let previous = displayedMove, previous != pose.move {
                    dynamics = CompanionDynamics()
                    let fade = CATransition()
                    fade.type = .fade
                    fade.duration = pose.move == .rest ? 0.26 : 0.16
                    fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    layer.add(fade, forKey: "workoutMove")
                }
                displayedMove = pose.move
            }
            #endif
            performance.apply(speech, to: &pose, at: input.playing ? now : nil)
            dynamics.apply(to: &pose, at: input.playing ? now : nil)
            input.hitMap?.project(pose)
            #if GYMCOUNT_SYNC
            if pose.palmFocus > 0 {
                if palmLight == nil { palmLight = CompanionPalmLight(on: layer, character: pose.character) }
                palmLight?.update(pose, bounds: bounds)
            } else if let light = palmLight {
                light.remove()
                palmLight = nil
            }
            #endif
            let dial = input.watchFace.flatMap { watch.display($0, at: .now, queue: input.renderer.queue) }
            input.renderer.encode(pose, into: buffer, pass: pass, dial: dial)
            buffer.present(drawable)
            buffer.commit()
            if input.social == nil, case .greeting = input.content, cadence != greeting.cadence {
                cadence = greeting.cadence
                updateRate()
            }
        }
    }
}
