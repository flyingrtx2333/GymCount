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

enum ExerciseMuscle: String, CaseIterable, Codable {
    case legs, chest, back, shoulders, arms

    var title: String {
        switch self {
        case .legs: String(localized: "腿部")
        case .chest: String(localized: "胸部")
        case .back: String(localized: "背部")
        case .shoulders: String(localized: "肩膀")
        case .arms: String(localized: "手臂")
        }
    }
}

enum ExerciseEquipment: String, CaseIterable, Codable {
    case barbell, dumbbell, bodyweight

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
    case lateralRaise = "lateral_raise"
    case hammerCurl = "hammer_curl"

    // Keep the original barbell key decodable and filterable in history.
    static var trainingOptions: [Self] {
        [.benchPress, .squat, .deadlift, .dumbbellShoulderPress, .lateralRaise, .barbellRow, .bicepCurl, .hammerCurl]
    }

    var preferredForNewWorkout: Self { self == .overheadPress ? .dumbbellShoulderPress : self }

    var hasCalibratedCounting: Bool {
        switch self {
        case .benchPress, .squat, .bicepCurl, .dumbbellShoulderPress, .lateralRaise, .hammerCurl: true
        default: false
        }
    }

    var muscles: [ExerciseMuscle] {
        switch self {
        case .benchPress: [.chest, .shoulders, .arms]
        case .squat: [.legs]
        case .deadlift: [.legs, .back]
        case .overheadPress, .dumbbellShoulderPress: [.shoulders, .arms]
        case .lateralRaise: [.shoulders]
        case .barbellRow: [.back, .arms]
        case .bicepCurl, .hammerCurl: [.arms]
        }
    }

    var equipment: ExerciseEquipment {
        switch self {
        case .benchPress, .squat, .deadlift, .overheadPress, .barbellRow: .barbell
        case .bicepCurl, .dumbbellShoulderPress, .lateralRaise, .hammerCurl: .dumbbell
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

// MARK: - 单次锻炼记录
struct RepRecord: Codable, Identifiable {
    let id: UUID
    let timestamp: Date
    var startedAt: Date? = nil
    let weight: Double // 重量（公斤）
    
    init(id: UUID = UUID(), timestamp: Date = Date(), weight: Double = 0.0) {
        self.id = id
        self.timestamp = timestamp
        self.weight = weight
    }
}

// MARK: - 锻炼会话
struct WorkoutSession: Codable, Identifiable {
    let id: UUID
    var exerciseType: ExerciseType
    let startTime: Date
    var endTime: Date?
    var repRecords: [RepRecord] = []
    var weight: Double = 0.0 // 当前重量设置
    var activeDuration: TimeInterval?
    var durationBeforeResume: TimeInterval?
    var resumedAt: Date?
    var wholeDraft: WholeWorkoutDraft?
    
    init(exerciseType: ExerciseType, startTime: Date, weight: Double = 0.0) {
        self.id = UUID()
        self.exerciseType = exerciseType
        self.startTime = startTime
        self.weight = weight
    }
    
    var isActive: Bool {
        return endTime == nil
    }
    
    var totalReps: Int {
        return repRecords.count
    }
    
    var duration: TimeInterval? {
        guard let endTime = endTime else { return nil }
        return (durationBeforeResume ?? 0) + max(0, endTime.timeIntervalSince(resumedAt ?? startTime))
    }

    mutating func pauseForRecovery(at checkpoint: Date) {
        if endTime == nil { endTime = checkpoint }
    }

    mutating func resume(at date: Date = Date()) {
        durationBeforeResume = duration ?? 0
        resumedAt = date
        endTime = nil
        activeDuration = nil
    }
    
    mutating func addRep(weight: Double? = nil) {
        let repWeight = weight ?? self.weight
        repRecords.append(RepRecord(weight: repWeight))
    }
    
    mutating func removeRep() {
        if !repRecords.isEmpty {
            repRecords.removeLast()
        }
    }
    
    mutating func endSession() {
        endTime = Date()
    }
}

// MARK: - 锻炼历史记录
struct WorkoutHistory: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let exerciseType: ExerciseType
    let totalReps: Int
    let maxWeight: Double
    let duration: TimeInterval
    var activeDuration: TimeInterval?
    var totalWeight: Double?
    var workoutReport: WorkoutReport?

    init(id: UUID, date: Date, exerciseType: ExerciseType, totalReps: Int, maxWeight: Double, duration: TimeInterval, activeDuration: TimeInterval? = nil, totalWeight: Double? = nil, workoutReport: WorkoutReport? = nil) {
        self.id = id
        self.date = date
        self.exerciseType = exerciseType
        self.totalReps = totalReps
        self.maxWeight = maxWeight
        self.duration = duration
        self.activeDuration = activeDuration
        self.totalWeight = totalWeight
        self.workoutReport = workoutReport
    }
    
    init(from session: WorkoutSession) {
        self.id = UUID()
        self.date = session.startTime
        self.exerciseType = session.exerciseType
        self.totalReps = session.totalReps
        self.maxWeight = session.repRecords.map { $0.weight }.max() ?? 0.0
        let elapsed = session.duration ?? 0.0
        self.duration = elapsed
        self.activeDuration = session.activeDuration.map { min(elapsed, max(0, $0)) }
        self.totalWeight = session.repRecords.reduce(0) { $0 + $1.weight }
    }
}

// Checkpoints contain only the known repetitions. Loading never starts sensors.
struct WatchWorkoutDraft: Codable {
    let session: WorkoutSession
    let checkpoint: Date
}

struct WatchWorkoutDraftStore {
    let url: URL

    func load() throws -> WatchWorkoutDraft? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let draft = try JSONDecoder().decode(WatchWorkoutDraft.self, from: Data(contentsOf: url))
        let session = draft.session
        guard draft.checkpoint.timeIntervalSinceReferenceDate.isFinite,
              session.startTime.timeIntervalSinceReferenceDate.isFinite,
              draft.checkpoint >= session.startTime,
              session.weight.isFinite, session.weight >= 0,
              Set(session.repRecords.map(\.id)).count == session.repRecords.count,
              session.repRecords.allSatisfy({ rep in rep.weight.isFinite && rep.weight >= 0 && rep.timestamp.timeIntervalSinceReferenceDate.isFinite && (rep.startedAt.map { $0.timeIntervalSinceReferenceDate.isFinite && $0 >= session.startTime && $0 <= rep.timestamp } ?? true) }),
              session.endTime.map({ $0 >= session.startTime && $0 <= draft.checkpoint }) ?? true,
              session.durationBeforeResume.map({ $0.isFinite && $0 >= 0 }) ?? true,
              session.resumedAt.map({ $0 >= session.startTime && $0 <= draft.checkpoint }) ?? true,
              session.activeDuration.map({ $0.isFinite && $0 >= 0 }) ?? true else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try session.wholeDraft?.validate(checkpoint: draft.checkpoint)
        return draft
    }

    func save(_ session: WorkoutSession, at checkpoint: Date = Date()) throws {
        let data = try JSONEncoder().encode(WatchWorkoutDraft(session: session, checkpoint: checkpoint))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    @discardableResult
    func preserveForRecovery() throws -> URL? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let folder = url.deletingLastPathComponent().appendingPathComponent("Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let preserved = folder.appendingPathComponent("current-workout-" + UUID().uuidString + ".json")
        // The destination stays on the same volume. Moving preserves the exact
        // unreadable file (or directory) before a new draft can replace it.
        try FileManager.default.moveItem(at: url, to: preserved)
        return preserved
    }
}

enum WatchWorkoutWeek {
    static func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        let day = calendar.startOfDay(for: date)
        let daysFromMonday = (calendar.component(.weekday, from: day) + 5) % 7
        let start = calendar.date(byAdding: .day, value: -daysFromMonday, to: day) ?? day
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    static func contains(_ date: Date, in week: DateInterval) -> Bool {
        date >= week.start && date < week.end
    }
}

// MARK: - 应用设置
struct AppSettings: Codable, Equatable {
    var autoDetectionEnabled: Bool = true
    var defaultWeight: Double = 50.0  // 杠铃重量(kg)
    var userBodyWeight: Double = 70.0 // 用户体重（kg）
    var healthKitSyncEnabled: Bool = true
    var autoSyncToHealthKit: Bool = true
    
    static let shared = AppSettings()
}
