import Foundation

enum CompanionBeat: String, CaseIterable {
    case start, steady, slower, two, more, best
}

enum CompanionEmotion: CaseIterable {
    case calm, happy, expectant, focused, excited, gentle, shy
}

/// A recent saved achievement carries across screens. It expires by event time,
/// so reopening the studio or importing old Watch history cannot restart it.
struct CompanionFeeling: Equatable {
    let emotion: CompanionEmotion
    var since: Date?

    func strength(at now: Date) -> Float {
        guard let since else { return 1 }
        let age = now.timeIntervalSince(since)
        guard age >= 0 else { return 0 }
        return Float(max(0, min(1, (300-age)/240)))
    }
}

enum CompanionTouch: String, CaseIterable {
    case head, palm, watch, outfit, playful
}
