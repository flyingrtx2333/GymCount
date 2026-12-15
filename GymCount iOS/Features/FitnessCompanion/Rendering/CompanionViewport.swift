import MetalKit
import SwiftUI

struct CompanionViewport: UIViewRepresentable {
    enum Content {
        case greeting(resting: Bool, request: Int, portrait: CompanionPose.Portrait)
        case showcase(orbit: Float, mode: CompanionPose.Preview)
        #if GYMCOUNT_SYNC
        case workout(CompanionPlayback, CompanionWorkoutFrame)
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
        case .showcase:
            if !playing { view.showcaseStart = nil }
        case .greeting(_, let request, let portrait):
            view.greeting.update(playing: playing, request: request, portrait: portrait)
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
        var showcaseStart: CFTimeInterval?
        private var dynamics = CompanionDynamics()
        private let slots = DispatchSemaphore(value: 2)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                greeting = CompanionGreetingClock()
                dynamics = CompanionDynamics()
            }
            refresh()
        }

        func refresh() {
            isPaused = window == nil || input?.playing != true
            if isPaused { dynamics = CompanionDynamics() }
            preferredFramesPerSecond = greeting.gestureFinished ? 30 : 60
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
            var pose: CompanionPose
            let now = CACurrentMediaTime()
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
            dynamics.apply(to: &pose, at: input.playing ? now : nil)
            input.renderer.encode(pose, into: buffer, pass: pass)
            buffer.present(drawable)
            buffer.commit()
            if greeting.gestureFinished && preferredFramesPerSecond != 30 { preferredFramesPerSecond = 30 }
        }
    }
}
