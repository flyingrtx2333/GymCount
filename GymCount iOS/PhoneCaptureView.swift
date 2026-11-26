#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI
import AVKit

struct PhoneCaptureView: View {
    @EnvironmentObject var capture: PhoneCaptureStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var heightClass
    @State private var exercise: ExerciseType? = .squat
    @State private var choosingExercise = false

    var body: some View {
        ScrollView {
            preview
                .containerRelativeFrame(.vertical) { height, _ in max(150, height - 16) }
                .padding(.horizontal, Studio.inset)
                .padding(.vertical, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        .recordCanvasSpacing()
        .navigationTitle(String(localized: "同步采集"))
        .navigationBarTitleDisplayMode(.inline)
        .background(Studio.background)
        .toolbarBackground(Studio.background, for: .navigationBar)
        .tint(Studio.accent)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { VideoCaptureHistoryView() } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel(String(localized: "采集记录"))
                .disabled(capture.busy || capture.recording)
            }
        }
        .sheet(isPresented: $choosingExercise) {
            CaptureExerciseSheet(draft: exercise) { exercise = $0 }
        }
        .navigationDestination(item: $capture.completedCaptureID) { id in
            VideoCaptureDetailView(id: id)
        }
        .task { await capture.enterCaptureScreen() }
        .onDisappear { capture.leaveCaptureScreen() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Task { await capture.stop(reason: String(localized: "进入后台，采集已结束")) } }
        }
    }

    private var preview: some View {
        GeometryReader { geometry in
            let ratio: CGFloat = heightClass == .compact ? 16.0 / 9.0 : 9.0 / 16.0
            let width = min(geometry.size.width, geometry.size.height * ratio)
            CameraPreview(session: capture.camera, device: capture.cameraDevice)
                .frame(width: width, height: width / ratio)
                .background(Color.black)
                .overlay {
                    if capture.cameraDevice == nil {
                        Image(systemName: "video")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.62))
                            .accessibilityLabel(String(localized: "相机预览"))
                    }
                }
                .overlay(alignment: .topLeading) {
                    if capture.recording {
                        Label(String(localized: "\(capture.count) 次"), systemImage: "record.circle.fill")
                            .font(Studio.Fonts.control.monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(9)
                            .background(.black.opacity(0.76), in: Capsule())
                            .padding(10)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Studio.mediaRadius))
                .overlay(RoundedRectangle(cornerRadius: Studio.mediaRadius).strokeBorder(Studio.line, lineWidth: Studio.hairline))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !capture.message.isEmpty, capture.message != String(localized: "正在准备采集…"),
               capture.message != String(localized: "采集中") {
                Text(capture.message)
                    .font(Studio.Fonts.caption)
                    .foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    exerciseButton.fixedSize()
                    Spacer(minLength: 0)
                    captureButton.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    exerciseButton
                    captureButton
                }
            }
            if capture.starting {
                Button(String(localized: "取消启动")) { Task { await capture.cancelStart() } }
                    .buttonStyle(RecordPressStyle())
                    .frame(minHeight: Studio.controlHeight)
            }
        }
        .padding(.horizontal, Studio.inset)
        .padding(.vertical, 8)
        .frame(maxWidth: 540, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(Studio.background)
        .overlay(alignment: .top) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
    }

    private var exerciseButton: some View {
        let title = exercise?.recordName ?? String(localized: "非训练动作")
        return Button { choosingExercise = true } label: {
            RecordFilterLabel(title: title, exercise: exercise)
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(String(localized: "选择动作"))
        .accessibilityValue(title)
        .accessibilityIdentifier("capture-exercise-picker")
        .disabled(capture.recording || capture.busy)
    }

    private var captureButton: some View {
        Button(capture.recording ? String(localized: "结束采集") : capture.busy ? String(localized: "正在准备采集…") : String(localized: "开始采集")) {
            Task {
                if capture.recording { await capture.stop() }
                else { await capture.start(exercise: exercise?.rawValue ?? "other") }
            }
        }
        .buttonStyle(StudioPrimaryButton())
        .disabled(capture.busy || !capture.cameraReady)
    }
}

private struct CaptureExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var compactHeight: CGFloat = 310
    @State var draft: ExerciseType?
    let apply: (ExerciseType?) -> Void

    var body: some View {
        RecordSelectionSheet(title: String(localized: "选择动作")) {
            RecordChoiceGrid {
                ForEach(ExerciseType.trainingOptions, id: \.self) { exercise in
                    RecordChoiceButton(exercise.recordName, selected: draft == exercise, exercise: exercise) {
                        draft = exercise
                    }
                }
                RecordChoiceButton(String(localized: "非训练动作"), selected: draft == nil) { draft = nil }
            }
        } actions: {
            Spacer(minLength: 0)
            Button(String(localized: "应用")) { apply(draft); dismiss() }
                .buttonStyle(StudioPrimaryButton())
                .accessibilityIdentifier("capture-exercise-apply")
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(compactHeight), .large])
        .presentationDragIndicator(.visible)
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice?
    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        func useDevice(_ device: AVCaptureDevice?) {
            guard rotation?.device !== device else { return }
            observation = nil
            rotation = device.map { AVCaptureDevice.RotationCoordinator(device: $0, previewLayer: previewLayer) }
            observation = rotation?.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] _, _ in
                // RotationCoordinator delivers these updates on the main queue.
                MainActor.assumeIsolated { self?.updateRotation() }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            updateRotation()
        }

        private func updateRotation() {
            guard let angle = rotation?.videoRotationAngleForHorizonLevelPreview,
                  let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(angle),
                  connection.videoRotationAngle != angle else { return }
            connection.videoRotationAngle = angle
        }
    }
    func makeUIView(context: Context) -> Preview {
        let view = Preview(); view.previewLayer.session = session; view.previewLayer.videoGravity = .resizeAspect
        view.useDevice(device)
        return view
    }
    func updateUIView(_ uiView: Preview, context: Context) { uiView.useDevice(device) }
    static func dismantleUIView(_ uiView: Preview, coordinator: ()) {
        uiView.useDevice(nil)
        uiView.previewLayer.session = nil
    }
}

struct VideoCaptureHistoryView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject var capture: PhoneCaptureStore
    @State private var deletionCandidate: VideoCaptureManifest?
    @State private var confirmingDeletion = false
    @State private var deletionError: String?
    var body: some View {
        List(capture.history) { item in
            NavigationLink { VideoCaptureDetailView(id: item.id) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                    layout {
                        HStack(spacing: 8) {
                            if let exercise = ExerciseType(rawValue: item.exercise) { RecordExerciseIcon(exercise: exercise, size: 26) }
                            Text(item.exerciseTitle)
                        }
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        if let actual = item.actualCount {
                            Text(String(localized: "实际 \(actual) 次")).monospacedDigit()
                        } else {
                            Text(String(localized: "手表 \(item.detectedCount) 次 · 待核对")).monospacedDigit()
                        }
                    }.font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { captureMetadata(item) }
                        VStack(alignment: .leading, spacing: 4) { captureMetadata(item) }
                    }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    if !item.videoComplete || !item.sensorComplete {
                        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))) {
                            if !item.videoComplete { Label(String(localized: "录像未完成"), systemImage: "exclamationmark.circle") }
                            if !item.sensorComplete { Label(String(localized: "等待采样"), systemImage: "applewatch") }
                        }
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                    if let error = item.error { Text(error).font(Studio.Fonts.caption).foregroundStyle(.red) }
                }.padding(.vertical, 10).frame(minHeight: Studio.rowHeight)
            }
            .accessibilityIdentifier("capture-record-\(item.id.uuidString)")
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    deletionCandidate = item
                    confirmingDeletion = true
                } label: {
                    Label(String(localized: "删除"), systemImage: "trash")
                }
                .tint(.red)
                .disabled(!capture.canDeleteCapture(item.id))
            }
            .listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 0, trailing: Studio.inset))
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Studio.line)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Studio.background)
        .recordCanvasSpacing()
        .overlay {
            if capture.history.isEmpty {
                ContentUnavailableView(String(localized: "还没有采集记录"), systemImage: "video")
            }
        }
        .navigationTitle(String(localized: "采集记录"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Studio.background, for: .navigationBar)
        .alert(String(localized: "删除这条采集记录？"), isPresented: $confirmingDeletion, presenting: deletionCandidate) { item in
            Button(String(localized: "删除"), role: .destructive) {
                do { try capture.deleteCapture(item.id) }
                catch { deletionError = error.localizedDescription }
            }
            Button(String(localized: "取消"), role: .cancel) {}
        } message: { item in
            Text(item.exerciseTitle + " · " + item.createdAt.formatted(.dateTime.month().day().hour().minute()) + "\n\n" + String(localized: "将删除此手机上的录像、采样和标注。已上传的云端记录会保留。"))
        }
        .alert(String(localized: "无法删除采集记录"), isPresented: Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )) {
            Button(String(localized: "确定"), role: .cancel) {}
        } message: {
            Text(deletionError ?? "")
        }
    }
    @ViewBuilder private func captureMetadata(_ item: VideoCaptureManifest) -> some View {
        Text(item.createdAt.formatted(Calendar.current.component(.year, from: item.createdAt) == Calendar.current.component(.year, from: Date())
            ? .dateTime.month().day().hour().minute() : .dateTime.year().month().day().hour().minute()))
        if let duration = item.videoDuration, duration.isFinite, duration >= 0 {
            Text(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond))).monospacedDigit()
        }
        Text(item.uploadStatusTitle).foregroundStyle(item.cloudUploadComplete ? Studio.accent : Studio.muted)
    }
}

struct VideoCaptureDetailView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject var capture: PhoneCaptureStore
    let id: UUID
    @State private var player: AVPlayer?
    @State private var videoAspect: CGFloat = 9.0 / 16.0
    @State private var viewport: CGSize = .zero
    @State private var headerHeight: CGFloat = 36
    @State private var controlsHeight: CGFloat = 210
    @State private var actual = 0
    @State private var sharing = false
    @State private var confirmingUpload = false
    var body: some View {
        ScrollView {
            if let item = capture.history.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 10) {
                    (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
                        if let exercise = ExerciseType(rawValue: item.exercise) {
                            RecordExerciseLabel(exercise: exercise, size: 26).font(Studio.Fonts.section)
                        } else { Text(item.exerciseTitle).font(Studio.Fonts.section) }
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        Text(item.uploadStatusTitle)
                            .font(Studio.Fonts.caption)
                            .foregroundStyle(item.cloudUploadComplete ? Studio.accent : Studio.muted)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    if let player {
                        let height = max(200, viewport.height - headerHeight - controlsHeight - 48)
                        let width = min(max(1, viewport.width - 2 * Studio.inset), 720, height * videoAspect)
                        VideoPlayer(player: player)
                            .frame(width: width, height: width / videoAspect)
                            .clipShape(RoundedRectangle(cornerRadius: Studio.mediaRadius))
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("capture-review-video")
                    } else {
                        RecordInlineState(title: String(localized: "录像未完成"), systemImage: "video.slash")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 6) {
                            if isNonTraining(item) {
                                Text(String(localized: "实际次数：\(0) 次")).font(Studio.Fonts.section)
                            } else {
                                Stepper(String(localized: "实际次数：\(actual) 次"), value: $actual, in: 0...500)
                                    .font(Studio.Fonts.section)
                                    .disabled(capture.uploading)
                                    .onChange(of: actual) { _, value in capture.setActual(value, for: id) }
                            }
                            if item.actualCount == nil {
                                Text(String(localized: "待核对")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            }
                            if let error = capture.actualCountErrors[id] {
                                Text(error).font(Studio.Fonts.caption).foregroundStyle(.red)
                            }
                            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))) {
                                Text(String(localized: "手表计数：\(item.detectedCount) 次"))
                                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                                Text(String(localized: "已标记 \(item.referenceEvents.count) 次"))
                            }
                            .font(Studio.Fonts.caption).monospacedDigit().foregroundStyle(Studio.muted)
                            if let review = capture.benchReviews[id] {
                                Text(review.count.map { String(localized: "本机复核：\($0) 次（实验）") } ?? String(localized: "本机复核：数据不足，需人工核对"))
                                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            }
                            Divider().overlay(Studio.line)
                            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
                                Button {
                                    if let player {
                                        player.pause()
                                        capture.markReference(id, at: CMTimeGetSeconds(player.currentTime()))
                                        actual = capture.history.first(where: { $0.id == id })?.actualCount ?? actual
                                    }
                                } label: {
                                    Text(String(localized: "标记一次"))
                                }
                                .buttonStyle(StudioPrimaryButton())
                                .disabled(capture.uploading || player == nil || isNonTraining(item) || item.referenceEvents.count >= 500)
                                .accessibilityIdentifier("capture-reference-mark")
                                Button {
                                    capture.undoReference(id)
                                    actual = capture.history.first(where: { $0.id == id })?.actualCount ?? actual
                                } label: {
                                    Text(String(localized: "撤销标记")).font(Studio.Fonts.body.weight(.medium))
                                        .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                                }
                                .buttonStyle(RecordPressStyle())
                                .disabled(capture.uploading || item.referenceEvents.isEmpty)
                            }
                            .frame(maxWidth: .infinity)
                            .controlSize(.regular)
                        }
                        if let offset = item.sensorOffsetInVideo {
                            DisclosureGroup {
                                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
                                    Button { capture.adjustAlignment(id, by: -0.1) } label: {
                                        Text(String(localized: "对齐 −0.1 秒")).frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                                    }
                                    Button { capture.adjustAlignment(id, by: 0.1) } label: {
                                        Text(String(localized: "对齐 +0.1 秒")).frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                                    }
                                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                                }
                                .buttonStyle(RecordPressStyle()).controlSize(.regular)
                                .disabled(capture.uploading)
                                .frame(minHeight: Studio.controlHeight)
                            } label: {
                                HStack {
                                    Text(String(localized: "采样对齐"))
                                    Spacer()
                                    Text(offset.formatted(.number.precision(.fractionLength(2))) + " s")
                                        .monospacedDigit().foregroundStyle(Studio.muted)
                                }
                                .font(Studio.Fonts.body)
                                .frame(minHeight: Studio.controlHeight)
                            }
                            .tint(Studio.accent)
                            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
                        }
                        if !item.sensorComplete {
                            Button(capture.sampleReceiveStates[id]?.isReceiving == true ? String(localized: "正在接收采样…") : String(localized: "重试接收采样")) { Task { await capture.receiveAgain(id) } }
                                .buttonStyle(StudioSecondaryButton())
                                .disabled(capture.uploading || capture.sampleReceiveStates[id]?.isReceiving == true)
                        }
                        if let state = capture.sampleReceiveStates[id], !item.sensorComplete {
                            HStack(spacing: 8) {
                                if state.isReceiving { ProgressView() }
                                Text(state.message).font(Studio.Fonts.caption)
                            }
                            .foregroundStyle({ if case .failed = state { Color.red } else { Studio.muted } }())
                        }
                        if let error = item.error {
                            Text(error).font(Studio.Fonts.caption).foregroundStyle(.red)
                        }
                        Button(capture.uploading ? String(localized: "正在上传…") : String(localized: "上传录像与采样")) {
                            player?.pause()
                            if !capture.presentUploadNetworkPermissionIfNeeded(id) {
                                confirmingUpload = true
                            }
                        }
                        .buttonStyle(StudioPrimaryButton())
                        .frame(maxWidth: .infinity)
                        .disabled(capture.uploading || !item.sensorComplete || !item.videoComplete || player == nil)
                        .accessibilityIdentifier("capture-upload")
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { controlsHeight = $0 }
                }
                .padding(.horizontal, Studio.inset)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .task(id: id) { await capture.reviewBench(id) }
                .onAppear {
                    capture.prepareUploadNetworkCheck()
                    actual = isNonTraining(item) ? 0 : item.actualCount ?? 0
                }
                .task(id: "\(id)/\(item.videoComplete)") {
                    if player == nil, FileManager.default.fileExists(atPath: capture.videoURL(id).path) {
                        let asset = AVURLAsset(url: capture.videoURL(id))
                        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                        if let track = try? await asset.loadTracks(withMediaType: .video).first,
                           let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) {
                            let oriented = size.applying(transform)
                            let ratio = abs(oriented.width / oriented.height)
                            if ratio.isFinite && ratio > 0 { videoAspect = ratio }
                        }
                    }
                }
                .sheet(isPresented: $sharing) {
                    FileShareView(files: [capture.videoURL(id), capture.sensorURL(id), capture.folder(id).appendingPathComponent("manifest.json")].filter { FileManager.default.fileExists(atPath: $0.path) })
                }
                .alert(String(localized: "实际 \(actual) 次，确认上传？"), isPresented: $confirmingUpload) {
                    Button(String(localized: "上传 \(actual) 次")) {
                        guard capture.setActual(actual, for: id) else { return }
                        Task { await capture.upload(id) }
                    }
                    Button(String(localized: "继续修改"), role: .cancel) {}
                }
            } else {
                ContentUnavailableView(String(localized: "记录不存在"), systemImage: "video")
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Studio.background)
        .navigationTitle(String(localized: "录像核对"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(Studio.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { sharing = true } label: {
                    Label(String(localized: "分享文件"), systemImage: "square.and.arrow.up")
                }
                .disabled(!(capture.history.first(where: { $0.id == id })?.videoComplete ?? false))
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
        .fullScreenCover(isPresented: Binding(
            get: { capture.uploadStatus?.id == id },
            set: { if !$0 { capture.dismissUploadStatus(id) } }
        )) {
            CaptureUploadProgressView(id: id)
                .environmentObject(capture)
                .presentationBackground(.clear)
        }
        .onDisappear { player?.pause() }
        .recordCanvasSpacing()
    }

    private func isNonTraining(_ item: VideoCaptureManifest) -> Bool {
        ["rest", "walking", "other"].contains(item.exercise)
    }
}

private struct CaptureUploadProgressView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var capture: PhoneCaptureStore
    let id: UUID
    var body: some View {
        ZStack {
            Color.black.opacity(0.48).ignoresSafeArea()
            if let status = capture.uploadStatus, status.id == id {
                ViewThatFits(in: .vertical) {
                    panel(status).fixedSize(horizontal: false, vertical: true)
                    ScrollView { panel(status) }
                }
                .padding(Studio.inset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func panel(_ status: CaptureUploadStatus) -> some View {
        let symbol = switch status.stage {
        case .networkPermission: "wifi.exclamationmark"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        default: "arrow.up.circle"
        }
        return VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 25))
                .foregroundStyle(status.stage == .failed ? Color.orange : Studio.accent)
                .accessibilityHidden(true)
            Text(status.stage.title).font(Studio.Fonts.modalTitle)
                .accessibilityAddTraits(.isHeader)
            if status.finished {
                if status.stage == .networkPermission {
                    Text(String(localized: "在设置的「无线数据」中允许此 App 联网，即可上传。"))
                        .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                } else if !status.detail.isEmpty {
                    Text(status.detail).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { completionActions(status) }
                    VStack(spacing: 4) { completionActions(status) }
                }
            } else {
                ProgressView(value: status.progress)
                    .progressViewStyle(.linear)
                    .tint(Studio.accent)
                    .accessibilityLabel(Text(status.stage.title))
                if let progress = status.progress {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .font(Studio.Fonts.section.monospacedDigit())
                }
                Text(String(localized: "上传期间请保持应用打开"))
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: 352)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Studio.line, lineWidth: Studio.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capture-upload-status")
    }

    @ViewBuilder private func completionActions(_ status: CaptureUploadStatus) -> some View {
        if status.stage == .failed {
            Button(String(localized: "重试上传")) { Task { await capture.upload(id) } }
                .buttonStyle(StudioPrimaryButton())
        }
        if status.stage == .networkPermission {
            Button(String(localized: "打开设置")) { openNetworkSettings(dismissPrompt: true) }
                .buttonStyle(StudioPrimaryButton())
        } else if status.offersNetworkSettings {
            Button { openNetworkSettings(dismissPrompt: false) } label: {
                Text(String(localized: "打开设置")).frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
            }.buttonStyle(RecordPressStyle())
        }
        Button { capture.dismissUploadStatus(id) } label: {
            Text(status.stage == .networkPermission ? String(localized: "取消") : String(localized: "完成"))
                .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
        }.buttonStyle(RecordPressStyle())
    }

    private func openNetworkSettings(dismissPrompt: Bool) {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url) { didOpen in
            if didOpen, dismissPrompt { capture.dismissUploadStatus(id) }
        }
    }
}

private struct FileShareView: UIViewControllerRepresentable {
    let files: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: files, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
