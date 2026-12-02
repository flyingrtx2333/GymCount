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

private struct SettingsRowLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let symbol: String
    var value: String?
    var detail: String?
    var detailID = ""
    var accessory: String? = "chevron.forward"
    var tint: Color?

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: symbol)
                    .font(Studio.Fonts.body).imageScale(.large).foregroundStyle(tint ?? Studio.muted)
                    .frame(width: 28).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Studio.Fonts.body).foregroundStyle(isEnabled ? (tint ?? Studio.ink) : Studio.muted)
                if let detail {
                    Text(detail).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .accessibilityIdentifier(detailID)
                }
                if typeSize.isAccessibilitySize, let value {
                    Text(value).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize, let value {
                Text(value).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    .multilineTextAlignment(.trailing)
            }
            if let accessory {
                Image(systemName: accessory).font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

private struct DailyGoalRow: View {
    @ObservedObject var reminder: PhoneTrainingReminder
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var valueWidth: CGFloat = 70
    @State private var draft = ""
    @FocusState private var editing: Bool

    private var enteredMinutes: Int {
        guard !draft.isEmpty, draft.allSatisfy({ $0.wholeNumberValue != nil }) else { return reminder.goalMinutes }
        return max(1, draft.reduce(0) { min(240, $0 * 10 + ($1.wholeNumberValue ?? 0)) })
    }

    private func save(_ value: Int) {
        reminder.setGoalMinutes(value)
        draft = String(reminder.goalMinutes)
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "timer").font(Studio.Fonts.rowMetric).foregroundStyle(Studio.accent)
                        .frame(width: 28, height: Studio.controlHeight)
                        .background { Circle().fill(Studio.accent.opacity(0.12)).frame(width: 36, height: 36) }
                        .accessibilityHidden(true)
                }
                Text("每日训练目标").font(Studio.Fonts.modalTitle).foregroundStyle(Studio.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            controls
        }
        .onChange(of: editing) { _, focused in
            if !focused { save(enteredMinutes) }
        }
        .onAppear { draft = String(reminder.goalMinutes) }
        .onChange(of: reminder.goalMinutes) { _, value in
            if !editing { draft = String(value) }
        }
        .onDisappear { if editing { save(enteredMinutes) } }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if editing {
                    Spacer()
                    Button("完成") { editing = false }
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            step(-1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                // Size the editor to its digits so the localized unit stays beside the value.
                Text(verbatim: draft.isEmpty ? "0" : String(draft.prefix(3)))
                    .padding(.horizontal, 2).hidden().accessibilityHidden(true)
                    .overlay {
                        TextField("每日训练目标", text: $draft, prompt: Text(verbatim: "0"))
                            .textFieldStyle(.plain).keyboardType(.numberPad).focused($editing)
                            .multilineTextAlignment(.center)
                            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { event in
                                guard let field = event.object as? UITextField, field.accessibilityIdentifier == "daily-training-goal" else { return }
                                DispatchQueue.main.async { if field.isFirstResponder { field.selectAll(nil) } }
                            }
                            .accessibilityIdentifier("daily-training-goal")
                    }
                    .font(Studio.Fonts.metric).monospacedDigit().foregroundStyle(Studio.ink)
                Text("分钟").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }
            .frame(minWidth: valueWidth, minHeight: Studio.controlHeight)
            .contentShape(Rectangle())
            .onTapGesture { editing = true }
            step(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .background(Studio.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(editing ? Studio.accent : Studio.line, lineWidth: editing ? 1 : Studio.hairline).allowsHitTesting(false) }
    }

    private func step(_ delta: Int) -> some View {
        let value = editing ? enteredMinutes : reminder.goalMinutes
        return Button {
            save(value + delta)
            editing = false
        } label: {
            Image(systemName: delta < 0 ? "minus" : "plus")
                .font(Studio.Fonts.body)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .disabled(!(1...240).contains(value + delta))
        .accessibilityLabel(Text(verbatim: (delta < 0 ? "−1 " : "+1 ") + String(localized: "分钟")))
        .accessibilityIdentifier(delta < 0 ? "daily-goal-decrease" : "daily-goal-increase")
    }
}

struct RecordSettingsView: View {
    private enum ExportIntent: Equatable { case trainingBackup, other }
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var trainingReminder: PhoneTrainingReminder
    @Environment(\.dynamicTypeSize) private var typeSize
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
    @EnvironmentObject private var capture: PhoneCaptureStore
    @AppStorage(MandarinCoachingVoice.preferenceKey) private var mandarinVoice = MandarinCoachingVoice.original.rawValue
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
                ScrollView {
                    VStack(alignment: .leading, spacing: Studio.spacing) {
                        trainingPreferences
                        VStack(alignment: .leading, spacing: Studio.spacing) {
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
                        .padding(.horizontal, Studio.inset)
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

    private var trainingPreferences: some View {
        let enabled = Binding(get: { trainingReminder.enabled }, set: { value in
            Task { await trainingReminder.setEnabled(value) }
        })
        return VStack(alignment: .leading, spacing: 0) {
            DailyGoalRow(reminder: trainingReminder)
                .padding(.vertical, 8)
            HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "bell").font(Studio.Fonts.body).imageScale(.large)
                        .foregroundStyle(Studio.muted).frame(width: 28).accessibilityHidden(true)
                }
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("未达标提醒").font(Studio.Fonts.body).foregroundStyle(Studio.ink)
                        if trainingReminder.enabled {
                            Text("每天 20:00").font(Studio.Fonts.caption).monospacedDigit()
                                .foregroundStyle(Studio.muted)
                            if let error = trainingReminder.error, error == .scheduling {
                                Text(error.localizedDescription).font(Studio.Fonts.caption).foregroundStyle(Studio.ink)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { enabled.wrappedValue.toggle() }
                    .accessibilityHidden(true)
                    if trainingReminder.enabled, let error = trainingReminder.error {
                        Button { Task { await resolveReminderError() } } label: {
                            HStack(spacing: 3) {
                                Text(error == .permission ? String(localized: "允许通知") : String(localized: "重试"))
                                    .fixedSize(horizontal: false, vertical: true)
                                Image(systemName: "chevron.forward").imageScale(.small)
                                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(RecordPressStyle())
                        .accessibilityHint(error.localizedDescription)
                        .accessibilityIdentifier("training-reminder-status")
                    }
                }
                Toggle("未达标提醒", isOn: enabled)
                    .labelsHidden().toggleStyle(.switch).fixedSize()
                    .frame(minHeight: Studio.controlHeight)
                    .accessibilityHint(trainingReminder.enabled ? String(localized: "每天 20:00") : "")
                    .accessibilityIdentifier("training-reminder-toggle")
            }
            .disabled(trainingReminder.updating)
        }
        .padding(.horizontal, Studio.inset)
        .padding(.vertical, 8)
    }

    private func resolveReminderError() async {
        if trainingReminder.authorized {
            await trainingReminder.refresh()
            return
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .denied {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } else {
            await trainingReminder.refresh(requestPermission: true)
        }
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            RecordSectionTitle(title)
            VStack(alignment: .leading, spacing: 0, content: content)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var generalSettings: some View {
        settingsSection(String(localized: "通用")) {
            NavigationLink {
                RecordAppearanceView().toolbar(.visible, for: .navigationBar)
            } label: {
                SettingsRowLabel(title: String(localized: "外观"), symbol: "circle.lefthalf.filled",
                                 value: (RecordAppearance(rawValue: appearance) ?? .system).title + " · " + (RecordPalette(rawValue: palette) ?? .platinum).title)
            }.accessibilityIdentifier("records-appearance")
            #if GYMCOUNT_SYNC
            if Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true,
               !MandarinCoachingVoice.available.isEmpty {
                NavigationLink {
                    MandarinVoiceLibraryView(live: capture.liveTraining, savedVoice: $mandarinVoice)
                } label: {
                    SettingsRowLabel(title: String(localized: "中文播报声线"), symbol: "waveform",
                                     value: MandarinCoachingVoice.resolve(mandarinVoice).title)
                }
                .accessibilityLabel(String(localized: "中文播报声线"))
                .accessibilityValue(MandarinCoachingVoice.resolve(mandarinVoice).title)
                .accessibilityIdentifier("settings-mandarin-voice")
            }
            Button { showingSync = true } label: {
                SettingsRowLabel(title: String(localized: "手表同步"), symbol: "applewatch")
            }.accessibilityIdentifier("settings-watch-sync")
            NavigationLink {
                List { Section {
                    Text(String(localized: "在手表本机操作")).font(Studio.Fonts.section)
                    Text(String(localized: "设置 → 健康 → 数据来源、App 和服务 → 健身计数器"))
                    Text(String(localized: "开启「允许写入」中的「体能训练」。"))
                }.recordSectionStyle() }
                    .listStyle(.plain).recordListStyle().font(Studio.Fonts.body).recordCanvasSpacing()
                    .navigationTitle(String(localized: "手表健康权限")).navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                SettingsRowLabel(title: String(localized: "手表健康权限"), symbol: "heart")
            }
            #endif
        }
    }

    private var dataSettings: some View {
        settingsSection(String(localized: "数据")) {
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
            NavigationLink { RecordHelpView().toolbar(.visible, for: .navigationBar) } label: {
                SettingsRowLabel(title: String(localized: "使用帮助"), symbol: "questionmark.circle")
            }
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
