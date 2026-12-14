import SwiftUI

import WatchKit

#if DEBUG || GYMCOUNT_CAPTURE
#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
struct CollectionView: View {
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = CollectionStore.shared
    @ObservedObject private var link = WatchCaptureLink.shared
    @State private var exercise = "squat"
    @State private var actual = 0
    @State private var notes = ""
    @State private var confirmingUpload = false
    @State private var confirmingRetry = false
    @State private var confirmingDiscard = false

    var body: some View {
        CollectionPanel(
            exercise: $exercise, actual: $actual, notes: $notes,
            recording: store.recording, reviewing: store.draft != nil,
            detected: store.detected, uploading: store.uploading,
            pending: store.pending, message: store.message,
            onStartStop: {
                if store.recording { store.finish() } else {
                    Task { await link.startStandaloneCapture(exercise: exercise, notes: notes) }
                }
            },
            onUpload: { confirmingUpload = true },
            onDiscard: { confirmingDiscard = true },
            onRetry: { confirmingRetry = true },
            onBack: { if let onClose { onClose() } else { dismiss() } },
            onPhoneSync: { Task { await link.startFromWatch(exercise: exercise) } },
            phoneConnecting: link.requestingPhone,
            startingCapture: link.startingCapture,
            authorizing: link.authorizing,
            needsAuthorization: link.needsAuthorization
        )
        .navigationBarBackButtonHidden(true)
        .tint(GymStyle.accent)
        .alert(String(localized: "请在手机核对并上传"), isPresented: $link.showingPhoneReview) {
            Button(String(localized: "知道了"), role: .cancel) {}
        } message: {
            Text(String(localized: "同步采集的实际次数在手机调整，确认后再上传录像与采样。"))
        }
        .alert(String(localized: "同步权限"), isPresented: $link.showingAuthorizationHelp) {
            Button(String(localized: "知道了"), role: .cancel) {}
        } message: {
            Text(link.authorizationMessage + (link.authorizationMessage == String(localized: "手表尚未获得体能训练权限") ? "。\n\n" + WatchHealthPermissionGuide.message : ""))
        }
        .confirmationDialog(String(localized: "实际 \(actual) 次，确认上传？"), isPresented: $confirmingUpload, titleVisibility: .visible) {
            Button(String(localized: "上传 \(actual) 次")) {
                let confirmed = actual
                Task { await store.persist(confirmed) }
            }
            Button(String(localized: "继续修改"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "上传保留的 \(store.pending) 组记录？"), isPresented: $confirmingRetry, titleVisibility: .visible) {
            Button(String(localized: "重试上传")) { Task { await store.retry() } }
            Button(String(localized: "取消"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "丢弃本组采集？"), isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button(String(localized: "确认丢弃"), role: .destructive) { store.discard() }
            Button(String(localized: "取消"), role: .cancel) {}
        }
        .onChange(of: store.draft?.session_id) { _, id in
            if id != nil { actual = store.draft?.actual_count ?? 0 }
        }
        .onAppear {
            link.refreshAuthorization()
            if let draft = store.draft { actual = draft.actual_count; exercise = draft.exercise }
            else { exercise = link.requestedExercise }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await link.requestInitialCaptureAuthorization()
            // Phone settings can change while this page stays in the foreground.
            while scenePhase == .active && !Task.isCancelled {
                link.refreshAuthorization()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .onChange(of: link.requestedExercise) { _, value in
            if store.draft == nil { exercise = value }
        }
        .onChange(of: scenePhase) { _, phase in
            store.noteScenePhase(phase)
            if phase == .active { link.refreshAuthorization() }
        }
        .onDisappear {
            link.cancelStandaloneStart()
            if !link.remoteSession { store.finish() }
        }
    }
}
#endif
#endif
