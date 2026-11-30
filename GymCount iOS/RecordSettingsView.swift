import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import UIKit

struct RecordDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    var sourceURL: URL?
    var preferredFilename: String?
    init(data: Data) { self.data = data }
    init(url: URL, filename: String) { data = Data(); sourceURL = url; preferredFilename = filename }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw RecordFileError.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        if let sourceURL {
            // Keep the exported name independent of the staging file's original filename.
            let wrapper = FileWrapper(regularFileWithContents: try Data(contentsOf: sourceURL, options: .mappedIfSafe))
            wrapper.preferredFilename = preferredFilename
            return wrapper
        }
        return FileWrapper(regularFileWithContents: data)
    }
}

private extension View {
    func settingsSectionStyle() -> some View {
        recordSectionStyle()
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
    }
}

struct RecordSettingsView: View {
    private enum ExportIntent: Equatable { case trainingBackup, other }
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var trainingReminder: PhoneTrainingReminder
    @Environment(\.openURL) private var openURL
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
    @State private var preview: RecordRestorePreview?
    @State private var message: String?
    @State private var busy = false
    #if GYMCOUNT_SYNC
    @State private var showingSync = false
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
            RecordPageHeader(title: String(localized: "设置"), identifier: "settings-heading") { EmptyView() }
            List {
                Section {
                    NavigationLink {
                        RecordAppearanceView().toolbar(.visible, for: .navigationBar)
                    } label: {
                        HStack {
                            Label(String(localized: "外观"), systemImage: "circle.lefthalf.filled")
                            Spacer(minLength: 8)
                            Text((RecordAppearance(rawValue: appearance) ?? .system).title + " · " + (RecordPalette(rawValue: palette) ?? .platinum).title)
                                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        }
                    }.accessibilityIdentifier("records-appearance")
                    Stepper(value: Binding(get: { trainingReminder.goalMinutes }, set: trainingReminder.setGoalMinutes), in: 1...240) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(localized: "每日训练目标"))
                                Text(String(localized: "\(trainingReminder.goalMinutes) 分钟"))
                                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            }
                        } icon: { Image(systemName: "timer") }
                    }
                    .accessibilityIdentifier("daily-training-goal")
                    Toggle(isOn: Binding(get: { trainingReminder.enabled }, set: { value in
                        Task { await trainingReminder.setEnabled(value) }
                    })) {
                        Label {
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    Text(String(localized: "未达标提醒")).fixedSize()
                                    Spacer(minLength: 8)
                                    Text("20:00").font(Studio.Fonts.caption).foregroundStyle(Studio.muted).monospacedDigit().fixedSize()
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(localized: "未达标提醒"))
                                    Text("20:00").font(Studio.Fonts.caption).foregroundStyle(Studio.muted).monospacedDigit()
                                }
                            }
                        } icon: { Image(systemName: "bell") }
                    }.disabled(trainingReminder.updating)
                        .accessibilityIdentifier("training-reminder-toggle")
                    if trainingReminder.enabled, let error = trainingReminder.error {
                        HStack(alignment: .firstTextBaseline) {
                            Text(error).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            Spacer(minLength: 8)
                            if trainingReminder.authorized {
                                Button(String(localized: "重试")) {
                                    Task { await trainingReminder.refresh() }
                                }
                            } else {
                                Button(String(localized: "允许通知")) {
                                    Task {
                                        let settings = await UNUserNotificationCenter.current().notificationSettings()
                                        if settings.authorizationStatus == .denied {
                                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                        } else { await trainingReminder.refresh(requestPermission: true) }
                                    }
                                }
                            }
                        }.disabled(trainingReminder.updating)
                            .accessibilityIdentifier("training-reminder-status")
                    }
                    #if GYMCOUNT_SYNC
                    Button { showingSync = true } label: {
                        Label(String(localized: "手表同步"), systemImage: "applewatch")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RecordPressStyle())
                    .accessibilityIdentifier("settings-watch-sync")
                    #endif
                }.settingsSectionStyle()
                Section {
                    Button { exportBackup() } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(localized: "训练记录备份"))
                                if lastBackupSuccess.isFinite && lastBackupSuccess > 0 {
                                    Text(String(localized: "上次备份：\(Date(timeIntervalSince1970: lastBackupSuccess).formatted(date: .abbreviated, time: .shortened))"))
                                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("records-backup-last-success")
                                }
                            }.padding(.vertical, 4)
                        } icon: { Image(systemName: "externaldrive.badge.plus") }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                        .accessibilityIdentifier("records-backup")
                        .disabled(store.requiresRecovery)
                    Button { importing = true } label: { Label(String(localized: "恢复备份"), systemImage: "arrow.down.doc") }
                        .accessibilityIdentifier("records-restore")
                    Menu {
                        Button(String(localized: "训练汇总 CSV")) { exportCSV(sets: false) }
                        Button(String(localized: "组明细 CSV")) { exportCSV(sets: true) }
                            .disabled(!hasExportableSets)
                            .accessibilityIdentifier("records-export-sets")
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(localized: "导出当前筛选记录"))
                                Text(filter.exerciseSelectionTitle + " · " + filter.rangeTitle + " · " + String(localized: "\(records.count) 条记录"))
                                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("records-export-scope")
                            }.padding(.vertical, 4)
                        } icon: { Image(systemName: "square.and.arrow.up") }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                        .disabled(records.isEmpty)
                        .accessibilityIdentifier("records-export")
                    if FileManager.default.fileExists(atPath: store.snapshotURL.deletingLastPathComponent().appendingPathComponent("before-restore.json").path) {
                        Button(String(localized: "导出恢复前快照")) { exportBeforeRestore() }
                    }
                } header: { RecordSectionTitle(String(localized: "数据")) }
                    .settingsSectionStyle().disabled(busy)
                if let draft = store.session {
                    Section {
                        if !draft.sets.isEmpty || draft.reps > 0 { Button(String(localized: "保存已有草稿"), action: store.finish) }
                        else { Button(String(localized: "清除空草稿"), action: store.cancelEmptyTraining) }
                    } header: { RecordSectionTitle(String(localized: "未归档的手机记录")) }
                        .settingsSectionStyle()
                }
                Section {
                    NavigationLink { RecordHelpView().toolbar(.visible, for: .navigationBar) } label: {
                        Label(String(localized: "使用帮助"), systemImage: "questionmark.circle")
                    }
                    #if GYMCOUNT_SYNC
                    NavigationLink {
                        List { Section {
                            Text(String(localized: "在手表本机操作")).font(Studio.Fonts.section)
                            Text(String(localized: "设置 → 健康 → 数据来源、App 和服务 → 健身计数器"))
                            Text(String(localized: "开启「允许写入」中的「体能训练」。"))
                        }.recordSectionStyle() }
                            .listStyle(.plain).recordListStyle().font(Studio.Fonts.body).recordCanvasSpacing()
                            .navigationTitle(String(localized: "手表健康权限")).navigationBarTitleDisplayMode(.inline)
                            .toolbar(.visible, for: .navigationBar)
                    } label: { Label(String(localized: "手表健康权限"), systemImage: "heart") }
                    #endif
                } header: { RecordSectionTitle(String(localized: "帮助")) }
                    .settingsSectionStyle()
                #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
                Section {
                    NavigationLink { PhoneDeveloperToolsView().toolbar(.visible, for: .navigationBar) } label: {
                        Label(String(localized: "开发者工具"), systemImage: "wrench.and.screwdriver")
                    }
                } header: { RecordSectionTitle(String(localized: "高级")) }
                    .settingsSectionStyle()
                #endif
                Section {
                    LabeledContent(String(localized: "版本"), value: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") + " (" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—") + ")")
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }.settingsSectionStyle()
                if let error = store.storageError { Text(error).font(Studio.Fonts.caption).foregroundStyle(.red) }
            }.listStyle(.plain).recordListStyle().font(Studio.Fonts.body)
                .environment(\.defaultMinListRowHeight, Studio.controlHeight)
                .contentMargins(.top, 8, for: .scrollContent)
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
                    preview = try await store.readBackup(url)
                } catch { message = error.localizedDescription }
            }
        }
        .fullScreenCover(item: $preview) { value in
            RecordCompactDialog(title: String(localized: "恢复备份"), symbol: "arrow.down.doc",
                                identifier: "record-restore-preview", busy: busy) {
                Text(value.backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                Divider()
                VStack(spacing: 8) {
                    LabeledContent(String(localized: "新增记录"), value: value.added.formatted())
                    LabeledContent(String(localized: "跳过记录"), value: value.skipped.formatted())
                    if value.drafts > 0 {
                        LabeledContent(String(localized: "新增草稿"), value: value.drafts.formatted())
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
                            do { try await store.mergeBackup(value); preview = nil; message = String(localized: "恢复完成") }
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
    private func clearExport() {
        if let url = document?.sourceURL { try? FileManager.default.removeItem(at: url) }
        exportIntent = nil; document = nil; exporting = false
    }
    private func exportBackup() {
        guard !busy, exportIntent == nil else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { present(try await store.exportBackup(), name: "PowerReps-Records", intent: .trainingBackup) }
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

private struct RecordHelpView: View {
    #if GYMCOUNT_SYNC
    @State private var showingSync = false
    #endif
    var body: some View {
        List {
            DisclosureGroup(String(localized: "训练记录")) {
                Text(String(localized: "点「＋」补记，左滑可编辑或删除。"))
                    .foregroundStyle(Studio.muted)
            }.recordSectionStyle()
            DisclosureGroup(String(localized: "备份与恢复")) {
                Text(String(localized: "在「设置 → 数据」备份或恢复记录。"))
                    .foregroundStyle(Studio.muted)
            }.recordSectionStyle()
            #if GYMCOUNT_SYNC
            Button { showingSync = true } label: {
                HStack {
                    Text(String(localized: "手表同步"))
                        .foregroundStyle(Studio.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.forward").font(Studio.Fonts.control)
                        .foregroundStyle(Studio.muted).accessibilityHidden(true)
                }
                .frame(minHeight: Studio.controlHeight)
                .contentShape(Rectangle())
            }.buttonStyle(RecordPressStyle()).recordSectionStyle()
                .accessibilityIdentifier("help-watch-sync")
            #endif
        }.listStyle(.plain).recordListStyle().font(Studio.Fonts.body)
            .environment(\.defaultMinListRowHeight, Studio.controlHeight)
            .recordCanvasSpacing().background(Studio.background).foregroundStyle(Studio.ink)
            .navigationTitle(String(localized: "使用帮助")).navigationBarTitleDisplayMode(.inline)
        #if GYMCOUNT_SYNC
        .recordSyncDialog(isPresented: $showingSync)
        #endif
    }
}

#if GYMCOUNT_SYNC
extension View {
    func recordSyncDialog(isPresented: Binding<Bool>) -> some View {
        fullScreenCover(isPresented: isPresented) { RecordSyncDialog() }
    }
}

private struct RecordSyncDialog: View {
    @EnvironmentObject private var capture: PhoneCaptureStore
    @EnvironmentObject private var store: PhoneWorkoutStore

    private var state: WorkoutSyncState {
        switch capture.watchSetupState {
        case .unpaired: .unpaired
        case .notInstalled: .notInstalled
        case .waiting:
            switch capture.workoutSyncState {
            case .receiving, .succeeded, .failed: capture.workoutSyncState
            default: .waiting
            }
        case .ready:
            switch capture.workoutSyncState {
            case .unpaired, .notInstalled: .idle
            default: capture.workoutSyncState
            }
        case .checking: capture.workoutSyncState
        }
    }
    private var syncing: Bool { state == .connecting || state == .receiving }
    private var status: String {
        if state == .idle {
            return capture.watchSetupState == .checking
                ? String(localized: "检查手表连接") : String(localized: "可同步训练记录")
        }
        if state == .failed, !capture.workoutSyncMessage.isEmpty { return capture.workoutSyncMessage }
        return state.title
    }

    var body: some View {
        RecordCompactDialog(title: String(localized: "手表同步"), symbol: "applewatch",
                            identifier: "record-sync-dialog", closeIdentifier: "sync-close") {
            HStack(spacing: 8) {
                if syncing { ProgressView().accessibilityHidden(true) }
                Text(status).font(Studio.Fonts.body)
                    .foregroundStyle(state == .failed ? Color.red : Studio.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sync-status")
            }
            if let last = store.lastSyncAt {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(String(localized: "最后同步")).fixedSize()
                        Spacer(minLength: 0)
                        dateLabel(last).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "最后同步"))
                        dateLabel(last)
                    }
                }
                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync-last-time")
            }
            if !syncing {
                action.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func dateLabel(_ last: Date) -> some View {
        Text(last.formatted(date: .abbreviated, time: .shortened)).monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var action: some View {
        switch state {
        case .unpaired:
            Link(String(localized: "查看配对指南"), destination: URL(string: "https://support.apple.com/guide/watch/apdde4d6f98e/watchos")!)
                .buttonStyle(StudioPrimaryButton())
        case .notInstalled:
            Link(String(localized: "查看安装指南"), destination: URL(string: "https://support.apple.com/109023")!)
                .buttonStyle(StudioPrimaryButton())
        default:
            Button(state == .failed ? String(localized: "重试") : String(localized: "立即同步")) {
                capture.requestWorkoutHistory(force: true)
            }
            .buttonStyle(StudioPrimaryButton())
            .accessibilityIdentifier("sync-now")
        }
    }
}
#endif
