#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI
import AVKit
import AVFAudio
import UIKit

struct PhoneCaptureView: View {
    @EnvironmentObject var capture: PhoneCaptureStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var heightClass
    @State private var exercise: ExerciseType? = .squat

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
        ExerciseSelectionButton(selected: exercise, includesNonTraining: true) { exercise = $0 }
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
#endif
