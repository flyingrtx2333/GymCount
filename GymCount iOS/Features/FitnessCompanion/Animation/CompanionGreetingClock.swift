import simd
import Foundation

/// Studio portraits use frame time. Live exercises keep their sensor clock.
struct CompanionGreetingClock {
    private var lastFrame: TimeInterval?
    private var request = 0
    private var elapsed: Float = 0
    private var editAge: Float = 12
    var gestureFinished: Bool { elapsed >= 5.35 && editAge >= 1.2 }
    var cadence: CompanionCadence {
        if gestureFinished { return .settled }
        return elapsed < 2.5 || editAge < 1.2 ? .moving : .resting
    }

    mutating func update(playing: Bool, request: Int, portrait: CompanionPose.Portrait = .standard) {
        // A tap during the wave still changes the reply without snapping the arm down.
        if !playing {
            self = CompanionGreetingClock()
        } else if request != self.request {
            if portrait == .goal {
                // Repeated edits share a tap. Never rewind a raised head or a moving wrist.
                if elapsed > 1 && editAge > 1.2 { editAge = 0 }
            } else if elapsed >= 2.4 {
                elapsed = 0
                lastFrame = nil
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
        let t = min(elapsed, resting ? 5.35 : 5.2)
        return CompanionPose(resting ? .rest : .idle, character: character, progress: 0, time: t,
                             tap: (portrait == .standard || portrait == .celebration) ? t - 0.18 : 12,
                             portrait: portrait, faceTime: elapsed, editAge: editAge)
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
