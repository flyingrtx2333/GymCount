import simd
import Foundation

/// Studio portraits use frame time. Live exercises keep their sensor clock.
struct CompanionGreetingClock {
    private var lastFrame: TimeInterval?
    private var request = 0
    private var current: CompanionPose.Portrait?
    private var queued: CompanionPose.Portrait?
    private var elapsed: Float = 0
    private var editAge: Float = 12
    var gestureFinished: Bool { elapsed >= 5.35 && editAge >= 1.2 }
    var cadence: CompanionCadence {
        if gestureFinished { return .settled }
        return elapsed < 2.5 || editAge < 1.2 ? .moving : .resting
    }

    mutating func update(playing: Bool, request: Int, portrait: CompanionPose.Portrait = .standard) {
        if !playing {
            self = CompanionGreetingClock()
        } else if portrait == .goal {
            if request != self.request && elapsed > 1 && editAge > 1.2 { editAge = 0 }
        } else if portrait.gesture != nil {
            // Keep the moving hand on its current arc. Coalesce taps to one response.
            if current == nil || elapsed == 0 { current = portrait }
            if request != self.request || portrait != (queued ?? current) {
                if elapsed >= 2.4 {
                    elapsed = 0
                    lastFrame = nil
                    current = portrait
                    queued = nil
                } else {
                    queued = portrait == current ? nil : portrait
                }
            }
        }
        self.request = request
    }

    mutating func sample(character: CompanionCharacter, resting: Bool, at frame: TimeInterval?, portrait: CompanionPose.Portrait = .standard) -> CompanionPose {
        // Begin at the first drawable. A slow launch or a missed frame must not
        // skip the wave. Stop just before the next automatic standing wave.
        if let frame, let lastFrame {
            let delta = Float(min(1.0 / 15, max(0, frame - lastFrame)))
            elapsed += delta
            editAge = min(12, editAge + delta)
        }
        lastFrame = frame
        if elapsed >= 2.4, let queued {
            current = queued
            self.queued = nil
            elapsed = 0
        }
        let active = portrait.gesture == nil ? portrait : current ?? portrait
        let t = min(elapsed, resting ? 5.35 : 5.2)
        return CompanionPose(resting ? .rest : .idle, character: character, progress: 0, time: t,
                             tap: active.gesture != nil ? t - 0.18 : 12,
                             portrait: active, faceTime: elapsed, editAge: editAge)
    }
}

// The sensor clock and exercise progress are independent of drawing frequency.
enum CompanionCadence {
    case moving, resting, settled

    func fps(lowPower: Bool, thermal: ProcessInfo.ThermalState) -> Int {
        if thermal == .critical { return 15 }
        let limited = lowPower || thermal == .serious
        switch self {
        case .moving: return limited ? 30 : 60
        case .resting: return limited ? 20 : 30
        case .settled: return limited ? 15 : 20
        }
    }
}
