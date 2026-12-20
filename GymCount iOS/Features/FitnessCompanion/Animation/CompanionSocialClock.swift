import Foundation

struct CompanionScene: Equatable {
    let character: CompanionCharacter
    let bond: CompanionBond
    let feeling: CompanionFeeling
    var greeting: CompanionGesture = .wave
    var seated = false
    var request = 0
    var touch: CompanionTouch?

    var reaction: CompanionBehavior {
        switch touch {
        case .watch: return .watch
        case .palm: return .gesture(.highFive)
        case .head: return character == .xinglan ? .tilt : .wink
        case .outfit: return seated ? .notice : .sleeve
        case .playful:
            if seated { return character == .xinglan ? .tilt : .wink }
            return character == .xinglan ? .hair : .gesture(.victory)
        case nil: return .gesture(greeting)
        }
    }

    var response: CompanionEmotion {
        if touch == .watch { return .expectant }
        if character == .xinglan {
            if bond >= .close && (touch == .head || touch == .playful) { return .shy }
            return touch == .palm ? .happy : .gentle
        }
        // Feiyu usually leads with a wink. Let a familiar partner catch
        // the brief sideways glance after it, without replacing the wink.
        if bond >= .trusted && touch == .head && !request.isMultiple(of: 2) { return .shy }
        return touch == .playful || touch == .palm ? .excited : .happy
    }

    var choices: [CompanionBehavior] {
        if seated {
            return character == .xinglan ? [.tilt, .watch, .notice] : [.wink, .watch, .notice]
        }
        if feeling.emotion == .focused { return [.watch, .notice, .sleeve] }
        return character == .xinglan
            ? [.hair, .tilt, .watch, .sleeve, .notice, .gesture(.wave)]
            : [.shoulders, .hips, .bounce, .watch, .wink, .notice, .gesture(.wave)]
    }
}

enum CompanionBehavior: Equatable {
    case gesture(CompanionGesture)
    case watch, tilt, wink, hair, sleeve, shoulders, hips, bounce, notice
}

/// One clock per visible portrait. It never sends commands to the workout,
/// motion or speech pipelines.
struct CompanionSocialClock {
    private var last: TimeInterval?
    private var elapsed: Float = 0
    private var age: Float = 0
    private(set) var active: CompanionBehavior?
    private var pending: CompanionBehavior?
    private var previousIdle: CompanionBehavior?
    private var nextIdle: Float = 0
    private var scene: CompanionScene?
    private var response: CompanionEmotion?
    private var responseAge: Float = 0
    private let interval: () -> Float

    init(interval: @escaping () -> Float = { .random(in: 12...30) }) {
        self.interval = interval
    }

    var cadence: CompanionCadence { active != nil ? .moving : .settled }

    mutating func update(_ next: CompanionScene, playing: Bool) {
        guard playing else {
            self = Self(interval: interval)
            return
        }
        if next.character != scene?.character || next.seated != scene?.seated {
            self = Self(interval: interval)
            active = .gesture(next.greeting)
            nextIdle = interval()
        } else if next.request != scene?.request || (next.request == 0 && next.greeting != scene?.greeting) {
            let tapped = next.request != 0
            let action = tapped ? next.reaction : .gesture(next.greeting)
            if tapped {
                if response == next.response && responseAge < 2.2 {
                    responseAge = min(0.25, responseAge)
                } else {
                    response = next.response
                    responseAge = 0
                }
            }
            // A new tap can replace a pending reaction, never a moving limb.
            if active == nil || age < 0.12 {
                active = action
                pending = nil
                age = 0
            } else {
                pending = action
            }
            nextIdle = elapsed + interval()
        }
        scene = next
    }

    mutating func sample(at frame: TimeInterval, now: Date = .now, orbit: Float = 0,
                         speech: CompanionSpeech.Frame? = nil) -> CompanionPose {
        guard let scene else { preconditionFailure("A playing portrait requires a scene") }
        let dt = Float(min(1.0/15, max(0, frame-(last ?? frame))))
        last = frame
        elapsed += dt
        age += dt * (pending == nil ? 1 : 1.45)
        responseAge += dt
        if active != nil && age >= 2.85 {
            active = pending
            pending = nil
            age = 0
        }
        if active == nil && speech == nil && elapsed >= nextIdle {
            let options = scene.choices.filter { $0 != previousIdle }
            let choice = scene.feeling.emotion == .expectant && previousIdle == nil ? .watch : options.randomElement()
            active = choice
            previousIdle = choice
            nextIdle = elapsed + interval()
            age = 0
        }
        var effect = CompanionPose.Social(action: active, age: age, feeling: scene.feeling,
                                          now: now, time: elapsed, response: response, responseAge: responseAge)
        if let speech { effect.accompany(speech, as: scene.character) }
        return Self.pose(scene, effect: effect, time: elapsed, orbit: orbit)
    }

    static func pose(_ scene: CompanionScene, effect: CompanionPose.Social, time: Float,
                     orbit: Float = 0) -> CompanionPose {
        var tap: Float = 12
        var portrait: CompanionPose.Portrait = .standard
        if case let .gesture(gesture) = effect.action {
            tap = effect.age - 0.18
            portrait = .response(gesture)
        }
        return CompanionPose(scene.seated ? .rest : .idle, character: scene.character, progress: 0,
                             time: time, tap: tap, orbit: orbit, portrait: portrait, social: effect)
    }
}
