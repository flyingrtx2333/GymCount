import SwiftUI
import UniformTypeIdentifiers

struct RecordSettingsView: View {
    private enum ExportIntent: Equatable { case trainingBackup, other }
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("records.appearance") private var appearance = RecordAppearance.system.rawValue
    @AppStorage("records.palette") private var palette = RecordPalette.platinum.rawValue
    @AppStorage("records.last-backup-success") private var lastBackupSuccess: Double = 0
    let records: [PhoneTrainingSession]
    let filter: RecordFilter
    @State private var importing = false
    @State private var exporting = false
    @State private var document: RecordDocument?
    @State private var contentType = UTType.json
    @State private var filename = "PowerReps-Records"
    @State private var exportIntent: ExportIntent?
    @EnvironmentObject private var plans: TrainingPlanStore
    @State private var includeDeleted = false
    @EnvironmentObject private var journey: CompanionMemoryStore
    private var companion = CompanionPreferences()
    @State private var replaceJourney = false
    @State private var replacePlan = false
    @State private var backupPlan: TrainingPlanSchedule?
    @State private var preview: RecordRestorePreview?
    @State private var message: String?
    @State private var busy = false
    @FocusState private var editingGoal: Bool
    #if GYMCOUNT_SYNC
    @State private var showingSync = false
    @EnvironmentObject private var capture: PhoneCaptureStore
    #endif
    private var hasExportableSets: Bool {
        records.contains { record in
            if let report = record.workoutReport, record.reportMatchesCorrection {
                return report.sets.contains { filter.matchesExercise($0.exercise) }
            }
            return record.measuredSets.contains { filter.matchesExercise($0.exercise) }
        }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                RecordPageHeader(title: String(localized: "设置"), identifier: "settings-heading") {
                    if editingGoal {
                        Button("完成") { editingGoal = false }
                            .font(Studio.Fonts.body.weight(.semibold)).foregroundStyle(Studio.accent)
                            .frame(minHeight: Studio.controlHeight)
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        TrainingPreferences(editingGoal: $editingGoal)
                        #if GYMCOUNT_SYNC
                        SettingsTrainingVoice(live: capture.liveTraining)
                        #endif
                        VStack(alignment: .leading, spacing: 0) {
                            generalSettings
                            dataSettings
                            if let draft = store.session {
                                settingsSection(String(localized: "未归档的手机记录")) {
                                    if !draft.sets.isEmpty || draft.reps > 0 {
                                        Button(String(localized: "保存已有草稿"), action: store.finish)
                                    } else {
                                        Button(String(localized: "清除空草稿"), action: store.cancelEmptyTraining)
                                    }
                                }
                            }
                            moreSettings
                            if let error = store.storageError {
                                Text(error).font(Studio.Fonts.caption).foregroundStyle(.red)
                            }
                            Text(versionLabel).font(Studio.Fonts.caption).monospacedDigit()
                                .foregroundStyle(Studio.muted).frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(RecordPressStyle())
                        .padding(.bottom, Studio.spacing)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .tint(Studio.accent)
            }.recordCanvasSpacing().background(Studio.background)
                .navigationTitle(String(localized: "设置")).navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        #if GYMCOUNT_SYNC
        .recordSyncDialog(isPresented: $showingSync)
        #endif
        .fileExporter(isPresented: $exporting, document: document, contentTypes: [contentType], defaultFilename: filename, onCompletion: { result in
            let intent = exportIntent
            clearExport()
            switch result {
            case .success:
                if intent == .trainingBackup { lastBackupSuccess = Date().timeIntervalSince1970 }
            case .failure(let error):
                message = error.localizedDescription
            }
        }, onCancellation: {
            clearExport()
        })
        .overlay { if busy { ProgressView().padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard !busy else { return }
            busy = true
            Task { @MainActor in
                defer { busy = false }
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let value = try await store.readBackup(url)
                    includeDeleted = false
                    replacePlan = false
                    replaceJourney = false
                    if let data = value.backup.companionMemory { _ = try CompanionMemory.decode(data) }
                    backupPlan = nil
                    if let data = value.backup.trainingPlan {
                        let saved = try JSONDecoder().decode(TrainingPlanSchedule.self, from: data)
                        guard saved.isValid else { throw RecordFileError.invalid }
                        backupPlan = saved
                    }
                    preview = value
                } catch { message = error.localizedDescription }
            }
        }
        .fullScreenCover(item: $preview) { value in
            let extra = includeDeleted ? value.recoverable : 0
            let draftCount = includeDeleted ? value.draftsIncludingDeleted : value.drafts
            RecordCompactDialog(title: String(localized: "恢复备份"), symbol: "arrow.down.doc",
                                identifier: "record-restore-preview", busy: busy) {
                Text(value.backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                Divider()
                VStack(spacing: 8) {
                    LabeledContent(String(localized: "新增记录"), value: (value.added + extra).formatted())
                    LabeledContent(String(localized: "跳过记录"), value: max(0, value.skipped - extra).formatted())
                    if value.recoverable > 0 {
                        Toggle("恢复已删除的记录", isOn: $includeDeleted).disabled(busy)
                            .accessibilityIdentifier("restore-deleted-records")
                    }
                    if let backupPlan, backupPlan != plans.schedule {
                        Toggle("用备份替换当前训练计划", isOn: $replacePlan).disabled(busy)
                            .accessibilityIdentifier("restore-training-plan")
                    }
                    if value.backup.companionMemory != nil {
                        Toggle("用备份替换伴侣记忆", isOn: $replaceJourney).disabled(busy)
                            .accessibilityIdentifier("restore-companion")
                    }
                    if draftCount > 0 {
                        LabeledContent(String(localized: "新增草稿"), value: draftCount.formatted())
                    }
                }.font(Studio.Fonts.body).monospacedDigit()
                if store.requiresRecovery {
                    Text(String(localized: "原记录文件会保留，恢复后使用此备份。"))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if busy { ProgressView() }
                    Button(store.requiresRecovery ? String(localized: "恢复本地记录") : String(localized: "合并恢复")) {
                        guard !busy else { return }
                        busy = true
                        Task { @MainActor in
                            defer { busy = false }
                            do {
                                let previous = try? plans.backupData()
                                if replacePlan && previous == nil { throw RecordFileError.unavailable }
                                let oldJourney = try? journey.backupData()
                                if replaceJourney && oldJourney == nil { throw RecordFileError.unavailable }
                                try await store.mergeBackup(value, includeDeleted: includeDeleted,
                                                            previousPlan: previous, previousCompanion: oldJourney)
                                preview = nil
                                if replacePlan, let backupPlan {
                                    do { try plans.restore(backupPlan) }
                                    catch { message = String(localized: "记录已恢复，训练计划保存失败。"); return }
                                }
                                if replaceJourney, let data = value.backup.companionMemory {
                                    do { try journey.restore(data, visible: companion.isShown) }
                                    catch { message = String(localized: "记录已恢复，伴侣记忆保存失败。"); return }
                                }
                                message = String(localized: "恢复完成")
                            }
                            catch { preview = nil; message = error.localizedDescription }
                        }
                    }.buttonStyle(StudioPrimaryButton()).disabled(busy).accessibilityIdentifier("confirm-restore")
                }
            }
        }
        .alert(String(localized: "数据管理"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(String(localized: "确定"), role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            RecordSectionTitle(title).padding(.horizontal, Studio.inset).padding(.top, 12).padding(.bottom, 4)
            VStack(alignment: .leading, spacing: 0, content: content)
                .padding(.horizontal, Studio.inset).background(Studio.surface)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var generalSettings: some View {
        #if GYMCOUNT_SYNC
        settingsSection(String(localized: "手表")) {
            Button { showingSync = true } label: {
                SettingsRowLabel(title: String(localized: "手表同步"), symbol: "applewatch", value: capture.recordSyncStatus)
            }.accessibilityIdentifier("settings-watch-sync")
            Rectangle().fill(Studio.line).frame(height: Studio.hairline).padding(.leading, typeSize.isAccessibilitySize ? 0 : 40)
            NavigationLink {
                List { Section {
                    Text(String(localized: "在手表本机操作")).font(Studio.Fonts.section)
                    Text(String(localized: "设置 → 健康 → 数据来源、App 和服务 → 健身计数器"))
                    Text(String(localized: "开启「允许写入」中的「体能训练」。"))
                    Text(String(localized: "查看实时心率需允许读取「心率」。"))
                }.recordSectionStyle() }
                    .listStyle(.plain).recordListStyle().font(Studio.Fonts.body).recordCanvasSpacing()
                    .navigationTitle(String(localized: "手表健康权限")).navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                SettingsRowLabel(title: String(localized: "手表健康权限"), symbol: "heart")
            }
        }
        #endif
        settingsSection(String(localized: "通用")) {
            #if GYMCOUNT_SYNC
            NavigationLink { SiriWorkoutSettingsView() } label: {
                SettingsRowLabel(title: String(localized: "Siri 语音启动"), symbol: "waveform")
            }.accessibilityIdentifier("settings-siri")
            Rectangle().fill(Studio.line).frame(height: Studio.hairline).padding(.leading, typeSize.isAccessibilitySize ? 0 : 40)
            #endif
            NavigationLink {
                RecordAppearanceView().toolbar(.visible, for: .navigationBar)
            } label: {
                SettingsRowLabel(title: String(localized: "外观"), symbol: "circle.lefthalf.filled",
                                 value: (RecordAppearance(rawValue: appearance) ?? .system).title + " · " + (RecordPalette(rawValue: palette) ?? .platinum).title)
            }.accessibilityIdentifier("records-appearance")
        }
    }

    private var dataSettings: some View {
        settingsSection(String(localized: "数据")) {
            NavigationLink { StorageManagementView().toolbar(.visible, for: .navigationBar) } label: {
                SettingsRowLabel(title: String(localized: "存储空间管理"), symbol: "internaldrive")
            }.accessibilityIdentifier("settings.storage")
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                Button(action: exportBackup) {
                    SettingsRowLabel(title: String(localized: "训练记录备份"), symbol: "externaldrive.badge.plus",
                                     accessory: nil, tint: Studio.accent)
                }
                .disabled(store.requiresRecovery)
                .accessibilityIdentifier("records-backup")
                if !typeSize.isAccessibilitySize {
                    Rectangle().fill(Studio.line).frame(width: Studio.hairline, height: 20)
                        .accessibilityHidden(true)
                }
                Button { importing = true } label: {
                    SettingsRowLabel(title: String(localized: "恢复备份"), symbol: "arrow.down.doc",
                                     accessory: nil, tint: Studio.accent)
                        .padding(.leading, typeSize.isAccessibilitySize ? 0 : 12)
                }.accessibilityIdentifier("records-restore")
            }
            if lastBackupSuccess.isFinite && lastBackupSuccess > 0 {
                Text(String(localized: "上次备份：\(Date(timeIntervalSince1970: lastBackupSuccess).formatted(date: .abbreviated, time: .shortened))"))
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    .padding(.top, 4)
                    .accessibilityIdentifier("records-backup-last-success")
            }
            if records.isEmpty {
                SettingsRowLabel(title: String(localized: "导出当前筛选记录"), symbol: "square.and.arrow.up",
                                 detail: filter.hasExerciseSelection || filter.period != .all
                                    ? String(localized: "当前筛选无记录") : String(localized: "暂无训练记录"),
                                 detailID: "records-export-scope", accessory: nil)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .disabled(true)
                    .accessibilityIdentifier("records-export")
            } else {
                Menu {
                    Button(String(localized: "训练汇总 CSV")) { exportCSV(sets: false) }
                    Button(String(localized: "组明细 CSV")) { exportCSV(sets: true) }
                        .disabled(!hasExportableSets)
                        .accessibilityIdentifier("records-export-sets")
                } label: {
                    SettingsRowLabel(title: String(localized: "导出当前筛选记录"), symbol: "square.and.arrow.up",
                                     detail: filter.exerciseSelectionTitle + " · " + filter.rangeTitle + " · " + String(localized: "\(records.count) 条记录"),
                                     detailID: "records-export-scope", accessory: "chevron.down")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("records-export")
            }
            if FileManager.default.fileExists(atPath: store.snapshotURL.deletingLastPathComponent().appendingPathComponent("before-restore.json").path) {
                Button(String(localized: "导出恢复前快照")) { exportBeforeRestore() }
            }
        }
        .disabled(busy)
    }

    private var versionLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return String(localized: "版本") + " " + version + " (" + build + ")"
    }

    private var moreSettings: some View {
        settingsSection(String(localized: "更多")) {
            NavigationLink { RecordHelpView() } label: {
                SettingsRowLabel(title: String(localized: "使用帮助"), symbol: "questionmark.circle")
            }.accessibilityIdentifier("settings.help")
            Link(destination: .gymCountPrivacyPolicy) {
                SettingsRowLabel(title: String(localized: "隐私政策"), symbol: "hand.raised",
                                 accessory: "arrow.up.right")
            }.accessibilityIdentifier("settings.privacy")
            #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
            NavigationLink { PhoneDeveloperToolsView().toolbar(.visible, for: .navigationBar) } label: {
                SettingsRowLabel(title: String(localized: "开发者工具"), symbol: "wrench.and.screwdriver")
            }
            #endif
        }
    }

    private func clearExport() {
        if let url = document?.sourceURL { try? FileManager.default.removeItem(at: url) }
        exportIntent = nil; document = nil; exporting = false
    }
    private func exportBackup() {
        guard !busy, exportIntent == nil else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { present(try await store.exportBackup(trainingPlan: plans.backupData(), companionMemory: journey.backupData()), name: "PowerReps-Records", intent: .trainingBackup) }
            catch { message = error.localizedDescription }
        }
    }
    private func exportBeforeRestore() {
        guard !busy, exportIntent == nil else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { present(try await store.exportBeforeRestore(), name: "PowerReps-BeforeRestore", intent: .other) }
            catch { message = error.localizedDescription }
        }
    }
    private func present(_ url: URL, name: String, intent: ExportIntent) {
        filename = name + "-" + Date().ISO8601Format().prefix(10)
        exportIntent = intent; document = RecordDocument(url: url, filename: filename + ".json"); contentType = .json
        exporting = true
    }
    private func exportCSV(sets: Bool) {
        guard !records.isEmpty, !sets || hasExportableSets else { return }
        present(Data(store.csv(records: records, sets: sets, filter: filter).utf8), type: .commaSeparatedText, name: sets ? "PowerReps-Sets" : "PowerReps-Workouts")
    }
    private func present(_ data: Data, type: UTType, name: String, intent: ExportIntent = .other) {
        guard exportIntent == nil else { return }
        exportIntent = intent
        document = RecordDocument(data: data); contentType = type
        filename = name + "-" + Date().ISO8601Format().prefix(10); exporting = true
    }
}
