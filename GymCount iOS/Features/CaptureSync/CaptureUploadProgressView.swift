#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI
import AVKit
import AVFAudio
import UIKit

struct CaptureUploadProgressView: View {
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
#endif
