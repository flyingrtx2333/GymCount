import Foundation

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

    func weightForSwitch(to exercise: ExerciseType, settings: AppSettings) -> Double? {
        let equipment = exercise.equipment
        if equipment == .bodyweight { return 0 }
        if equipment == exerciseType.equipment { return weight }
        if let previous = wholeDraft?.previousEquipmentWeights?[equipment.rawValue] { return previous }
        // Older checkpoints only have the completed repetitions to look back on.
        let lastSet = wholeDraft?.completedSets.last { $0.exercise.equipment == equipment }
        return lastSet?.repetitions.last?.weight ?? settings.defaultWeight(for: exercise)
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
