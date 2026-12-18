//
//  ShortCutsManager.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/10/16.
//

import Foundation
import AppIntents
import Intents
import SwiftUI

// Keep IDs stable for shortcuts saved on either device.
struct ExerciseTypeEntity: AppEntity {
    let exercise: ExerciseType
    var id: String { exercise.rawValue }

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "运动类型" }
    static let defaultQuery = ExerciseTypeQuery()

    init(from exercise: ExerciseType) { self.exercise = exercise }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(stringLiteral: id)),
                              synonyms: spokenAliases)
    }

    private var spokenAliases: [LocalizedStringResource] {
        switch exercise {
        case .benchPress: ["杠铃卧推", "平板卧推", "平板杠铃卧推"]
        case .squat: ["杠铃深蹲", "背蹲", "杠铃背蹲"]
        case .lateralRaise: ["侧平举", "哑铃侧举", "侧举"]
        case .bicepCurl: ["弯举", "二头弯举", "哑铃二头弯举"]
        case .dumbbellShoulderPress: ["肩推", "哑铃肩推", "哑铃肩上推举"]
        case .hammerCurl: ["锤式弯举", "锤举", "哑铃锤举"]
        case .crunch: ["仰卧卷腹", "捲腹"]
        case .russianTwist: ["俄式转体", "俄羅斯轉體"]
        case .frontRaise, .bulgarianSplitSquat, .deadlift, .barbellRow, .overheadPress: []
        }
    }
}

struct ExerciseTypeQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [ExerciseTypeEntity] {
        identifiers.compactMap(ExerciseType.init(rawValue:)).map(ExerciseTypeEntity.init(from:))
    }

    func suggestedEntities() async throws -> [ExerciseTypeEntity] {
        ExerciseType.liveOptions.map(ExerciseTypeEntity.init(from:))
    }

    // Siri's language can differ from the app language. Match any shipped localization.
    func entities(matching string: String) async throws -> [ExerciseTypeEntity] {
        let query = Self.searchKey(string)
        guard !query.isEmpty else { return [] }
        let bundles = Bundle.main.localizations.compactMap { language in
            Bundle.main.url(forResource: language, withExtension: "lproj").flatMap(Bundle.init(url:))
        }
        var exact: [ExerciseTypeEntity] = []
        var partial: [ExerciseTypeEntity] = []
        for entity in try await suggestedEntities() {
            let display = entity.displayRepresentation
            let names = ([display.title] + display.synonyms).flatMap { resource in
                bundles.map { Self.searchKey($0.localizedString(forKey: resource.key, value: nil, table: nil)) }
            }
            if names.contains(query) { exact.append(entity) }
            else if names.contains(where: { $0.contains(query) }) { partial.append(entity) }
        }
        return exact.isEmpty ? partial : exact
    }

    private static func searchKey(_ string: String) -> String {
        string.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .filter { !$0.isWhitespace }
    }

    func defaultResult() async -> ExerciseTypeEntity? { nil }
}

// Personal shortcuts keep the exercise ID even when the user renames the phrase.
enum WorkoutVoiceShortcut {
    static let activityType = "com.flyingrtx.GymCount.startExercise"
    private static let exerciseKey = "exercise"

    static func phrase(for exercise: ExerciseType) -> String {
        String(localized: "开始\(exercise.displayName)")
    }

    static func activity(for exercise: ExerciseType) -> NSUserActivity {
        let activity = NSUserActivity(activityType: activityType)
        activity.title = phrase(for: exercise)
        activity.suggestedInvocationPhrase = activity.title
        activity.persistentIdentifier = activityType + "." + exercise.rawValue
        activity.userInfo = [exerciseKey: exercise.rawValue]
        activity.requiredUserInfoKeys = [exerciseKey]
        activity.isEligibleForHandoff = false
        activity.isEligibleForPrediction = true
        return activity
    }

    static func exercise(from activity: NSUserActivity) -> ExerciseType? {
        guard activity.activityType == activityType,
              let id = activity.userInfo?[exerciseKey] as? String,
              let exercise = ExerciseType(rawValue: id), ExerciseType.liveOptions.contains(exercise) else { return nil }
        return exercise
    }
}

struct WorkoutVoiceLaunch: ViewModifier {
    let start: @MainActor (ExerciseType) async throws -> Void
    @State private var starting = false
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .onContinueUserActivity(WorkoutVoiceShortcut.activityType) { activity in
                guard !starting else { return }
                guard let exercise = WorkoutVoiceShortcut.exercise(from: activity) else {
                    failure = String(localized: "无效指令")
                    return
                }
                starting = true
                Task { @MainActor in
                    defer { starting = false }
                    do { try await start(exercise) }
                    catch let error as StartWorkoutError { failure = String(localized: error.localizedStringResource) }
                    catch { failure = error.localizedDescription }
                }
            }
            .alert("开始训练", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("完成", role: .cancel) {}
            } message: { Text(failure ?? "") }
    }
}

// MARK: - 开始锻炼 Intent
struct StartWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "开始健身计数"
    static var description = IntentDescription("开始记录指定的锻炼动作")
    static var openAppWhenRun: Bool = true
    
    #if os(iOS)
    @Dependency private var capture: PhoneCaptureStore
    #endif

    @Parameter(title: "运动类型", requestValueDialog: "要计数哪个动作？")
    var exerciseType: ExerciseTypeEntity
    
    @Parameter(title: "重量(kg)")
    var weight: Double?
    
    static var parameterSummary: some ParameterSummary {
        Summary("开始记录\(\.$exerciseType)") {
            \.$weight
        }
    }
    
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let exercise = exerciseType.exercise
        guard exercise.canStartWorkout else { throw StartWorkoutError.uncalibrated }
        if let weight, !WorkoutWeight.range.contains(weight) { throw StartWorkoutError.invalidWeight }
        #if os(watchOS)
        try await Self.startOnWatch(exercise, weight: weight) {
            throw $weight.needsValueError(exercise.equipment == .dumbbell ? "单只哑铃是多少公斤？" : "杠铃是多少公斤？")
        }
        #else
        try await Self.startOnPhone(exercise, weight: weight, capture: capture)
        #endif
        return .result(dialog: "已开始\(exerciseType.displayRepresentation.title)训练")
    }

    #if os(watchOS)
    @MainActor
    static func startOnWatch(_ exercise: ExerciseType, weight: Double? = nil,
                             askForWeight: (() throws -> Never)? = nil) async throws {
        let dataManager = DataManager.shared
        guard !dataManager.isSavingWorkout else { throw StartWorkoutError.saving }
        guard !dataManager.requiresDraftRecovery, !dataManager.requiresWorkoutRecovery else {
            throw StartWorkoutError.recoveryRequired
        }
        guard dataManager.currentSession == nil else { throw StartWorkoutError.alreadyActive }
        #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
        guard !CollectionStore.shared.recording, CollectionStore.shared.draft == nil else {
            throw StartWorkoutError.captureActive
        }
        #endif
        if dataManager.pendingWorkoutWeight != nil {
            throw StartWorkoutError.confirmWeightOnWatch
        }
        if weight == nil, dataManager.settings.defaultWeight(for: exercise) == nil, let askForWeight {
            try askForWeight()
        }
        let started = await dataManager.startWholeWorkout(exerciseType: exercise, weight: weight)
        // A personal shortcut opens the app, so an unset load uses the Watch's own weight picker.
        if !started, dataManager.pendingWorkoutWeight?.exercise == exercise, askForWeight == nil {
            #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
            WatchCaptureLink.shared.showingCapture = false
            #endif
            return
        }
        guard started, let session = dataManager.currentSession, session.exerciseType == exercise, session.isActive else {
            throw NSError(domain: "PowerReps.Siri", code: 1,
                userInfo: [NSLocalizedDescriptionKey: dataManager.saveError ?? dataManager.wholeWorkoutError ?? String(localized: "计数未能开始，请在手表重试")])
        }
        #if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
        WatchCaptureLink.shared.showingCapture = false
        #endif
    }
    #else
    @MainActor
    static func startOnPhone(_ exercise: ExerciseType, weight: Double? = nil, capture: PhoneCaptureStore) async throws {
        let outcome: PhoneCaptureStore.WorkoutStartOutcome
        do { outcome = try await capture.startLiveWorkout(exercise, weight: weight) }
        catch { throw StartWorkoutError.watchResponse(error.localizedDescription) }
        guard outcome == .started else { throw StartWorkoutError.alreadyActive }
    }
    #endif
}

#if os(watchOS)
// MARK: - 停止锻炼 Intent
struct StopWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "结束训练"
    static var description = IntentDescription("结束当前训练并保存报告")
    static var openAppWhenRun: Bool = true

    static var parameterSummary: some ParameterSummary {
        Summary("结束当前训练")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dataManager = DataManager.shared
        guard let session = dataManager.currentSession else {
            throw StopWorkoutError.noActiveWorkout
        }
        let isWholeWorkout = dataManager.isWholeWorkout
        let count = isWholeWorkout ? dataManager.wholeTotalReps : session.totalReps
        let saved = isWholeWorkout
            ? await dataManager.finishWholeWorkout()
            : await dataManager.endWorkout()
        guard saved else {
            throw NSError(domain: "PowerReps.Siri", code: 2, userInfo: [
                NSLocalizedDescriptionKey: dataManager.saveError ?? dataManager.wholeWorkoutError ?? String(localized: "保存失败，请重试")
            ])
        }
        // Final motion analysis can revise a provisional count while saving.
        let total = isWholeWorkout
            ? (dataManager.completedWholeWorkout?.totalReps ?? count)
            : (dataManager.completedWorkout?.totalReps ?? count)
        if isWholeWorkout && dataManager.completedWholeWorkout == nil { return .result(dialog: "本次未计到次数") }
        return .result(dialog: "训练已保存，共\(total)次")
    }
}

// MARK: - 添加次数 Intent
struct AddRepIntent: AppIntent {
    static var title: LocalizedStringResource = "添加一次"
    static var description = IntentDescription("为当前锻炼添加一次计数")
    static var openAppWhenRun: Bool = false
    
    static var parameterSummary: some ParameterSummary {
        Summary("添加一次")
    }
    
    @MainActor
    func perform() async throws -> some IntentResult {
        print("🎤 快捷指令: 处理添加次数请求")
        
        let dataManager = DataManager.shared
        
        // 检查是否有活跃的锻炼
        guard let session = dataManager.currentSession else {
            print("⚠️ 快捷指令: 没有活跃的锻炼")
            throw AddRepError.noActiveWorkout
        }
        
        // 添加一次
        dataManager.addRep()
        guard let updated = dataManager.currentSession, updated.id == session.id,
              updated.totalReps == session.totalReps + 1 else { throw AddRepError.unavailable }

        let exerciseName = session.exerciseType.displayName
        let newTotal = session.totalReps + 1
        print("✅ 快捷指令: 成功添加一次 \(exerciseName)，当前总数: \(newTotal)")
        
        return .result()
    }
}

// MARK: - 查询当前锻炼状态 Intent
struct GetWorkoutStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "查询锻炼状态"
    static var description = IntentDescription("查询当前锻炼的状态信息")
    static var openAppWhenRun: Bool = false
    
    static var parameterSummary: some ParameterSummary {
        Summary("查询当前锻炼状态")
    }
    
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        print("🎤 快捷指令: 查询锻炼状态")
        
        let dataManager = DataManager.shared
        
        guard let session = dataManager.currentSession else {
            let message = String(localized: "当前没有活跃的锻炼")
            print("ℹ️ 快捷指令: \(message)")
            return .result(value: message)
        }
        
        let exerciseName = session.exerciseType.displayName
        let totalReps = dataManager.isWholeWorkout ? dataManager.wholeTotalReps : session.totalReps
        if dataManager.isWholeWorkout {
            return .result(value: String(localized: "训练进行中，共\(totalReps)次"))
        }
        let duration = Int(Date().timeIntervalSince(session.startTime) / 60)
        
        let message = String(localized: "正在记录\(exerciseName)，已完成\(totalReps)次，已进行\(duration)分钟")
        print("ℹ️ 快捷指令: \(message)")
        
        return .result(value: message)
    }
}

#endif

// MARK: - 错误定义
enum StartWorkoutError: Error, CustomLocalizedStringResourceConvertible {
    case confirmWeightOnWatch
    case alreadyActive
    case uncalibrated
    case watchResponse(String)
    case invalidWeight
    case recoveryRequired
    case captureActive
    case saving
    
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .confirmWeightOnWatch:
            return "请在手表上确认器械重量"
        case .alreadyActive:
            return "已有正在进行的锻炼，请先停止当前锻炼"
        case .watchResponse(let message):
            return "\(message)"
        case .uncalibrated:
            return "手表计数仍在校准"
        case .invalidWeight:
            return "重量须在 0–500 公斤之间"
        case .recoveryRequired:
            return "请先在手表处理未完成训练"
        case .captureActive:
            return "请先完成当前采集"
        case .saving:
            return "训练正在保存，请稍后再试"
        }
    }
}

#if os(watchOS)
enum StopWorkoutError: Error, CustomLocalizedStringResourceConvertible {
    case noActiveWorkout
    
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noActiveWorkout:
            return "当前没有正在进行的锻炼"
        }
    }
}

enum AddRepError: Error, CustomLocalizedStringResourceConvertible {
    case noActiveWorkout, unavailable
    
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noActiveWorkout:
            return "当前没有正在进行的锻炼"
        case .unavailable:
            return "当前无法加次数，请在手表上检查训练状态"
        }
    }
}

#endif

// MARK: - 快捷指令提供者
struct GymCountShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start \(.applicationName)",
                "Start counting with \(.applicationName)",
                "Start \(\.$exerciseType) with \(.applicationName)",
                "Start a \(\.$exerciseType) workout with \(.applicationName)",
                "Begin \(\.$exerciseType) in \(.applicationName)",
                "Start recording workout with \(.applicationName)",
                "Begin workout using \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("shortcut_title_start_workout"),
            systemImageName: "figure.strengthtraining.traditional"
        )
        #if os(watchOS)
        AppShortcut(
            intent: StopWorkoutIntent(),
            phrases: [
                "Finish \(.applicationName)",
                "End workout with \(.applicationName)",
                "Stop counting with \(.applicationName)"
            ],
            shortTitle: LocalizedStringResource("shortcut_title_end_workout"),
            systemImageName: "stop.circle"
        )
        #endif
    }
}
