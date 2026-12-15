#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI
import AVKit
import AVFAudio
import UIKit

struct VideoCaptureDetailView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject var capture: PhoneCaptureStore
    let id: UUID
    @State private var player: AVPlayer?
    @State private var markTone: AVAudioPlayer?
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
                                    if let player, capture.markReference(id, at: CMTimeGetSeconds(player.currentTime())) {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        markTone?.currentTime = 0
                                        markTone?.play()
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
                    if markTone == nil, let tone = NSDataAsset(name: "CaptureMarkTone") {
                        markTone = try? AVAudioPlayer(data: tone.data)
                        markTone?.prepareToPlay()
                    }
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

private struct FileShareView: UIViewControllerRepresentable {
    let files: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: files, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
