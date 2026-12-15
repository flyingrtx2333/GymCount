import SwiftUI

struct StorageManagementView: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    @State private var usage: TrainingStorage?
    @State private var busy = false
    @State private var message: String?
    @State private var progress: Double?
    #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
    @EnvironmentObject private var capture: PhoneCaptureStore
    @State private var candidates = [UploadedCaptureCleanup]()
    @State private var confirming = false
    private var reclaimable: Int64 { candidates.reduce(0) { $0 + $1.bytes } }
    #endif

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var body: some View {
        List {
            if let usage {
                Section {
                    LabeledContent(String(localized: "训练数据占用"), value: size(usage.total)).font(Studio.Fonts.section).accessibilityIdentifier("storage.total")
                    LabeledContent(String(localized: "记录与恢复快照"), value: size(usage.records + usage.otherCaptures))
                    LabeledContent(String(localized: "传感器曲线"), value: size(usage.sensors))
                    #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
                    LabeledContent(String(localized: "采集录像"), value: size(usage.videos))
                    LabeledContent(String(localized: "采集采样"), value: size(usage.samples))
                    #endif
                }.recordSectionStyle()

                Section {
                    if usage.uncompressed.isEmpty {
                        Label(String(localized: "无需压缩"), systemImage: "checkmark.circle")
                    } else {
                        Button {
                            Task { await compress(usage.uncompressed) }
                        } label: {
                            SettingsRowLabel(title: String(localized: "无损压缩传感器数据"), symbol: "archivebox",
                                             value: "\(usage.uncompressed.count)", accessory: nil, tint: Studio.accent)
                        }.disabled(busy || store.requiresRecovery).accessibilityIdentifier("storage.compress")
                    }
                    if let progress { ProgressView(value: progress) }
                }.recordSectionStyle()
                #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
                Section {
                    LabeledContent(String(localized: "可清理空间"), value: size(reclaimable))
                    Button(String(localized: "清理已完整上传的录像和采样"), role: .destructive) {
                        confirming = true
                    }
                    .disabled(busy || candidates.isEmpty || capture.busy || capture.recording || capture.uploading)
                    .accessibilityIdentifier("storage.clean")
                    .alert(String(localized: "清理本机采集文件？"), isPresented: $confirming) {
                        Button(String(localized: "取消"), role: .cancel) {}
                        Button(String(localized: "清理"), role: .destructive) { Task { await clean() } }
                    } message: {
                        Text(String(format: String(localized: "将移除 %lld 条采集的本机录像和采样（%@），本机将无法回放。保留云端文件、训练记录和曲线。"),
                                    Int64(candidates.count), size(reclaimable)))
                    }
                }.recordSectionStyle()
                #endif
            }
            if busy && progress == nil { ProgressView() }
            if let message { Text(message).font(Studio.Fonts.body) }
        }
        .listStyle(.plain).recordListStyle().font(Studio.Fonts.body).recordCanvasSpacing()
        .navigationTitle(String(localized: "存储空间管理")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { Task { await refresh() } } label: {
                Label(String(localized: "刷新"), systemImage: "arrow.clockwise")
            }.disabled(busy)
        }
        .task { await refresh() }
    }

    private func refresh(result: String? = nil) async {
        busy = true
        defer { busy = false }
        message = result
        let folder = store.snapshotURL.deletingLastPathComponent()
        #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
        let root = capture.root
        let ids = Set(capture.history.filter { $0.cloudUploadComplete }.map(\.id))
        candidates = []
        #else
        let root: URL? = nil
        #endif
        do {
            usage = try await Task.detached(priority: .utility) { try TrainingStorage.scan(records: folder, captures: root) }.value
            #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
            candidates = try await Task.detached(priority: .utility) { try UploadedCaptureCleanup.eligible(in: root, ids: ids) }.value
            #endif
        } catch { message = error.localizedDescription }
    }

    private func compress(_ urls: [URL]) async {
        guard !busy, !store.requiresRecovery else { return }
        busy = true
        message = nil
        var saved: Int64 = 0
        var failures = 0
        for (index, url) in urls.enumerated() {
            progress = Double(index) / Double(urls.count)
            do { saved += try await WorkoutFileIO.shared.perform { try TrainingStorage.compress(url) } }
            catch { failures += 1 }
        }
        progress = nil
        await finish(saved, failures)
    }

    #if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
    private func clean() async {
        guard !busy else { return }
        busy = true
        var saved: Int64 = 0
        var failures = 0
        for item in candidates {
            guard !capture.busy, !capture.recording, capture.canDeleteCapture(item.id),
                  capture.actualCountErrors[item.id] == nil,
                  capture.history.contains(where: { $0.id == item.id && $0.cloudUploadComplete }) else {
                failures += 1
                continue
            }
            do {
                try item.clean(in: capture.root)
                saved += item.bytes
            } catch { failures += 1 }
        }
        capture.reload()
        await finish(saved, failures)
    }
    #endif

    private func finish(_ bytes: Int64, _ failures: Int) async {
        var text = String(format: String(localized: "已节省 %@"), size(bytes))
        if failures > 0 { text += String(format: String(localized: "，%lld 项未处理"), Int64(failures)) }
        await refresh(result: text)
    }
}
