/// Derived from distinct saved training days. Never stored, spent, or decayed.
enum CompanionBond: Int, CaseIterable, Comparable {
    case meeting = 0, familiar = 3, inSync = 7, close = 15, trusted = 30, longtime = 60

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    init(days: Int) {
        self = Self.allCases.last { days >= $0.rawValue } ?? .meeting
    }
}

/// One-shot social gestures. Never applied to a lift, an exercise preview or the sensor clock.
enum CompanionGesture: String, CaseIterable {
    case wave, nod, heart, highFive, fistPump, victory
}
