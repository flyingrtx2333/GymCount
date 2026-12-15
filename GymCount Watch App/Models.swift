//
//  Models.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import Foundation
#if os(watchOS) || os(iOS)
import HealthKit
#endif

extension URL {
    static var gymCountPrivacyPolicy: URL {
        URL(string: "https://www.flyingrtx.com/privacy/gymcount")!
            .appending(queryItems: [URLQueryItem(name: "lang", value: Bundle.main.preferredLocalizations.first ?? "en")])
    }
}

enum ExerciseMuscle: String, CaseIterable, Codable {
    case legs, chest, back, shoulders, arms, abs

    var title: String {
        switch self {
        case .legs: String(localized: "腿部")
        case .chest: String(localized: "胸部")
        case .back: String(localized: "背部")
        case .shoulders: String(localized: "肩膀")
        case .arms: String(localized: "手臂")
        case .abs: String(localized: "腹部")
        }
    }
}

enum WorkoutWeight {
    static let range: ClosedRange<Double> = 0...500

    // Keep every entered decimal when an existing record is reopened for editing.
    static func inputText(_ value: Double, locale: Locale = .current) -> String {
        let raw = String(value)
        let number = raw.hasSuffix(".0") ? String(raw.dropLast(2)) : raw
        return number.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

    static func parse(_ text: String, locale: Locale = .current) -> Double? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let scanner = Scanner(string: input)
        scanner.locale = locale
        if let number = scanner.scanDouble(), scanner.isAtEnd, number.isFinite { return number }
        // Also accept decimal input from a pasted value or a different keyboard.
        let normalized = input.replacingOccurrences(of: locale.decimalSeparator ?? ".", with: ".")
            .replacingOccurrences(of: ",", with: ".")
        guard let number = Double(normalized), number.isFinite else { return nil }
        return number
    }
}

enum ExerciseEquipment: String, CaseIterable, Codable {
    case barbell, dumbbell, bodyweight

    var weightStep: Double { self == .dumbbell ? 0.5 : 2.5 }

    var weightEntryTitle: String {
        switch self {
        case .barbell: String(localized: "杠铃重量")
        case .dumbbell: String(localized: "哑铃重量（单只）")
        case .bodyweight: String(localized: "器械重量")
        }
    }

    var title: String {
        switch self {
        case .barbell: String(localized: "杠铃")
        case .dumbbell: String(localized: "哑铃")
        case .bodyweight: String(localized: "徒手")
        }
    }
}

struct ExerciseTagFilter: Equatable, Codable {
    var muscles: Set<ExerciseMuscle> = []
    var equipment: ExerciseEquipment?

    var isEmpty: Bool { muscles.isEmpty && equipment == nil }

    func matches(_ exercise: ExerciseType) -> Bool {
        (muscles.isEmpty || !muscles.isDisjoint(with: exercise.muscles)) &&
            (equipment == nil || equipment == exercise.equipment)
    }

    var titles: [String] {
        ExerciseMuscle.allCases.filter { muscles.contains($0) }.map(\.title) + [equipment?.title].compactMap { $0 }
    }
}

// MARK: - 锻炼类型枚举
enum ExerciseType: String, CaseIterable, Codable, Sendable {
    case benchPress = "bench_press"
    case squat = "squat"
    case deadlift = "deadlift"
    case overheadPress = "overhead_press"
    case barbellRow = "barbell_row"
    case bicepCurl = "bicep_curl"
    case dumbbellShoulderPress = "dumbbell_shoulder_press"
    case frontRaise = "front_raise"
    case bulgarianSplitSquat = "bulgarian_split_squat"
    case lateralRaise = "lateral_raise"
    case hammerCurl = "hammer_curl"
    case crunch = "crunch"
    case russianTwist = "russian_twist"

    // Keep the original barbell key decodable and filterable in history.
    static var trainingOptions: [Self] {
        [.benchPress, .squat, .deadlift, .dumbbellShoulderPress, .lateralRaise, .frontRaise, .bulgarianSplitSquat, .barbellRow, .bicepCurl, .hammerCurl, .crunch, .russianTwist]
    }

    static var liveOptions: [Self] { trainingOptions.filter(\.canStartWorkout) }

    var preferredForNewWorkout: Self { self == .overheadPress ? .dumbbellShoulderPress : self }

    var hasCalibratedCounting: Bool {
        switch self {
        case .benchPress, .squat, .bulgarianSplitSquat, .bicepCurl, .dumbbellShoulderPress, .lateralRaise, .frontRaise, .hammerCurl, .crunch: true
        default: false
        }
    }

    // Manual workouts are selectable without claiming a calibrated Watch detector.
    var usesManualCounting: Bool { self == .russianTwist }
    var canStartWorkout: Bool { hasCalibratedCounting || usesManualCounting }

    var muscles: [ExerciseMuscle] {
        switch self {
        case .benchPress: [.chest, .shoulders, .arms]
        case .squat, .bulgarianSplitSquat: [.legs]
        case .deadlift: [.legs, .back]
        case .overheadPress, .dumbbellShoulderPress: [.shoulders, .arms]
        case .lateralRaise, .frontRaise: [.shoulders]
        case .barbellRow: [.back, .shoulders, .arms]
        case .bicepCurl, .hammerCurl: [.arms]
        case .crunch, .russianTwist: [.abs]
        }
    }

    var equipment: ExerciseEquipment {
        switch self {
        case .benchPress, .squat, .deadlift, .overheadPress, .barbellRow: .barbell
        case .bulgarianSplitSquat, .frontRaise, .bicepCurl, .dumbbellShoulderPress, .lateralRaise, .hammerCurl: .dumbbell
        case .crunch, .russianTwist: .bodyweight
        }
    }
    
    var displayName: String { NSLocalizedString(rawValue, comment: "训练动作") }

    var icon: String { "Exercise-" + rawValue }

    #if os(watchOS) || os(iOS)
    var hkWorkoutType: HKWorkoutActivityType { .traditionalStrengthTraining }
    #endif

    var hkWorkoutTypeName: String {
        NSLocalizedString("traditional_strength_training_" + rawValue, comment: "传统力量训练动作")
    }
}
