import Foundation

struct RecordSnapshot: Codable, Equatable {
    var version = 4
    var session: PhoneTrainingSession?
    var history: [PhoneTrainingSession] = []
    var deletedIDs: Set<UUID> = []
    var editorDrafts: [RecordEditorDraft] = []
    var lastExercise: ExerciseType = .benchPress
    var lastWeight: Double?
    var lastSyncAt: Date?
}

struct RecordReportSensorBackup: Codable {
    let workoutID: UUID
    let timeline: WorkoutTimeline
}

struct RecordBackup: Codable {
    var format = "com.flyingrtx.powerreps.records"
    var version = 4
    var createdAt = Date()
    var snapshot: RecordSnapshot
    var timelines: [WorkoutTimeline]? = nil
    var reportSensors: [RecordReportSensorBackup]? = nil
    var trainingPlan: Data? = nil
}

struct RecordRestorePreview: Identifiable {
    let id = UUID()
    let backup: RecordBackup
    let added: Int
    let skipped: Int
    let drafts: Int
    let recoverable: Int
    let draftsIncludingDeleted: Int
}

enum RecordFileError: LocalizedError {
    case invalid, unsupported, unavailable, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalid: return String(localized: "备份文件损坏或内容无效")
        case .unsupported: return String(localized: "不支持此备份版本")
        case .unavailable: return String(localized: "记录未能保存，请重试")
        case .tooLarge: return String(localized: "训练记录备份不能超过 256 MB")
        }
    }
}
