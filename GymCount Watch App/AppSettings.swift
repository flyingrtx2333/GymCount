import Foundation

// MARK: - 应用设置
struct AppSettings: Codable, Equatable {
    var autoDetectionEnabled: Bool = true
    var barbellWeight: Double = 50
    var dumbbellWeight: Double = 0
    // Older settings also encoded zero for equipment the user had never configured.
    private var confirmedZeroWeights: Set<ExerciseEquipment> = []

    func defaultWeight(for exercise: ExerciseType) -> Double? {
        configuredWeight(for: exercise.equipment)
    }

    func configuredWeight(for equipment: ExerciseEquipment) -> Double? {
        let value: Double
        switch equipment {
        case .barbell: value = barbellWeight
        case .dumbbell: value = dumbbellWeight
        case .bodyweight: return 0
        }
        guard WorkoutWeight.range.contains(value), value > 0 || confirmedZeroWeights.contains(equipment) else { return nil }
        return value
    }

    mutating func setWeight(_ value: Double, for equipment: ExerciseEquipment) {
        guard WorkoutWeight.range.contains(value) else { return }
        switch equipment {
        case .barbell: barbellWeight = value
        case .dumbbell: dumbbellWeight = value
        case .bodyweight: return
        }
        if value == 0 { confirmedZeroWeights.insert(equipment) }
        else { confirmedZeroWeights.remove(equipment) }
    }

    var userBodyWeight: Double = 70.0 // 用户体重（kg）
    var healthKitSyncEnabled: Bool = true
    var autoSyncToHealthKit: Bool = true

    static let shared = AppSettings()
}

extension AppSettings {
    private enum CodingKeys: String, CodingKey {
        case barbellWeight = "defaultWeight"
        case dumbbellWeight, confirmedZeroWeights, autoDetectionEnabled, userBodyWeight, healthKitSyncEnabled, autoSyncToHealthKit
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        barbellWeight = try values.decode(Double.self, forKey: .barbellWeight)
        dumbbellWeight = try values.decodeIfPresent(Double.self, forKey: .dumbbellWeight) ?? 0
        confirmedZeroWeights = try values.decodeIfPresent(Set<ExerciseEquipment>.self, forKey: .confirmedZeroWeights) ?? []
        autoDetectionEnabled = try values.decode(Bool.self, forKey: .autoDetectionEnabled)
        userBodyWeight = try values.decodeIfPresent(Double.self, forKey: .userBodyWeight) ?? AppSettings.shared.userBodyWeight
        healthKitSyncEnabled = try values.decodeIfPresent(Bool.self, forKey: .healthKitSyncEnabled) ?? AppSettings.shared.healthKitSyncEnabled
        autoSyncToHealthKit = try values.decodeIfPresent(Bool.self, forKey: .autoSyncToHealthKit) ?? AppSettings.shared.autoSyncToHealthKit
    }
}
