#if GYMCOUNT_SYNC
import Foundation
import simd

struct CompanionWorkoutFrame {
    let move: CompanionPose.Move
    let exercise: ExerciseType
    let motion: PhoneLiveMotion?
    let repetition: UUID?
    let request: Int
    let playing: Bool
    let orbit: Float
    let tilt: Float
    var rest: CompanionRest?
    var contact: Date?
    var beat: CompanionTraining.Beat?
    var touch: CompanionTouch?

    // Rest includes full-body movement, palm contact and camera rotation.
    var cadence: CompanionCadence { move == .idle ? .resting : .moving }
}

// Camera and animation state stay local to this workout view.
@MainActor final class CompanionPlayback {
    var dragOrbit: Float?
    private(set) var move: CompanionPose.Move?
    private var started = Date()
    private var tapped: Date?
    private var target: CompanionTouch?
    private var seated: (plan: CompanionRest, sample: CompanionRestMotion, date: Date)?
    private var counted: Date?
    private var lastRep: UUID?
    private var skippedOpening: Date?
    private var lastRequest = 0
    private var previous: (date: Date, progress: Float)?
    private var angle: Float = 0
    private var velocity: Float = 0

    func accept(_ input: CompanionWorkoutFrame, at now: Date = .now) {
        if move != input.move {
            let returning = move == .rest
            if !returning || input.move == .idle || input.exercise != seated?.plan.id.exercise {
                seated = nil
            }
            move = input.move
            started = now
            previous = nil
            tapped = nil
            // A Watch update can end the break and carry the first rep.
            counted = returning && input.move != .idle && input.repetition != nil && input.repetition != lastRep ? now : nil
        } else {
            let cooldown: TimeInterval = input.move == .idle || input.move == .rest ? 2.18 : 1.88
            if input.request != lastRequest && (tapped.map { now.timeIntervalSince($0) > cooldown } ?? true) {
                tapped = now
                target = input.touch
            }
            if input.repetition != lastRep { counted = input.repetition == nil ? nil : now }
        }
        if !input.playing { seated = nil; tapped = nil }
        lastRep = input.repetition
        lastRequest = input.request
    }

    func sample(_ input: CompanionWorkoutFrame, character: CompanionCharacter, at date: Date = .now) -> CompanionPose {
        let orbit = dragOrbit ?? input.orbit
        var pose = body(input, character: character, at: date, orbit: orbit)
        guard input.playing, pose.palmFocus == 0 else { return pose }
        pose.followViewer(orbit: orbit)
        if let target, let tapped {
            pose.acknowledge(target, age: Float(date.timeIntervalSince(tapped)))
        }
        return pose
    }

    private func body(_ input: CompanionWorkoutFrame, character: CompanionCharacter,
                      at date: Date, orbit: Float) -> CompanionPose {
        let t = input.playing ? Float(date.timeIntervalSince(started)) : 0
        let tap = input.playing ? tapped.map { Float(date.timeIntervalSince($0)) } ?? 12 : 12
        let rep = input.playing ? counted.map { Float(date.timeIntervalSince($0)) } ?? 12 : 12
        var p: Float = 0
        if input.playing && input.move != .rest && input.move != .idle {
            if input.exercise.usesManualCounting {
                let period: Float = 3.6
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
        if input.playing, input.move == .rest, let rest = input.rest, rest.character == character {
            var sample = rest.motion(at: date, contact: input.contact, tap: tap)
            if target == .head, sample.closeUp == 0, sample.lift == 0 {
                let beat = CompanionPose.pulse(tap,0.07,0.31,0.43,0.85)
                sample.social.tilt += (character == .xinglan ? 0.14 : -0.08)*beat
                sample.social.nod += (character == .xinglan ? 0.04 : 0.12)*beat
            }
            seated = (rest, sample, date)
            return CompanionPose(.rest, character: character, progress: 0, time: Float(date.timeIntervalSince(rest.start)),
                                 orbit: orbit, tilt: input.tilt, rest: sample)
        }
        // A short break may end before the scheduled stand-up. Reuse the
        // planted-foot rig only while waiting for the first live movement.
        if var source = seated, input.move != .rest {
            let duration: Float = character == .xinglan ? 0.86 : 0.67
            let age = started.timeIntervalSince(source.date)
            if input.playing, source.plan.character == character, age >= 0, age < 0.2,
               source.sample.standing < 0.98, t >= 0, t < duration, counted == nil,
               p < 0.01, input.motion?.frames.last.map({ $0.time >= started.timeIntervalSince1970 }) != true {
                let u = t/duration
                let rise = u*u*(3-2*u)
                source.sample.standing += (1-source.sample.standing)*rise
                source.sample.closeUp *= 1-rise
                source.sample.palmCue = nil
                source.sample.lift *= 1-rise
                source.sample.sip *= 1-rise
                return CompanionPose(.rest, character: character, progress: 0,
                                     time: Float(date.timeIntervalSince(source.plan.start)),
                                     orbit: orbit, tilt: input.tilt, rest: source.sample)
            }
            seated = nil
        }
        if input.playing, input.move == .idle {
            // A paused workout waits quietly instead of restarting the
            // automatic greeting. Explicit taps still get a response.
            let calm = CompanionPose.Social(action:nil, age:t, feeling:.init(emotion:.gentle), time:t)
            return CompanionPose(.idle,character:character,progress:0,time:t,tap:tap,
                                 orbit:orbit,tilt:input.tilt,social:calm)
        }
        let reaction = input.playing ? input.beat.map {
            CompanionTrainingMotion(kind: $0.kind, age: Float(date.timeIntervalSince($0.date)))
        } : nil
        // The first live frame always wins. Never restart the pump on the
        // downstroke, or when a late status packet repeats the start.
        if let reaction, reaction.kind == .start, character == .feiyu, let start = input.beat?.date {
            if p > 0.01 || input.repetition != nil { skippedOpening = start }
            if skippedOpening != start, (0..<1.92).contains(reaction.age) {
                return CompanionPose(.idle, character: character, progress: 0, time: reaction.age, tap: reaction.age,
                                     orbit: orbit, tilt: input.tilt, portrait: .response(.fistPump))
            }
        }
        return CompanionPose(input.move, character: character, progress:p, time:t, tap:tap, rep:rep, sway:angle,
                             orbit:orbit, tilt:input.tilt, training: input.playing, reaction: reaction)
    }
}
#endif
