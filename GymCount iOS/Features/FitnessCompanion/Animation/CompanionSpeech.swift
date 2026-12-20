import Foundation
import simd

/// Three bytes per 20 ms of the final recording. The audio player is the
/// only clock, so skipped Metal frames and low power mode never accumulate lag.
struct CompanionSpeech {
    struct Frame {
        let jaw, round, spread: Float
        let attention, accent: Float
    }

    // Return control to the underlying smile gradually. In particular, a rep
    // acknowledgement can still be at its peak when a short number finishes.
    struct Performance {
        private var lastSpoken: TimeInterval?
        mutating func apply(_ frame: Frame?, to pose: inout CompanionPose, at now: TimeInterval?) {
            guard let now else { lastSpoken = nil; return }
            if let frame {
                pose.speak(frame)
                lastSpoken = now
            } else if let lastSpoken {
                let age = Float(now - lastSpoken)
                guard (0..<0.55).contains(age) else { self.lastSpoken = nil; return }
                let release = CompanionPose.pulse(age, 0.07, 0.38, 0.6, 0.7)
                pose.features.w *= release
                pose.dynamics.expression.y *= release
                let linger = CompanionPose.pulse(age, 0, 0.14, 0.26, 0.55)
                pose.smile += (1 - pose.smile) * linger * (pose.character == .xinglan ? 0.3 : 0.43)
            }
        }
    }

    private let samples: Data
    init?(_ samples: Data) {
        guard samples.count >= 9, samples.count.isMultiple(of: 3) else { return nil }
        self.samples = samples
    }

    func frame(at time: TimeInterval, duration: TimeInterval) -> Frame? {
        guard time >= 0, time < duration, duration.isFinite else { return nil }
        let position = time * 50
        guard position < Double(samples.count / 3) else { return nil }
        let index = Int(position)
        let fraction = Float(position - Double(index))
        func point(_ i: Int) -> SIMD3<Float> {
            guard i >= 0, i < samples.count / 3 else { return .zero }
            let j = samples.startIndex + 3*i
            return SIMD3(Float(samples[j]), Float(samples[j+1]), Float(samples[j+2])) / 255
        }
        let a = point(index)
        let lips = a + (point(index+1) - a) * fraction
        // The head follows phrase stresses, not each opening of the jaw.
        let level = (-5...5).reduce(Float.zero) { $0 + point(index + $1 - 2).x } / 11
        let weight = Float(min(1, time / 0.12, (duration - time) / 0.19))
        let edge = Float(min(1, time / 0.025, (duration - time) / 0.052))
        return Frame(jaw: lips.x * edge, round: lips.y * edge, spread: lips.z * edge,
                     attention: weight, accent: weight * min(1, level * 1.55))
    }
}

extension CompanionPose {
    /// Run after expression blending. A smile must not pull the lips apart
    /// during a pause or closed consonant. Leave the workout skeleton alone.
    mutating func speak(_ frame: CompanionSpeech.Frame) {
        let lively = character == .feiyu
        features.w = min(0.94, frame.jaw * (lively ? 1.08 : 0.98))
        dynamics.expression.y = min(1, frame.round * 1.48)
        smile = min(1, smile * (1 - 0.53 * frame.round) + 0.36 * frame.spread)
        features.z = min(1, features.z + (lively ? 0.33 : 0.16) * frame.accent)
        features.y += (lively ? 0.09 : 0.13) * frame.attention
        features.x *= 1 - (lively ? 0.21 : 0.35) * frame.attention
    }
}

extension CompanionPose.Social {
    mutating func accompany(_ frame: CompanionSpeech.Frame, as character: CompanionCharacter) {
        let interest = frame.attention
        let emphasis = frame.accent
        // Keep both hands on their authored paths when touching hair or a sleeve.
        let free = 1 - max(reach, glance)
        if character == .xinglan {
            nod += free * (0.069 * emphasis - 0.032 * interest)
            tilt -= 0.036 * interest * free
        } else {
            nod += free * (0.092 * emphasis - 0.042 * interest)
            tilt += 0.048 * interest * free
            forward += 0.82 * interest * free
            shrug += 0.74 * emphasis * free
        }
    }
}
