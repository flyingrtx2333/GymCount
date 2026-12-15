#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI
import AVKit
import AVFAudio
import UIKit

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
#endif
